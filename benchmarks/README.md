# Benchmarks

Reproducible side-by-side benchmark comparing **`Ada_JSON`** against **`GNATCOLL.JSON`** and popular C/C++ JSON libraries (**`cJSON`**, **`nlohmann/json`**, **`yyjson`**, **`simdjson`**) on identical JSON payloads with checksum verification.

## Prerequisites

- `alr` (Alire, with GNAT toolchain)
- `gcc` and `g++`
- `python3`
- `curl` (downloads pinned C/C++ single-header / 2-file sources into `benchmarks/third_party/`, ignored by git)

## Running

```bash
./benchmarks/run.sh
```

The script generates the workloads into `benchmarks/data/`, downloads pinned third-party sources (`cJSON v1.7.19`, `yyjson 0.13.0`, `nlohmann/json v3.12.0`, `simdjson v5.4.1`) if not yet present, compiles all benchmarks at `-O2` (Ada with `-gnatn`), and runs them sequentially.

## Workloads

- **A (`workload_a.json`, 672,787 bytes):** JSON array of 5,000 structured objects (each with 7 fields: `id`, 47-bit `uid`, `name`, `active`, `score`, `role`, and `tags` array).
- **B (`workload_b.json`, 35,309 bytes):** Single JSON object with 2,000 fields (`field_1` .. `field_2000`).
- **C (`workload_c.json`, 981,394 bytes):** JSON array of 5,000 long strings (~195 bytes each, every 10th containing escape sequences).

All `Parse` benchmarks include freeing the parsed DOM inside the timed loop to match Ada controlled finalization. `simdjson` reuses `dom::parser` as designed and is read-only (`Write = n/a`).

## Reference Results (AMD Ryzen 7 3700X, GCC/GNAT 16.1.0, `-O2`)

| Benchmark | `Ada_JSON 0.2.0` | `GNATCOLL.JSON 26.0.0` | `cJSON v1.7.19` | `nlohmann/json v3.12.0` | `yyjson 0.13.0` | `simdjson v5.4.1` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **A_Parse** (673 KB) | 36.32 ms (18 MB/s) | 35.02 ms (18 MB/s) | 36.09 ms (18 MB/s) | 18.56 ms (35 MB/s) | 1.31 ms (490 MB/s) | 0.71 ms (902 MB/s) |
| **A_Lookup** (20k accesses) | 4.80 ms (134 MB/s) | 3.52 ms (182 MB/s) | 36.72 ms (17 MB/s) | 0.81 ms (793 MB/s) | 0.14 ms (4460 MB/s) | 0.17 ms (3718 MB/s) |
| **A_Write** (673 KB) | 7.05 ms (91 MB/s) | 8.94 ms (72 MB/s) | 11.98 ms (54 MB/s) | 3.65 ms (176 MB/s) | 0.66 ms (967 MB/s) | n/a |
| **B_Parse** (35 KB, 2k keys) | 1.43 ms (24 MB/s) | 1.27 ms (26 MB/s) | 0.34 ms (99 MB/s) | 0.96 ms (35 MB/s) | 0.02 ms (1541 MB/s) | 0.04 ms (796 MB/s) |
| **B_Lookup10k** (10k in 2k) | 1.63 ms | 2.29 ms | 38.02 ms | 1.29 ms | 28.07 ms | 31.85 ms |
| **B_Write** (35 KB) | 0.24 ms (138 MB/s) | 0.32 ms (105 MB/s) | 0.19 ms (178 MB/s) | 0.18 ms (184 MB/s) | 0.02 ms (1761 MB/s) | n/a |
| **C_Parse** (981 KB strings) | 3.20 ms (292 MB/s) | 12.00 ms (78 MB/s) | 1.69 ms (553 MB/s) | 7.06 ms (133 MB/s) | 0.53 ms (1752 MB/s) | 0.18 ms (5065 MB/s) |
| **C_Write** (981 KB strings) | 2.32 ms (404 MB/s) | 6.13 ms (153 MB/s) | 1.27 ms (739 MB/s) | 3.23 ms (290 MB/s) | 0.31 ms (3061 MB/s) | n/a |

> `B_Lookup10k` runs 50 iterations for `Ada_JSON`, `GNATCOLL.JSON`, and `nlohmann/json` (checksum `Sum=9007199258101850000`) and 5 iterations for `cJSON`, `yyjson`, and `simdjson` (checksum `Sum=9007199254950275000`), as the latter perform linear key scans.
