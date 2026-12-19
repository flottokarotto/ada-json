/* SPDX-License-Identifier: 0BSD */

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "yyjson.h"

static char *load_file(const char *path, size_t *out_len) {
    FILE *f = fopen(path, "rb");
    if (!f) { perror(path); exit(1); }
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *buf = (char *)malloc((size_t)sz + 1);
    if (!buf) exit(1);
    size_t n = fread(buf, 1, (size_t)sz, f);
    fclose(f);
    buf[n] = '\0';
    *out_len = n;
    return buf;
}

static double now_sec(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

static void report(const char *label, size_t bytes, int iters, double secs) {
    double ms = secs * 1000.0 / (double)iters;
    double mb = ((double)bytes * (double)iters / (1024.0 * 1024.0)) / secs;
    printf("%s ms/iter=%.4f MB/s=%.2f\n", label, ms, mb);
}

int main(int argc, char **argv) {
    const char *dir = (argc >= 2) ? argv[1] : "data";
    char p[1024];
    size_t len_a, len_b, len_c;
    snprintf(p, sizeof(p), "%s/workload_a.json", dir); char *in_a = load_file(p, &len_a);
    snprintf(p, sizeof(p), "%s/workload_b.json", dir); char *in_b = load_file(p, &len_b);
    snprintf(p, sizeof(p), "%s/workload_c.json", dir); char *in_c = load_file(p, &len_c);

    int64_t s_acc = 0;
    size_t nl_acc = 0, sk_acc = 0;

    /* Workload A */
    yyjson_doc *doc = yyjson_read(in_a, len_a, 0);
    double t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        yyjson_doc_free(doc);
        doc = yyjson_read(in_a, len_a, 0);
        sk_acc += yyjson_arr_size(yyjson_doc_get_root(doc));
    }
    report("A_Parse", len_a, 20, now_sec() - t0);

    yyjson_val *root = yyjson_doc_get_root(doc);
    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        size_t idx, max;
        yyjson_val *obj;
        yyjson_arr_foreach(root, idx, max, obj) {
            s_acc += yyjson_get_sint(yyjson_obj_get(obj, "id"));
            s_acc += yyjson_get_sint(yyjson_obj_get(obj, "uid"));
            yyjson_val *role = yyjson_obj_get(obj, "role");
            yyjson_val *active = yyjson_obj_get(obj, "active");
            if (role && yyjson_get_bool(active)) {
                nl_acc += yyjson_get_len(yyjson_obj_get(obj, "name"));
            }
        }
    }
    report("A_Lookup", len_a, 20, now_sec() - t0);

    size_t wl = 0;
    char *w = yyjson_write(doc, 0, &wl); sk_acc += wl; free(w);
    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        char *s = yyjson_write(doc, 0, &wl);
        sk_acc += wl;
        free(s);
    }
    report("A_Write", len_a, 20, now_sec() - t0);
    yyjson_doc_free(doc);

    /* Workload B */
    doc = yyjson_read(in_b, len_b, 0);
    t0 = now_sec();
    for (int it = 0; it < 100; ++it) {
        yyjson_doc_free(doc);
        doc = yyjson_read(in_b, len_b, 0);
        sk_acc += yyjson_obj_size(yyjson_doc_get_root(doc));
    }
    report("B_Parse", len_b, 100, now_sec() - t0);

    /* yyjson_obj_get is O(n), so run 5 iterations of 10k lookups */
    root = yyjson_doc_get_root(doc);
    t0 = now_sec();
    for (int it = 0; it < 5; ++it) {
        char key[32];
        for (int k = 0; k < 10000; ++k) {
            int idx = (k % 2000) + 1;
            snprintf(key, sizeof(key), "field_%d", idx);
            s_acc += yyjson_get_sint(yyjson_obj_get(root, key));
        }
    }
    report("B_Lookup10k", len_b, 5, now_sec() - t0);

    t0 = now_sec();
    for (int it = 0; it < 100; ++it) {
        char *s = yyjson_write(doc, 0, &wl);
        sk_acc += wl;
        free(s);
    }
    report("B_Write", len_b, 100, now_sec() - t0);
    yyjson_doc_free(doc);

    /* Workload C */
    doc = yyjson_read(in_c, len_c, 0);
    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        yyjson_doc_free(doc);
        doc = yyjson_read(in_c, len_c, 0);
        sk_acc += yyjson_arr_size(yyjson_doc_get_root(doc));
    }
    report("C_Parse", len_c, 20, now_sec() - t0);

    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        char *s = yyjson_write(doc, 0, &wl);
        sk_acc += wl;
        free(s);
    }
    report("C_Write", len_c, 20, now_sec() - t0);
    yyjson_doc_free(doc);

    printf("CHECKSUM Sum=%lld LenA=%zu Sink=%zu\n", (long long)s_acc, nl_acc, sk_acc);
    free(in_a); free(in_b); free(in_c);
    return 0;
}
