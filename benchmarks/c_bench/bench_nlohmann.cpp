// SPDX-License-Identifier: 0BSD

#include <chrono>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <sstream>
#include <string>
#include "json.hpp"

using json = nlohmann::json;

static std::string load_file(const std::string &path) {
    std::ifstream ifs(path, std::ios::binary);
    std::ostringstream oss;
    oss << ifs.rdbuf();
    return oss.str();
}

static double now_sec() {
    using clock = std::chrono::steady_clock;
    return std::chrono::duration<double>(clock::now().time_since_epoch()).count();
}

static void report(const char *label, size_t bytes, int iters, double secs) {
    double ms = secs * 1000.0 / (double)iters;
    double mb = ((double)bytes * (double)iters / (1024.0 * 1024.0)) / secs;
    std::printf("%s ms/iter=%.4f MB/s=%.2f\n", label, ms, mb);
}

int main(int argc, char **argv) {
    const std::string dir = (argc >= 2) ? argv[1] : "data";
    std::string in_a = load_file(dir + "/workload_a.json");
    std::string in_b = load_file(dir + "/workload_b.json");
    std::string in_c = load_file(dir + "/workload_c.json");

    int64_t s_acc = 0;
    size_t nl_acc = 0, sk_acc = 0;

    /* Workload A */
    json v = json::parse(in_a);
    double t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        v = json::parse(in_a);
        sk_acc += v.size();
    }
    report("A_Parse", in_a.size(), 20, now_sec() - t0);

    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        for (const auto &obj : v) {
            s_acc += obj.at("id").get<int64_t>();
            s_acc += obj.at("uid").get<int64_t>();
            if (obj.contains("role") && obj.at("active").get<bool>()) {
                nl_acc += obj.at("name").get_ref<const std::string &>().size();
            }
        }
    }
    report("A_Lookup", in_a.size(), 20, now_sec() - t0);

    { std::string w = v.dump(); sk_acc += w.size(); }
    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        std::string s = v.dump();
        sk_acc += s.size();
    }
    report("A_Write", in_a.size(), 20, now_sec() - t0);

    /* Workload B */
    v = json::parse(in_b);
    t0 = now_sec();
    for (int it = 0; it < 100; ++it) {
        v = json::parse(in_b);
        sk_acc += v.size();
    }
    report("B_Parse", in_b.size(), 100, now_sec() - t0);

    t0 = now_sec();
    for (int it = 0; it < 50; ++it) {
        for (int k = 0; k < 10000; ++k) {
            int idx = (k % 2000) + 1;
            s_acc += v.at("field_" + std::to_string(idx)).get<int64_t>();
        }
    }
    report("B_Lookup10k", in_b.size(), 50, now_sec() - t0);

    t0 = now_sec();
    for (int it = 0; it < 100; ++it) {
        std::string s = v.dump();
        sk_acc += s.size();
    }
    report("B_Write", in_b.size(), 100, now_sec() - t0);

    /* Workload C */
    v = json::parse(in_c);
    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        v = json::parse(in_c);
        sk_acc += v.size();
    }
    report("C_Parse", in_c.size(), 20, now_sec() - t0);

    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        std::string s = v.dump();
        sk_acc += s.size();
    }
    report("C_Write", in_c.size(), 20, now_sec() - t0);

    std::printf("CHECKSUM Sum=%lld LenA=%zu Sink=%zu\n", (long long)s_acc, nl_acc, sk_acc);
    return 0;
}
