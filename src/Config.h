#pragma once
#include <cstdint>

struct DanteColor { float r = 1, g = 0.2f, b = 0.2f, a = 1; };

struct Settings {
    // ---- floating button ----
    float buttonX = -1;        // <0 = auto (right-middle)
    float buttonY = -1;
    float buttonAlpha = 0.9f;
    float buttonSize = 64.f;

    // ---- player ESP ----
    bool  espPlayers        = true;
    bool  espSkeleton       = true;
    bool  espSkeletonSmooth = true;
    bool  espName           = true;
    bool  espDistance       = true;
    bool  espHealth         = true;
    bool  espInfo           = false;
    bool  espWeaponName     = false;
    bool  espTeamCheck      = true;

    // ---- weapons ----
    bool  espWeapons      = false;
    bool  espWeaponIcons  = true;
    float weaponIconSize  = 30;
    float weaponIconAlpha = 0.95f;

    // ---- vehicles ----
    bool  espVehicles     = false;
    bool  espVehicleIcons = true;
    float vehicleIconSize = 34;

    // ---- items ----
    bool  espItems     = false;
    bool  espItemIcons = true;
    float itemIconSize = 22;
    float espMaxDistance = 400;   // meters

    // ---- grenades ----
    bool  espGrenades      = true;
    bool  espGrenadeRadius = true;
    DanteColor grenadeColor = { 1.0f, 0.25f, 0.1f, 0.9f };

    // ---- colours ----
    DanteColor colorVisible = { 0.15f, 0.75f, 1.0f, 1.0f };
    DanteColor colorHidden  = { 0.85f, 0.15f, 0.15f, 1.0f };

    // ---- aimbot ----
    bool  aimEnabled        = false;
    bool  aimPrediction     = true;
    bool  aimAutoLock       = false;
    bool  aimSkipKnocked    = true;
    bool  aimSkipInvisible  = false;
    bool  aimSkipAI         = true;
    bool  aimDrawFov        = true;
    float aimFov            = 120;   // pixels radius
    float aimSmooth         = 4.0f;
    float aimDistance       = 250;   // meters
    int   aimHitbox         = 0;     // 0 head, 1 chest, 2 body

    // ---- iPad FOV ----
    bool  ipadFov      = false;
    float ipadFovValue = 100;   // 80..120

    // ---- enemy counter ----
    bool  enemyCounter     = true;
    float enemyCounterDist = 200;

    // ---- radar ----
    bool  radarEnabled = true;
    bool  radarFixed   = true;
    float radarX = 24, radarY = 180;
    float radarSize  = 150;
    float radarAlpha = 0.85f;
    float radarRange = 200;

    // ---- capture ----
    bool cleanCapture = false;
};

extern Settings g_set;

void Config_Load();
void Config_Save();
