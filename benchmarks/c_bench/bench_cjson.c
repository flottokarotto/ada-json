/* SPDX-License-Identifier: 0BSD */

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "cJSON.h"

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
    cJSON *v = cJSON_ParseWithLength(in_a, len_a);
    double t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        cJSON_Delete(v);
        v = cJSON_ParseWithLength(in_a, len_a);
        sk_acc += (size_t)cJSON_GetArraySize(v);
    }
    report("A_Parse", len_a, 20, now_sec() - t0);

    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        int n = cJSON_GetArraySize(v);
        for (int i = 0; i < n; ++i) {
            cJSON *obj = cJSON_GetArrayItem(v, i);
            s_acc += (int64_t)cJSON_GetObjectItemCaseSensitive(obj, "id")->valuedouble;
            s_acc += (int64_t)cJSON_GetObjectItemCaseSensitive(obj, "uid")->valuedouble;
            cJSON *role = cJSON_GetObjectItemCaseSensitive(obj, "role");
            cJSON *active = cJSON_GetObjectItemCaseSensitive(obj, "active");
            if (role && cJSON_IsTrue(active)) {
                nl_acc += strlen(cJSON_GetObjectItemCaseSensitive(obj, "name")->valuestring);
            }
        }
    }
    report("A_Lookup", len_a, 20, now_sec() - t0);

    char *w = cJSON_PrintUnformatted(v); sk_acc += strlen(w); free(w);
    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        char *s = cJSON_PrintUnformatted(v);
        sk_acc += strlen(s);
        free(s);
    }
    report("A_Write", len_a, 20, now_sec() - t0);
    cJSON_Delete(v);

    /* Workload B */
    v = cJSON_ParseWithLength(in_b, len_b);
    t0 = now_sec();
    for (int it = 0; it < 100; ++it) {
        cJSON_Delete(v);
        v = cJSON_ParseWithLength(in_b, len_b);
        sk_acc += cJSON_GetObjectItemCaseSensitive(v, "field_1") ? 1 : 0;
    }
    report("B_Parse", len_b, 100, now_sec() - t0);

    /* cJSON object lookup is O(n), so run 5 iterations of 10k lookups */
    t0 = now_sec();
    for (int it = 0; it < 5; ++it) {
        char key[32];
        for (int k = 0; k < 10000; ++k) {
            int idx = (k % 2000) + 1;
            snprintf(key, sizeof(key), "field_%d", idx);
            s_acc += (int64_t)cJSON_GetObjectItemCaseSensitive(v, key)->valuedouble;
        }
    }
    report("B_Lookup10k", len_b, 5, now_sec() - t0);

    t0 = now_sec();
    for (int it = 0; it < 100; ++it) {
        char *s = cJSON_PrintUnformatted(v);
        sk_acc += strlen(s);
        free(s);
    }
    report("B_Write", len_b, 100, now_sec() - t0);
    cJSON_Delete(v);

    /* Workload C */
    v = cJSON_ParseWithLength(in_c, len_c);
    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        cJSON_Delete(v);
        v = cJSON_ParseWithLength(in_c, len_c);
        sk_acc += (size_t)cJSON_GetArraySize(v);
    }
    report("C_Parse", len_c, 20, now_sec() - t0);

    t0 = now_sec();
    for (int it = 0; it < 20; ++it) {
        char *s = cJSON_PrintUnformatted(v);
        sk_acc += strlen(s);
        free(s);
    }
    report("C_Write", len_c, 20, now_sec() - t0);
    cJSON_Delete(v);

    printf("CHECKSUM Sum=%lld LenA=%zu Sink=%zu\n", (long long)s_acc, nl_acc, sk_acc);
    free(in_a); free(in_b); free(in_c);
    return 0;
}
