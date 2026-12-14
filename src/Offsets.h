#pragma once
#include <cstdint>
#include <string>

// ============================================================================
//  DanteIOS — game layout for PUBG MOBILE FLASH 4.7.0  (com.tencent.igfit)
// ----------------------------------------------------------------------------
//  This is the ONLY file that changes when the game updates.
//  Every number below is a *field offset inside an object* (or a stride).
//
//  How to verify a number (IDA / Hopper on the decrypted ShadowTrackerExtra):
//    • UWorld::PersistentLevel  -> xrefs to UWorld class dtor / StaticClass
//    • ULevel::Actors           -> the TArray<AActor*> right after
//                                  "TArray<AActor*> Actors" in ULevel's ctor
//    • APawn::PlayerState, ACharacter::Mesh, APlayerState::PlayerName ...
//  The addresses of the three globals (GWorld / GNames / GUObjectArray) are
//  NOT hardcoded — they are resolved at runtime by Offsets.cpp.
// ============================================================================

namespace Off {

// ---------------------------------------------------------------- globals ---
extern uintptr_t g_world;      // resolved: address holding UWorld*
extern uintptr_t g_names;      // resolved: FName table (see kNameLayout)
extern uintptr_t g_objects;    // resolved: GUObjectArray (optional)

// 0 = legacy TNameEntryArray (UE <= 4.22), 1 = FNamePool blocks (4.23+)
constexpr int kNameLayout = 0;

// FName entry internals (legacy):
constexpr int FNameEntry_Stride       = 4;     // bytes per entry slot in a chunk
constexpr int FNameEntry_LenOffset    = 0x0C;  // uint32  (low bits = len, bit 30 = wide)
constexpr int FNameEntry_DataOffset   = 0x10;  // char[]
constexpr uint32_t FNameEntry_WideBit = 0x40000000;

// ---------------------------------------------------------------- UObject ---
constexpr int UObject_ClassPrivate = 0x10;   // UClass*
constexpr int UObject_NamePrivate  = 0x18;   // FName (8 bytes: index, number)
constexpr int UObject_OuterPrivate = 0x20;   // UObject*

// ------------------------------------------------------------ UWorld/ULevel --
constexpr int UWorld_PersistentLevel     = 0x30;   // ULevel*
constexpr int UWorld_OwningGameInstance  = 0x138;
constexpr int ULevel_Actors              = 0xA0;   // TArray<AActor*> { ptr, count, max }

// ----------------------------------------------------------- UGameInstance --
constexpr int GameInstance_LocalPlayers        = 0x38; // TArray<ULocalPlayer*>
constexpr int LocalPlayer_PlayerController     = 0x30; // APlayerController*
constexpr int PC_bIsLocalController            = 0x458; // uint8 (verify)

// ------------------------------------------------------------------- AActor ---
constexpr int AActor_RootComponent = 0x130;  // USceneComponent*
constexpr int AActor_Owner         = 0x100;

// -------------------------------------------------------------------- APawn ---
constexpr int APawn_PlayerState = 0x2C0;  // APlayerState*
constexpr int APawn_Controller  = 0x2D0;  // AController*

// ---------------------------------------------------------------- ACharacter -
constexpr int ACharacter_Mesh = 0x2B0;   // USkeletalMeshComponent*
constexpr int ACharacter_Health = 0x0;   // game specific (STExtraBaseCharacter) — see Game_*

// ---------------------------------------------------------------- APlayerState
constexpr int APlayerState_PlayerName = 0x338;  // FString (TArray<wchar>)
constexpr int APlayerState_PlayerId   = 0x2E8;  // int32
constexpr int APlayerState_bIsABot    = 0x3B0;  // uint8 (AI marker, verify)

// ----------------------------------------------------------- APlayerController
constexpr int PC_PlayerCameraManager   = 0x2B8;  // APlayerCameraManager*
constexpr int PC_AcknowledgedPawn      = 0x3F0;  // APawn*
constexpr int PC_ControlRotation       = 0x2C0;  // FRotator (pitch, yaw, roll)
constexpr int PC_MyHUD                 = 0x2A8;

// ------------------------------------------------------ APlayerCameraManager --
constexpr int Cam_CameraCache   = 0x2B0;  // FCameraCacheEntry { float TimeStamp; FMinimalViewInfo POV; }
constexpr int Cam_POV           = 0x2B8;  // FMinimalViewInfo inside the cache entry
constexpr int POV_Location      = 0x00;   // FVector
constexpr int POV_Rotation      = 0x0C;   // FRotator
constexpr int POV_FOV           = 0x18;   // float
constexpr int Cam_DefaultFOV    = 0x2A4;  // float
constexpr int Cam_LockedFOV     = 0x2A8;  // float

// ------------------------------------------------------------- USceneComponent
constexpr int SceneComp_ComponentToWorld = 0x1C0;  // FTransform (0x30 bytes)
constexpr int FTransform_Size            = 0x30;

// ------------------------------------------------------ USkeletalMeshComponent
constexpr int SkinnedMesh_BoneArray = 0x5E0;  // TArray<FTransform> component-space bones
constexpr int SkinnedMesh_ComponentToWorld = SceneComp_ComponentToWorld;

// ------------------------------------------------------- STExtra (game) fields
// STExtraBaseCharacter / STExtraPlayerCharacter
constexpr int Game_Health        = 0x13B8;  // float   (current HP)
constexpr int Game_MaxHealth     = 0x13BC;  // float
constexpr int Game_TeamID        = 0x11F0;  // int32   (verify)
constexpr int Game_IsKnocked     = 0x1B90;  // uint8   (verify)
constexpr int Game_IsDead        = 0x1B91;  // uint8
constexpr int Game_WeaponClass   = 0x1C00;  // UObject* held weapon (verify)

// STExtraWeapon
constexpr int Weapon_ItemID      = 0x90;    // int32 resID (verify)

// PickUp / world items
constexpr int Pickup_ItemID      = 0x78;    // int32 resID (verify)

// Vehicle
constexpr int Vehicle_TypeID     = 0x88;    // int32 (verify)

// ----------------------------------------------------------- name filters ----
// Classification is substring based on the UObject class name, so a game
// update that renames nothing keeps working.
namespace Cls {
    static const char* PlayerContains[]  = { "PlayerCharacter", "STExtraBaseCharacter", "STExtraCharacter" };
    static const char* AIContains[]      = { "AICharacter", "BotCharacter", "Monster" };
    static const char* WeaponContains[]  = { "Weapon", "Gun", "PickUp_Weapon" };
    static const char* VehicleContains[] = { "Vehicle", "Car", "Bike", "Truck", "Boat" };
    static const char* ItemContains[]    = { "PickUp", "Pickup", "Item" };
    static const char* GrenadeContains[] = { "Grenade", "Projectile", "Throwable" };
}

// ------------------------------------------------------------- skeleton ------
// Bone indices in the PUBG skeleton (verify on 4.7.0 — the Head/Pelvis ones
// are the important ones; the rest are drawn only when valid).
namespace Bone {
    constexpr int Head     = 6;
    constexpr int Neck     = 5;
    constexpr int Chest    = 4;
    constexpr int Spine    = 3;
    constexpr int Pelvis   = 1;
    constexpr int LShoulder= 11;
    constexpr int LElbow   = 12;
    constexpr int LHand    = 13;
    constexpr int RShoulder= 31;
    constexpr int RElbow   = 32;
    constexpr int RHand    = 33;
    constexpr int LHip     = 51;
    constexpr int LKnee    = 52;
    constexpr int LFoot    = 53;
    constexpr int RHip     = 61;
    constexpr int RKnee    = 62;
    constexpr int RFoot    = 63;
}

// ------------------------------------------------------------- aimbot -------
constexpr float kBoneHeadZ = 8.0f;    // offset above head bone
constexpr float kAimbotPredictFactor = 0.02f; // seconds of velocity lead

// SLua — optional. If the Lua bridge offsets are 0 the skin menu still works
// (it just reports "bridge not configured").
extern uintptr_t g_slua_state_ptr;     // address of the game's Slua state global
extern uintptr_t g_slua_dostring;      // function: int (*)(void* L, const char* src, const char* name)

void Init();  // resolves the globals above (heuristic scan)
uint64_t BaseAddress();
std::string FNameToString(int32_t index);

} // namespace Off
