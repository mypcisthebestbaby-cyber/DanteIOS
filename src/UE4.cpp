#include "UE4.h"
#include "Offsets.h"
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <cmath>
#include <cstring>
#include <cstdio>
#include <mutex>

// ------------------------------------------------------------------ memory ---
bool Mem::Read(uint64_t addr, void* out, size_t n) {
    if (!addr || !out || !n) return false;
    vm_size_t got = 0;
    kern_return_t kr = vm_read_overwrite(mach_task_self(), (vm_address_t)addr, (vm_size_t)n,
                                         (vm_address_t)out, &got);
    return kr == KERN_SUCCESS && got == n;
}

bool Mem::ReadVec3(uint64_t addr, Vec3& out) {
    return Read(addr, &out, sizeof(Vec3)) && std::isfinite(out.x) && std::isfinite(out.y) && std::isfinite(out.z);
}

bool Mem::ReadFString(uint64_t addr, std::string& out) {
    out.clear();
    uint64_t data = 0;
    int32_t count = 0;
    if (!Read(addr, &data, 8)) return false;
    if (!Read(addr + 8, &count, 4)) return false;
    if (!data || count <= 0 || count > 128 || count > 512) return false;
    std::vector<uint16_t> buf((size_t)count);
    if (!Read(data, buf.data(), (size_t)count * 2)) return false;
    for (int i = 0; i < count - 1; i++) {
        uint16_t c = buf[i];
        if (c < 128) out.push_back((char)c);
        else out.push_back('?');
    }
    return true;
}

extern float g_screenW, g_screenH;   // defined in Overlay.mm

