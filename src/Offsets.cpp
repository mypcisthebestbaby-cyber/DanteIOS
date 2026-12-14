#include "Offsets.h"
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <mach/vm_region.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <string.h>
#include <string>
#include <vector>
#include <algorithm>
#include <stdio.h>

namespace Off {

uintptr_t g_world   = 0;
uintptr_t g_names   = 0;
uintptr_t g_objects = 0;
uintptr_t g_slua_state_ptr = 0;
uintptr_t g_slua_dostring  = 0;

// ----------------------------------------------------------------------------
//  readable-region map (so we can dereference candidate pointers safely)
// ----------------------------------------------------------------------------
struct Region { uint64_t start, end; };

static std::vector<Region> g_regions;

static void BuildRegionMap() {
    g_regions.clear();
    mach_vm_address_t addr = 0x100000000ULL;
    while (true) {
        mach_vm_size_t size = 0;
        natural_t depth = 1;
        vm_region_submap_info_data_64_t info;
        mach_msg_type_number_t count = VM_REGION_SUBMAP_INFO_COUNT_64;
        kern_return_t kr = mach_vm_region_recurse(mach_task_self(), &addr, &size, &depth,
                                                  (vm_region_recurse_info_t)&info, &count);
        if (kr != KERN_SUCCESS) break;
        if (size && (info.protection & VM_PROT_READ))
            g_regions.push_back({ (uint64_t)addr, (uint64_t)(addr + size) });
        addr += size;
        if (addr > 0x800000000000ULL) break;
    }
    std::sort(g_regions.begin(), g_regions.end(),
              [](const Region& a, const Region& b){ return a.start < b.start; });
}

static inline bool Readable(uint64_t p, size_t n = 8) {
    if (!p) return false;
    auto it = std::upper_bound(g_regions.begin(), g_regions.end(), p,
                               [](uint64_t v, const Region& r){ return v < r.start; });
    if (it == g_regions.begin()) return false;
    --it;
    return p >= it->start && (p + n) <= it->end;
}

template <class T> static inline T Rd(uint64_t p) { return *(const T*)p; }

// ----------------------------------------------------------------------------
//  image segments
// ----------------------------------------------------------------------------
struct Seg { const char* name; uint64_t vmaddr; uint64_t vmsize; uint64_t fileoff; };

static std::vector<Seg> g_segs;
static uint64_t g_slide = 0;
static uint64_t g_base  = 0;

static void LoadSegments() {
    g_segs.clear();
    const struct mach_header_64* mh = (const struct mach_header_64*)_dyld_get_image_header(0);
    g_base  = (uint64_t)mh;
    g_slide = (uint64_t)_dyld_get_image_vmaddr_slide(0);
    const struct load_command* lc = (const struct load_command*)(mh + 1);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64* s = (const struct segment_command_64*)lc;
            g_segs.push_back({ s->segname, s->vmaddr, s->vmsize, s->fileoff });
        }
        lc = (const struct load_command*)((const char*)lc + lc->cmdsize);
    }
}

// returns runtime address range (raw memory) of a segment
static bool SegRange(const char* name, uint64_t& start, uint64_t& size) {
    for (auto& s : g_segs) {
        if (strcmp(s.name, name) == 0) {
            start = s.vmaddr + g_slide;
            size  = s.vmsize;
            return true;
        }
    }
    return false;
}

// ----------------------------------------------------------------------------
//  byte pattern scan
// ----------------------------------------------------------------------------
static uint64_t FindBytes(uint64_t start, uint64_t size, const char* sig) {
    const char* p = (const char*)start;
    const size_t n = strlen(sig);
    void* hit = memmem(p, (size_t)size, sig, n);
    return hit ? (uint64_t)hit : 0;
}

// ----------------------------------------------------------------------------
//  FName -> string
// ----------------------------------------------------------------------------
static std::string ReadAnsi(uint64_t p) {
    char buf[160];
    size_t i = 0;
    for (; i < sizeof(buf) - 1; i++) {
        char c = *(const char*)(p + i);
        if (!c) break;
        buf[i] = c;
    }
    buf[i] = 0;
    return std::string(buf);
}

