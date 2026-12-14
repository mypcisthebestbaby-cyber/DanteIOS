#include "Assets.h"
#include "EmbeddedAssets.h"
#include <zlib.h>
#include <mutex>
#include <map>
#include <cstring>
#include <cstdio>
#include <sys/stat.h>

namespace Assets {

static std::mutex g_mu;
static bool g_ready = false;
static std::map<std::string, std::vector<uint8_t>> g_files;

static int b64val(char c) {
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    if (c == '+') return 62;
    if (c == '/') return 63;
    return -1;
}

static bool Base64Decode(const std::string& in, std::vector<uint8_t>& out) {
    out.clear();
    out.reserve(in.size() * 3 / 4);
    int val = 0, valb = -8;
    for (unsigned char c : in) {
        if (c == '=' || c == '\n' || c == '\r') continue;
        int d = b64val((char)c);
        if (d < 0) continue;
        val = (val << 6) + d;
        valb += 6;
        if (valb >= 0) {
            out.push_back((uint8_t)((val >> valb) & 0xFF));
            valb -= 8;
        }
    }
    return !out.empty();
}

static bool Gunzip(const std::vector<uint8_t>& in, std::vector<uint8_t>& out) {
    z_stream zs;
    memset(&zs, 0, sizeof(zs));
    if (inflateInit2(&zs, 15 + 16) != Z_OK) return false;
    zs.next_in  = (Bytef*)in.data();
    zs.avail_in = (uInt)in.size();

    out.resize(in.size() * 6 + 65536);
    int ret;
    do {
        if (zs.total_out >= out.size())
            out.resize(out.size() * 2);
        zs.next_out  = out.data() + zs.total_out;
        zs.avail_out = (uInt)(out.size() - zs.total_out);
        ret = inflate(&zs, Z_NO_FLUSH);
        if (ret != Z_OK && ret != Z_STREAM_END && ret != Z_BUF_ERROR) {
            inflateEnd(&zs);
            return false;
        }
    } while (ret != Z_STREAM_END);
    out.resize(zs.total_out);
    inflateEnd(&zs);
    return true;
}

static bool ParseBlob(const std::vector<uint8_t>& blob) {
    size_t p = 0;
    auto need = [&](size_t n) { return p + n <= blob.size(); };
    if (!need(4)) return false;
    uint32_t count;
    memcpy(&count, blob.data() + p, 4); p += 4;
    if (count > 4096) return false;
    for (uint32_t i = 0; i < count; i++) {
        if (!need(2)) return false;
        uint16_t nl; memcpy(&nl, blob.data() + p, 2); p += 2;
        if (!need(nl)) return false;
        std::string name((const char*)blob.data() + p, nl); p += nl;
        if (!need(4)) return false;
        uint32_t len; memcpy(&len, blob.data() + p, 4); p += 4;
        if (!need(len)) return false;
        g_files[name].assign(blob.begin() + p, blob.begin() + p + len);
        p += len;
    }
    return true;
}

bool Init() {
    std::lock_guard<std::mutex> lk(g_mu);
    if (g_ready) return !g_files.empty();

    std::string b64;
    for (unsigned int i = 0; i < DanteAssets::kBlobChunkCount; i++)
        b64 += DanteAssets::kBlobB64_CHUNKS[i];

    std::vector<uint8_t> gz;
    if (!Base64Decode(b64, gz)) { g_ready = true; return false; }
    std::vector<uint8_t> blob;
    if (!Gunzip(gz, blob)) { g_ready = true; return false; }

    bool ok = ParseBlob(blob);
    g_ready = true;
    return ok;
}

bool Get(const std::string& name, std::vector<uint8_t>& out) {
    Init();
    std::lock_guard<std::mutex> lk(g_mu);
    auto it = g_files.find(name);
    if (it == g_files.end()) return false;
    out = it->second;
    return true;
}

std::vector<std::string> List(const std::string& prefix) {
    Init();
    std::lock_guard<std::mutex> lk(g_mu);
    std::vector<std::string> r;
    for (auto& kv : g_files)
        if (kv.first.compare(0, prefix.size(), prefix) == 0)
            r.push_back(kv.first);
    return r;
}

std::string DataDir() {
    static std::string dir;
    if (!dir.empty()) return dir;
    const char* home = getenv("HOME");
    if (!home) home = "/var/mobile";
    dir = std::string(home) + "/Documents/DanteIOS";
    mkdir(dir.c_str(), 0755);
    return dir;
}

bool ExtractAll(const std::string& dir) {
    Init();
    ::mkdir(dir.c_str(), 0755);
    std::lock_guard<std::mutex> lk(g_mu);
    for (auto& kv : g_files) {
        std::string path = dir + "/" + kv.first;
        // create subdirs
        size_t pos = 0;
        while ((pos = path.find('/', pos + 1)) != std::string::npos)
            mkdir(path.substr(0, pos).c_str(), 0755);
        FILE* f = fopen(path.c_str(), "wb");
        if (!f) continue;
        fwrite(kv.second.data(), 1, kv.second.size(), f);
        fclose(f);
    }
    return true;
}

} // namespace Assets
