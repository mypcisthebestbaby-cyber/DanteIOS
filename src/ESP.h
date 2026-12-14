#pragma once
#include "UE4.h"
#include <vector>
#include <mutex>
#include <string>
#include <cstring>

enum EntKind {
    K_PLAYER = 0,
    K_WEAPON,
    K_VEHICLE,
    K_ITEM,
    K_GRENADE
};

static const int kBoneCount = 16;

struct EspEnt {
    int      kind = K_PLAYER;
    int      id = 0;
    uint64_t addr = 0;
    Vec3     pos;
    Vec3     head;
    Vec3     bones[kBoneCount];
    bool     bonesValid[kBoneCount];
    bool     hasSkeleton = false;
    bool     knocked = false;
    bool     ai = false;
    bool     visible = true;
    float    dist = 0;
    float    hp = 100;
    float    maxHp = 100;
    char     name[48] = {0};
};

struct RadarBlip {
    float x, y;      // relative meters (me = 0,0)
    int   kind;
    bool  visible;
};

struct EspSnapshot {
    std::vector<EspEnt>   ents;
    std::vector<RadarBlip> blips;
    Vec3   localPos;
    FRotator camRot;
    Vec3   camLoc;
    float  camFov = 90;
    int    enemyCount = 0;      // inside enemy counter radius
    int    playersTotal = 0;
    bool   inGame = false;
    float  screenW = 0, screenH = 0;
};

extern EspSnapshot g_snap;
extern std::mutex  g_snapMu;
extern float g_screenW, g_screenH;

void ESP_Start();
void ESP_RefreshOnce();