std::string FNameToString(int32_t idx) {
    if (!g_names || idx < 0) return std::string();
    if (kNameLayout == 0) {
        // legacy TNameEntryArray { TArray<FNameEntry*> Chunks; }
        const int CHUNK = 16384;
        uint64_t chunksPtr = Rd<uint64_t>(g_names + 0);
        if (!Readable(chunksPtr)) return std::string();
        uint64_t chunk = Rd<uint64_t>(chunksPtr + (uint64_t)(idx / CHUNK) * 8);
        if (!Readable(chunk)) return std::string();
        uint64_t entry = chunk + (uint64_t)(idx % CHUNK) * FNameEntry_Stride;
        if (!Readable(entry + FNameEntry_DataOffset)) return std::string();
        uint32_t hdr = Rd<uint32_t>(entry + FNameEntry_LenOffset);
        uint32_t len = hdr & 0x3FF;
        if (len == 0 || len > 120) return std::string();
        uint64_t str = entry + FNameEntry_DataOffset;
        if (!Readable(str, len + 1)) return std::string();
        return ReadAnsi(str);
    } else {
        // FNamePool — blocks of 64KB, 2-byte header per entry
        uint64_t blocks = g_names + 8;
        uint64_t block = Rd<uint64_t>(blocks + (uint64_t)(idx >> 16) * 8);
        if (!Readable(block)) return std::string();
        uint64_t entry = block + (uint64_t)(idx & 0xFFFF) * 2;
        if (!Readable(entry + 2)) return std::string();
        uint16_t hdr = Rd<uint16_t>(entry);
        uint32_t len = hdr >> 6;
        bool wide = (hdr >> 1) & 1;
        if (!len || len > 120) return std::string();
        if (wide) {
            std::string s;
            uint64_t p = entry + 2;
            for (uint32_t i = 0; i < len; i++) {
                uint16_t ch = Rd<uint16_t>(p + i * 2);
                s.push_back(ch < 128 ? (char)ch : '?');
            }
            return s;
        }
        return ReadAnsi(entry + 2);
    }
}

// ----------------------------------------------------------------------------
//  Resolve GNames — locate the "None\0ByteProperty\0" pool, then the global
//  pointing to it.
// ----------------------------------------------------------------------------
static void ResolveGNames() {
    if (g_names) return;
    uint64_t start, size;
    if (!SegRange("__TEXT", start, size)) return;

    const char* sig = "None\0ByteProperty\0";
    uint64_t hit = 0;
    for (uint64_t p = start; p + 32 < start + size; ) {
        uint64_t h = FindBytes(p, (start + size) - p, sig);
        if (!h) break;
        // sanity: make sure it looks like a name pool (followed by IntProperty)
        char nxt[64];
        memcpy(nxt, (const void*)(h + 18), 64);
        if (strncmp(nxt, "IntProperty", 11) == 0) { hit = h; break; }
        p = h + 1;
    }
    if (!hit) return;

    // entry header is right before the string
    uint64_t entry0 = hit - FNameEntry_DataOffset;

    // chunk pointer array elem -> scan data segment
    uint64_t dataStart, dataSize;
    if (!SegRange("__DATA", dataStart, dataSize)) return;

    for (uint64_t p = dataStart; p + 8 <= dataStart + dataSize; p += 8) {
        if (Rd<uint64_t>(p) != entry0) continue;
        // p is &Chunks[0]; the object that starts with that pointer is the
        // TNameEntryArray itself
        uint64_t arrObj = p;
        // find a global holding arrObj
        for (uint64_t q = dataStart; q + 8 <= dataStart + dataSize; q += 8) {
            if (Rd<uint64_t>(q) == arrObj) {
                g_names = q;
                return;
            }
        }
        // fallback: the TArray data pointer itself
        if (!g_names) g_names = arrObj;
    }
}

// ----------------------------------------------------------------------------
//  Resolve GWorld — scan data for a pointer to an object whose class is
//  "World" and whose PersistentLevel is a "Level"
// ----------------------------------------------------------------------------
static bool ClassNameIs(uint64_t obj, const char* want) {
    if (!Readable(obj, 0x40)) return false;
    uint64_t cls = Rd<uint64_t>(obj + UObject_ClassPrivate);
    if (!Readable(cls, 0x40)) return false;
    int32_t nameIdx = Rd<int32_t>(cls + UObject_NamePrivate);
    std::string n = FNameToString(nameIdx);
    return n == want;
}

static void ResolveGWorld() {
    if (g_world) return;
    uint64_t dataStart, dataSize;
    if (!SegRange("__DATA", dataStart, dataSize)) return;

    for (uint64_t p = dataStart; p + 8 <= dataStart + dataSize; p += 8) {
        uint64_t cand = Rd<uint64_t>(p);
        if (cand < 0x100000000ULL) continue;
        if (!Readable(cand, 0x40)) continue;
        if (!ClassNameIs(cand, "World")) continue;
        uint64_t level = Rd<uint64_t>(cand + UWorld_PersistentLevel);
        if (!Readable(level, 0x40)) continue;
        if (!ClassNameIs(level, "Level")) continue;
        g_world = p;                 // address of the global variable
        return;
    }
}

void Init() {
    BuildRegionMap();
    LoadSegments();
    ResolveGNames();
    ResolveGWorld();
    fprintf(stderr, "[DanteIOS] g_names=%p g_world=%p\n", (void*)g_names, (void*)g_world);
}

uint64_t BaseAddress() { return g_base; }

} // namespace Off
