#include "ESP.h"
#include "UE4.h"
#include "Offsets.h"
#include "Config.h"
#include <thread>
#include <atomic>
#include <chrono>
#include <cmath>
#include <unordered_map>
#include <mach/mach.h>
#include <mutex>

static std::atomic<bool> g_aimRun{false};

struct VelEntry { Vec3 pos; uint64_t t; };
static std::unordered_map<uint64_t, VelEntry> g_lastPos;
static std::mutex g_velMu;

static float Rad2Deg(float r) { return r * 57.29578f; }
static float Deg2Rad(float d) { return d * 0.01745329f; }

static int HitboxBone() {
    switch (g_set.aimHitbox) {
        case 0: return 0;   // Head  (bones[0])
        case 1: return 2;   // Chest
        default: return 3;  // Spine / body
    }
}

static void AimTick() {
    if (!g_set.aimEnabled) return;
    if (!UE4::Ready()) return;

    uint64_t pc = UE4::LocalController();
    if (!pc) return;
    Vec3 camLoc; FRotator camRot; float camFov;
    if (!UE4::GetCamera(camLoc, camRot, camFov)) return;

    float cx = g_screenW * 0.5f;
    float cy = g_screenH * 0.5f;

    uint64_t nowMs = (uint64_t)std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();

    std::lock_guard<std::mutex> lk(g_snapMu);
    if (!g_snap.inGame) return;

    EspEnt* best = nullptr;
    float bestDistPx = g_set.aimFov;
    Vec3 bestPoint;

    for (auto& e : g_snap.ents) {
        if (e.kind != K_PLAYER) continue;
        if (e.ai && g_set.aimSkipAI) continue;
        if (e.knocked && g_set.aimSkipKnocked) continue;
        if (!e.visible && g_set.aimSkipInvisible) continue;
        if (e.dist > g_set.aimDistance) continue;

        Vec3 p = e.hasSkeleton ? e.bones[HitboxBone()] : e.head;
        if (p.x == 0 && p.y == 0 && p.z == 0) p = e.head;

        if (g_set.aimPrediction) {
            std::lock_guard<std::mutex> vl(g_velMu);
            auto it = g_lastPos.find(e.addr);
            if (it != g_lastPos.end()) {
                float dt = (float)(nowMs - it->second.t) / 1000.0f;
                if (dt > 0.001f && dt < 0.2f) {
                    Vec3 v = (e.pos - it->second.pos) * (1.0f / dt);
                    p = p + v * Off::kAimbotPredictFactor;
                }
            }
            g_lastPos[e.addr] = { e.pos, nowMs };
        }

        Vec2 sp;
        if (!UE4::WorldToScreen(p, sp)) continue;
        float dx = sp.x - cx, dy = sp.y - cy;
        float d = sqrtf(dx * dx + dy * dy);
        if (d < bestDistPx) {
            bestDistPx = d;
            best = &e;
            bestPoint = p;
        }
    }

    if (!best) return;

    // desired rotation from camera to target
    Vec3 rel = bestPoint - camLoc;
    float hyp = sqrtf(rel.x * rel.x + rel.y * rel.y);
    if (hyp < 1.f) return;
    FRotator want;
    want.pitch = Rad2Deg(atan2f(rel.z, hyp));
    want.yaw   = Rad2Deg(atan2f(rel.y, rel.x));

    float smooth = g_set.aimSmooth < 1.f ? 1.f : g_set.aimSmooth;

    FRotator cur;
    cur.pitch = camRot.pitch;
    cur.yaw   = camRot.yaw;

    // shortest yaw interpolation
    float dyaw = want.yaw - cur.yaw;
    while (dyaw > 180.f)  dyaw -= 360.f;
    while (dyaw < -180.f) dyaw += 360.f;

    FRotator out;
    out.pitch = cur.pitch + (want.pitch - cur.pitch) / smooth;
    out.yaw   = cur.yaw + dyaw / smooth;
    out.roll  = 0.f;

    UE4::SetControlRotation(out);
}

static void FovTick() {
    if (!UE4::Ready()) return;
    uint64_t pc = UE4::LocalController();
    if (!pc) return;
    uint64_t mgr = Mem::P(pc + Off::PC_PlayerCameraManager);
    if (!mgr) return;

    static float origDefault = -1, origLocked = -1;
    if (origDefault < 0) {
        origDefault = Mem::F32(mgr + Off::Cam_DefaultFOV);
        origLocked  = Mem::F32(mgr + Off::Cam_LockedFOV);
        if (origDefault < 20 || origDefault > 170) origDefault = 80.f;
        if (origLocked  < 20 || origLocked  > 170) origLocked  = origDefault;
    }

    float target = g_set.ipadFov ? g_set.ipadFovValue : origDefault;
    float locked = g_set.ipadFov ? g_set.ipadFovValue : origLocked;

    float cur = Mem::F32(mgr + Off::Cam_DefaultFOV);
    if (fabsf(cur - target) > 0.05f) {
        *(float*)(mgr + Off::Cam_DefaultFOV) = target;
    }
    float curL = Mem::F32(mgr + Off::Cam_LockedFOV);
    if (fabsf(curL - locked) > 0.05f) {
        *(float*)(mgr + Off::Cam_LockedFOV) = locked;
    }
}

void Aimbot_Start() {
    if (g_aimRun.exchange(true)) return;
    std::thread([] {
        while (g_aimRun.load()) {
            AimTick();
            FovTick();
            std::this_thread::sleep_for(std::chrono::milliseconds(6));
        }
    }).detach();
}
