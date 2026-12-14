#include "ESP.h"
#include "Offsets.h"
#include "Config.h"
#include <thread>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstring>

EspSnapshot g_snap;
std::mutex  g_snapMu;
static std::atomic<bool> g_run{false};

static const int kSkelBones[kBoneCount] = {
    Off::Bone::Head, Off::Bone::Neck, Off::Bone::Chest, Off::Bone::Spine,
    Off::Bone::Pelvis,
    Off::Bone::LShoulder, Off::Bone::LElbow, Off::Bone::LHand,
    Off::Bone::RShoulder, Off::Bone::RElbow, Off::Bone::RHand,
    Off::Bone::LHip, Off::Bone::LKnee, Off::Bone::LFoot,
    Off::Bone::RHip, Off::Bone::RKnee
};

static bool ContainsAny(const std::string& s, const char* const* list, size_t n) {
    for (size_t i = 0; i < n; i++)
        if (strcasestr(s.c_str(), list[i])) return true;
    return false;
}

#define NARR(a) (sizeof(a) / sizeof((a)[0]))

static void Classify(const std::string& cn, int& kind, int& id) {
    kind = -1; id = 0;
    if (ContainsAny(cn, Off::Cls::GrenadeContains, NARR(Off::Cls::GrenadeContains))) { kind = K_GRENADE; return; }
    if (ContainsAny(cn, Off::Cls::VehicleContains, NARR(Off::Cls::VehicleContains))) { kind = K_VEHICLE; return; }
    if (ContainsAny(cn, Off::Cls::WeaponContains,  NARR(Off::Cls::WeaponContains)))  { kind = K_WEAPON;  return; }
    if (ContainsAny(cn, Off::Cls::ItemContains,    NARR(Off::Cls::ItemContains)))    { kind = K_ITEM;    return; }
    if (ContainsAny(cn, Off::Cls::PlayerContains,  NARR(Off::Cls::PlayerContains)))  { kind = K_PLAYER;  return; }
}

static void BuildPlayer(uint64_t a, EspEnt& e) {
    uint64_t ps = Mem::P(a + Off::APawn_PlayerState);
    if (ps) {
        std::string nm;
        if (Mem::ReadFString(ps + Off::APlayerState_PlayerName, nm)) {
            strncpy(e.name, nm.c_str(), sizeof(e.name) - 1);
        }
        e.ai = Mem::U8(ps + Off::APlayerState_bIsABot) != 0;
    }
    e.hp = Mem::F32(a + Off::Game_Health);
    e.maxHp = Mem::F32(a + Off::Game_MaxHealth);
    if (e.maxHp <= 0) e.maxHp = 100;
    if (e.hp < 0) e.hp = 0;
    e.knocked = Mem::U8(a + Off::Game_IsKnocked) != 0;
    e.visible = true;

    uint64_t mesh = Mem::P(a + Off::ACharacter_Mesh);
    if (mesh) {
        bool any = false;
        for (int i = 0; i < kBoneCount; i++) {
            Vec3 b;
            if (UE4::GetBoneWorld(mesh, kSkelBones[i], b)) {
                e.bones[i] = b;
                e.bonesValid[i] = true;
                any = true;
            }
        }
        if (any && e.bonesValid[0]) e.head = e.bones[0];
        e.hasSkeleton = any;
    }
    if (e.head.x == 0 && e.head.y == 0) {
        e.head = e.pos + Vec3(0, 0, 70);
    }
}

void ESP_RefreshOnce() {
    static bool warned = false;
    if (!UE4::Ready()) {
        if (!warned) { warned = true; fprintf(stderr, "[DanteIOS] offsets not resolved yet\n"); }
        return;
    }
    UE4::UpdateCamera();

    uint64_t pc   = UE4::LocalController();
    uint64_t pawn = UE4::LocalPawn();
    Vec3 localPos = pawn ? UE4::ActorLocation(pawn) : Vec3();
    int localTeam = pawn ? Mem::I32(pawn + Off::Game_TeamID) : 0;

    Vec3 camLoc; FRotator camRot; float camFov = 90;
    UE4::GetCamera(camLoc, camRot, camFov);

    std::vector<EspEnt> ents;
    ents.reserve(256);

    auto actors = UE4::Actors();
    for (uint64_t a : actors) {
        if (!a || a == pawn) continue;
        std::string cn = UE4::ClassName(a);
        if (cn.empty()) continue;

        int kind = -1, id = 0;
        Classify(cn, kind, id);
        if (kind < 0) continue;

        EspEnt e;
        e.kind = kind;
        e.addr = a;
        e.pos  = UE4::ActorLocation(a);
        if (e.pos.x == 0 && e.pos.y == 0 && e.pos.z == 0) continue;
        e.dist = UE4::DistanceM(e.pos, localPos);
        if (e.dist > g_set.espMaxDistance + 50) continue;

        if (kind == K_PLAYER) {
            if (g_set.espTeamCheck && localTeam != 0) {
                int t = Mem::I32(a + Off::Game_TeamID);
                if (t == localTeam) continue;
            }
            BuildPlayer(a, e);
        } else if (kind == K_WEAPON) {
            e.id = Mem::I32(a + Off::Weapon_ItemID);
        } else if (kind == K_ITEM) {
            e.id = Mem::I32(a + Off::Pickup_ItemID);
        } else if (kind == K_VEHICLE) {
            e.id = Mem::I32(a + Off::Vehicle_TypeID);
        } else if (kind == K_GRENADE) {
            e.id = 0;
        }
        ents.push_back(e);
    }

    int enemies = 0, players = 0;
    for (auto& e : ents) {
        if (e.kind != K_PLAYER) continue;
        players++;
        if (e.ai) continue;
        if (e.dist <= g_set.enemyCounterDist) enemies++;
    }

    {
        std::lock_guard<std::mutex> lk(g_snapMu);
        g_snap.ents = std::move(ents);
        g_snap.localPos = localPos;
        g_snap.camRot = camRot;
        g_snap.camLoc = camLoc;
        g_snap.camFov = camFov;
        g_snap.enemyCount = enemies;
        g_snap.playersTotal = players;
        g_snap.inGame = (pc != 0 && pawn != 0);
        g_snap.screenW = g_screenW;
        g_snap.screenH = g_screenH;
    }
}

void ESP_Start() {
    if (g_run.exchange(true)) return;
    std::thread([] {
        while (g_run.load()) {
            ESP_RefreshOnce();
            std::this_thread::sleep_for(std::chrono::milliseconds(8));  // ~120Hz
        }
    }).detach();
}
