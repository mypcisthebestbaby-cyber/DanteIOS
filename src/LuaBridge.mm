#import <Foundation/Foundation.h>
#include "Dante.h"
#include "Assets.h"
#include "Offsets.h"
#include "UE4.h"
#include "Config.h"
#include <string>
#include <vector>
#include <mach/mach.h>
#include <cstdio>

static bool g_luaActive = false;
static std::vector<std::string> g_modules;

// optional: the game's slua state / doString (fill Off::g_slua_state_ptr /
// Off::g_slua_dostring in Offsets.cpp once you have the addresses from IDA)
typedef int (*DanteDoStringFn)(void* L, const char* src, const char* name);

bool LuaBridge_Active() { return g_luaActive; }
int  LuaBridge_ModuleCount() { return (int)g_modules.size(); }

static std::string ReadFile(const std::string& p) {
    FILE* f = fopen(p.c_str(), "rb");
    if (!f) return std::string();
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    fseek(f, 0, SEEK_SET);
    std::string s;
    if (n > 0) {
        s.resize((size_t)n);
        fread(&s[0], 1, (size_t)n, f);
    }
    fclose(f);
    return s;
}

void LuaBridge_Reload() {
    std::string dir = Assets::DataDir() + "/lua";
    Assets::ExtractAll(Assets::DataDir());

    g_modules = Assets::List("lua/");
    g_luaActive = false;
    if (g_modules.empty()) return;

    // Without the game's Slua entry points we can only stage the scripts.
    if (!Off::g_slua_state_ptr || !Off::g_slua_dostring) {
        fprintf(stderr, "[DanteIOS] lua: bridge not configured (staged %zu modules)\n", g_modules.size());
        return;
    }

    uint64_t L = 0;
    if (!Mem::Read(Off::g_slua_state_ptr, &L, 8) || !L) {
        fprintf(stderr, "[DanteIOS] lua: state pointer is null\n");
        return;
    }

    DanteDoStringFn doString = (DanteDoStringFn)Off::g_slua_dostring;
    int ok = 0;
    for (auto& m : g_modules) {
        if (m.size() < 4 || m.substr(m.size() - 4) != ".lua") continue;
        std::string src = ReadFile(Assets::DataDir() + "/" + m);
        if (src.empty()) continue;
        doString((void*)L, src.c_str(), m.c_str());
        ok++;
    }
    g_luaActive = ok > 0;
    fprintf(stderr, "[DanteIOS] lua: ran %d modules (active=%d)\n", ok, (int)g_luaActive);
}

void LuaBridge_Start() {
    LuaBridge_Reload();
}
