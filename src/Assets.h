#pragma once
#include <string>
#include <vector>
#include <cstdint>

namespace Assets {
    // unpacks the embedded blob once (lazy, thread-safe)
    bool        Init();
    bool        Get(const std::string& name, std::vector<uint8_t>& out);
    std::vector<std::string> List(const std::string& prefix);
    bool        ExtractAll(const std::string& dir);
    std::string DataDir();       // writable dir for temp extracted files
}
