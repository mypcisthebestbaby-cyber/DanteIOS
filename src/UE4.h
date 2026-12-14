#pragma once
#include <cstdint>
#include <string>
#include <vector>
#include <cmath>
#include <strings.h>

struct Vec3 {
    float x = 0, y = 0, z = 0;
    Vec3() {}
    Vec3(float a, float b, float c) : x(a), y(b), z(c) {}
    Vec3 operator+(const Vec3& o) const { return {x + o.x, y + o.y, z + o.z}; }
    Vec3 operator-(const Vec3& o) const { return {x - o.x, y - o.y, z - o.z}; }
    Vec3 operator*(float s) const { return {x * s, y * s, z * s}; }
    float Length() const { return sqrtf(x * x + y * y + z * z); }
    float Dist(const Vec3& o) const { return (*this - o).Length(); }
};

struct Vec2 { float x = 0, y = 0; };

struct FRotator { float pitch = 0, yaw = 0, roll = 0; };

namespace Mem {
    bool        Read(uint64_t addr, void* out, size_t n);
    inline bool ReadPtr(uint64_t addr, uint64_t& out) { return Read(addr, &out, 8); }
    inline uint64_t P(uint64_t addr) { uint64_t v = 0; Read(addr, &v, 8); return v; }
    inline int32_t  I32(uint64_t addr) { int32_t v = 0; Read(addr, &v, 4); return v; }
    inline float    F32(uint64_t addr) { float v = 0; Read(addr, &v, 4); return v; }
    inline uint8_t  U8(uint64_t addr)  { uint8_t v = 0; Read(addr, &v, 1); return v; }
    bool        ReadFString(uint64_t addr, std::string& out);
    bool        ReadVec3(uint64_t addr, Vec3& out);
}

namespace UE4 {
    bool        Ready();
    uint64_t    World();
    uint64_t    LocalController();
    uint64_t    LocalPawn();
    std::string ClassName(uint64_t obj);
    std::string ObjectName(uint64_t obj);
    bool        IsA(uint64_t obj, const char* substr);
    std::vector<uint64_t> Actors();                 // from UWorld->PersistentLevel->Actors
    bool        GetCamera(Vec3& loc, FRotator& rot, float& fov);
    void        SetControlRotation(const FRotator& r);
    bool        WorldToScreen(const Vec3& w, Vec2& out); // uses cached camera
    void        UpdateCamera();                      // call once per frame
    bool        GetBoneWorld(uint64_t meshComp, int bone, Vec3& out);
    bool        GetBounds(uint64_t actor, Vec3& origin, Vec3& extent);
    Vec3        ActorLocation(uint64_t actor);
    float       DistanceM(const Vec3& a, const Vec3& b) { return a.Dist(b) / 100.0f; } // uu -> m
}
