// SPDX-License-Identifier: 0BSD

#include <chrono>
#include <cstdint>
#include <cstdio>
#include <string>
#include "simdjson.h"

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
    simdjson::padded_string in_a = simdjson::padded_string::load(dir + "/workload_a.json");
    simdjson::padded_string in_b = simdjson::padded_string::load(dir + "/workload_b.json");
    simdjson::padded_string in_c = simdjson::padded_string::load(dir + "/workload_c.json");

    simdjson::dom::parser parser;
    simdjson::dom::element doc;
    int64_t s_acc = 0;
    size_t nl_acc = 0, sk_acc = 0;

    /* Workload A */
    doc = parser.parse(in_a);
    double t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        doc = parser.parse(in_a);
        sk_acc += doc.get_array().size();
    }
    report("A_Parse", in_a.size(), 20, now_sec() - t0);

    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        for (simdjson::dom::element obj : doc.get_array()) {
            s_acc += int64_t(obj["id"]);
            s_acc += int64_t(obj["uid"]);
            simdjson::dom::element role;
            if (obj["role"].get(role) == simdjson::SUCCESS && bool(obj["active"])) {
                std::string_view sv = obj["name"];
                nl_acc += sv.size();
            }
        }
    }
    report("A_Lookup", in_a.size(), 20, now_sec() - t0);
    std::printf("A_Write ms/iter=n/a MB/s=n/a\n");

    /* Workload B */
    doc = parser.parse(in_b);
    t0 = now_sec();
    for (int it = 0; it < 100; ++it) {
        doc = parser.parse(in_b);
        sk_acc += doc.get_object().size();
    }
    report("B_Parse", in_b.size(), 100, now_sec() - t0);

    /* simdjson dom::element object lookup is O(n), so run 5 iterations of 10k lookups */
    t0 = now_sec();
    for (int it = 0; it < 5; ++it) {
        for (int k = 0; k < 10000; ++k) {
            int idx = (k % 2000) + 1;
            std::string key = "field_" + std::to_string(idx);
            s_acc += int64_t(doc[key]);
        }
    }
    report("B_Lookup10k", in_b.size(), 5, now_sec() - t0);
    std::printf("B_Write ms/iter=n/a MB/s=n/a\n");

    /* Workload C */
    doc = parser.parse(in_c);
    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        doc = parser.parse(in_c);
        sk_acc += doc.get_array().size();
    }
    report("C_Parse", in_c.size(), 20, now_sec() - t0);
    std::printf("C_Write ms/iter=n/a MB/s=n/a\n");

    std::printf("CHECKSUM Sum=%lld LenA=%zu Sink=%zu\n", (long long)s_acc, nl_acc, sk_acc);
    return 0;
}