// ------------------------------------------------------------------- UE4 -----
namespace UE4 {

static bool g_ready = false;

bool Ready() {
    if (!g_ready) {
        Off::Init();
        g_ready = true;
    }
    return Off::g_world && Off::g_names;
}

uint64_t World() {
    if (!Off::g_world) return 0;
    return Mem::P(Off::g_world);
}

uint64_t LocalController() {
    uint64_t w = World();
    if (!w) return 0;
    uint64_t gi = Mem::P(w + Off::UWorld_OwningGameInstance);
    if (gi) {
        uint64_t arr = Mem::P(gi + Off::GameInstance_LocalPlayers);
        int32_t cnt = Mem::I32(gi + Off::GameInstance_LocalPlayers + 8);
        if (arr && cnt > 0) {
            uint64_t lp = Mem::P(arr);
            if (lp) {
                uint64_t pc = Mem::P(lp + Off::LocalPlayer_PlayerController);
                if (pc) return pc;
            }
        }
    }
    // fallback: first local player controller actor
    for (uint64_t a : Actors()) {
        if (IsA(a, "PlayerController")) {
            if (Mem::U8(a + Off::PC_bIsLocalController))
                return a;
        }
    }
    return 0;
}

uint64_t LocalPawn() {
    uint64_t pc = LocalController();
    if (!pc) return 0;
    uint64_t pawn = Mem::P(pc + Off::PC_AcknowledgedPawn);
    return pawn;
}

std::string ClassName(uint64_t obj) {
    if (!obj) return std::string();
    uint64_t cls = Mem::P(obj + Off::UObject_ClassPrivate);
    if (!cls) return std::string();
    return Off::FNameToString(Mem::I32(cls + Off::UObject_NamePrivate));
}

std::string ObjectName(uint64_t obj) {
    if (!obj) return std::string();
    return Off::FNameToString(Mem::I32(obj + Off::UObject_NamePrivate));
}

bool IsA(uint64_t obj, const char* substr) {
    std::string n = ClassName(obj);
    if (n.empty()) return false;
    return strcasestr(n.c_str(), substr) != nullptr;
}

std::vector<uint64_t> Actors() {
    std::vector<uint64_t> out;
    uint64_t w = World();
    if (!w) return out;
    uint64_t level = Mem::P(w + Off::UWorld_PersistentLevel);
    if (!level) return out;
    uint64_t arr = Mem::P(level + Off::ULevel_Actors);
    int32_t cnt = Mem::I32(level + Off::ULevel_Actors + 8);
    if (!arr || cnt <= 0 || cnt > 20000) return out;
    out.reserve(cnt);
    std::vector<uint64_t> buf((size_t)cnt);
    if (!Mem::Read(arr, buf.data(), (size_t)cnt * 8)) return out;
    for (uint64_t a : buf) if (a) out.push_back(a);
    return out;
}

// ------------------------------------------------------------- camera --------
static Vec3     g_camLoc;
static FRotator g_camRot;
static float    g_camFov = 90.0f;

void UpdateCamera() {
    uint64_t pc = LocalController();
    if (!pc) return;
    uint64_t mgr = Mem::P(pc + Off::PC_PlayerCameraManager);
    if (!mgr) return;
    uint64_t pov = mgr + Off::Cam_CameraCache + Off::Cam_POV;
    Vec3 loc;
    FRotator rot;
    float fov = 90;
    if (!Mem::ReadVec3(pov + Off::POV_Location, loc)) return;
    if (!Mem::Read(pov + Off::POV_Rotation, &rot, sizeof(FRotator))) return;
    if (!Mem::Read(pov + Off::POV_FOV, &fov, 4)) return;
    if (!std::isfinite(fov) || fov < 20 || fov > 170) fov = 90;
    g_camLoc = loc; g_camRot = rot; g_camFov = fov;
}

bool GetCamera(Vec3& loc, FRotator& rot, float& fov) {
    loc = g_camLoc; rot = g_camRot; fov = g_camFov;
    return g_camFov > 0;
}

bool WorldToScreen(const Vec3& w, Vec2& out) {
    if (g_camFov <= 0) return false;

    const float D2R = 3.14159265f / 180.0f;
    float pitch = g_camRot.pitch * D2R;
    float yaw   = g_camRot.yaw   * D2R;
    float roll  = g_camRot.roll  * D2R;

    // UE4 rotation -> basis vectors (roll is ignored for ESP projection)
    Vec3 fwd = { cosf(pitch) * cosf(yaw), cosf(pitch) * sinf(yaw), sinf(pitch) };
    Vec3 right = { -sinf(yaw), cosf(yaw), 0.f };
    Vec3 up = { -sinf(pitch) * cosf(yaw), -sinf(pitch) * sinf(yaw), cosf(pitch) };
    (void)roll;

    Vec3 rel = w - g_camLoc;
    float cx = rel.x * right.x + rel.y * right.y + rel.z * right.z;
    float cy = rel.x * fwd.x   + rel.y * fwd.y   + rel.z * fwd.z;
    float cz = rel.x * up.x    + rel.y * up.y    + rel.z * up.z;

    if (cy < 1.0f) return false;   // behind the camera

    float aspect = g_screenW / (g_screenH > 0 ? g_screenH : 1.0f);
    float tanHalfH = tanf(g_camFov * D2R * 0.5f);
    float tanHalfV = tanHalfH / (aspect > 0 ? aspect : 1.0f);

    float ndcX = cx / (cy * tanHalfH);
    float ndcY = cz / (cy * tanHalfV);

    out.x = (0.5f + ndcX * 0.5f) * g_screenW;
    out.y = (0.5f - ndcY * 0.5f) * g_screenH;
    return true;
}

void SetControlRotation(const FRotator& r) {
    uint64_t pc = LocalController();
    if (!pc) return;
    void* a = (void*)(pc + Off::PC_ControlRotation);
    memcpy(a, &r, sizeof(FRotator));
}

// ------------------------------------------------------------- bones ---------
struct Quat { float x, y, z, w; };

static inline Vec3 RotateByQuat(const Quat& q, const Vec3& v) {
    float ix =  q.w * v.x + q.y * v.z - q.z * v.y;
    float iy =  q.w * v.y + q.z * v.x - q.x * v.z;
    float iz =  q.w * v.z + q.x * v.y - q.y * v.x;
    float iw = -q.x * v.x - q.y * v.y - q.z * v.z;
    return {
        ix * q.w + iw * -q.x + iy * -q.z - iz * -q.y,
        iy * q.w + iw * -q.y + iz * -q.x - ix * -q.z,
        iz * q.w + iw * -q.z + ix * -q.y - iy * -q.x
    };
}

bool GetBoneWorld(uint64_t meshComp, int bone, Vec3& out) {
    if (!meshComp) return false;

    // component-space bone array
    uint64_t arr = Mem::P(meshComp + Off::SkinnedMesh_BoneArray);
    int32_t  cnt = Mem::I32(meshComp + Off::SkinnedMesh_BoneArray + 8);
    if (!arr || cnt <= 0 || bone < 0 || bone >= cnt) return false;

    uint64_t base = arr + (uint64_t)bone * Off::FTransform_Size;
    Quat q;
    Vec3 t;
    if (!Mem::Read(base, &q, sizeof(Quat))) return false;
    if (!Mem::ReadVec3(base + 0x10, t)) return false;

    // component -> world transform
    uint64_t ct = meshComp + Off::SkinnedMesh_ComponentToWorld;
    Quat cq;
    Vec3 cp;
    if (!Mem::Read(ct, &cq, sizeof(Quat))) return false;
    if (!Mem::ReadVec3(ct + 0x10, cp)) return false;

    Vec3 r = RotateByQuat(cq, t);
    out = { r.x + cp.x, r.y + cp.y, r.z + cp.z };
    return true;
}

Vec3 ActorLocation(uint64_t actor) {
    uint64_t root = Mem::P(actor + Off::AActor_RootComponent);
    if (!root) return Vec3();
    Vec3 p;
    if (!Mem::ReadVec3(root + Off::SceneComp_ComponentToWorld + 0x10, p)) return Vec3();
    return p;
}

bool GetBounds(uint64_t actor, Vec3& origin, Vec3& extent) {
    origin = ActorLocation(actor);
    extent = Vec3(35, 35, 90);
    return origin.x != 0 || origin.y != 0 || origin.z != 0;
}

} // namespace UE4
