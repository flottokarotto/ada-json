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

The script generates the workloads into `benchmarks/data/`, downloads pinned third-party sources (`cJSON v1.7.19`, `yyjson 0.13.0`, `nlohmann/json v3.12.0`, `simdjson v5.4.1`) if not yet present, compiles all benchmarks at `-O2` (Ada with `-gnatn`), runs them sequentially, and prints a checksum-verified **1..100 ranking** via `benchmarks/score.py`.

## Scoring System (1..100 Points)

`benchmarks/score.py` assigns a log-scaled score per metric from `1` (slowest) to `100` (fastest):

`score(t) = 1 + 99 * (log(t_max) - log(t)) / (log(t_max) - log(t_min))`

- **Parse:** mean of `A_Parse`, `B_Parse`, `C_Parse`
- **Lookup:** mean of `A_Lookup`, `B_Lookup10k`
- **Write:** mean of `A_Write`, `B_Write`, `C_Write` (`n/a` for read-only parsers)
- **Overall:** mean of the available category scores (rounded to `1..100`).

### Reference Ranking (AMD Ryzen 7 3700X, GCC/GNAT 16.1.0, `-O2`)

| Rang | Bibliothek | Gesamt | Parse | Lookup | Write | Hinweis |
| ---: | --- | ---: | ---: | ---: | ---: | --- |
| 1 | `yyjson 0.13.0` | **83** | 90 | 58 | 100 | |
| 2 | `simdjson v5.4.1` | **74** | 99 | 49 | n/a | read-only (ohne Write) |
| 3 | `nlohmann/json v3.12.0` | **40** | 15 | 80 | 26 | |
| 4 | **`Ada_JSON`** | **39** | 15 | 67 | 35 | |
| 5 | `GNATCOLL.JSON` | **25** | 4 | 64 | 6 | |
| 6 | `cJSON v1.7.19` | **17** | 28 | 1 | 23 | |

## Workloads

- **A (`workload_a.json`, 672,787 bytes):** JSON array of 5,000 structured objects (each with 7 fields: `id`, 47-bit `uid`, `name`, `active`, `score`, `role`, and `tags` array).
- **B (`workload_b.json`, 35,309 bytes):** Single JSON object with 2,000 fields (`field_1` .. `field_2000`).
- **C (`workload_c.json`, 981,394 bytes):** JSON array of 5,000 long strings (~195 bytes each, every 10th containing escape sequences).

All `Parse` benchmarks include freeing the parsed DOM inside the timed loop to match Ada controlled finalization. `simdjson` reuses `dom::parser` as designed and is read-only (`Write = n/a`).

## Reference Results (AMD Ryzen 7 3700X, GCC/GNAT 16.1.0, `-O2`)

| Benchmark | `Ada_JSON 0.2.0` | `GNATCOLL.JSON 26.0.0` | `cJSON v1.7.19` | `nlohmann/json v3.12.0` | `yyjson 0.13.0` | `simdjson v5.4.1` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **A_Parse** (673 KB) | 23.59 ms (27 MB/s) | 33.42 ms (19 MB/s) | 35.39 ms (18 MB/s) | 20.11 ms (32 MB/s) | 1.23 ms (524 MB/s) | 0.87 ms (741 MB/s) |
| **A_Lookup** (20k accesses) | 2.67 ms (240 MB/s) | 2.80 ms (229 MB/s) | 36.42 ms (18 MB/s) | 1.13 ms (570 MB/s) | 0.15 ms (4172 MB/s) | 0.15 ms (4299 MB/s) |
| **A_Write** (673 KB) | 5.21 ms (123 MB/s) | 8.64 ms (74 MB/s) | 12.65 ms (51 MB/s) | 3.52 ms (182 MB/s) | 0.63 ms (1016 MB/s) | n/a |
| **B_Parse** (35 KB, 2k keys) | 1.26 ms (27 MB/s) | 1.31 ms (26 MB/s) | 0.34 ms (99 MB/s) | 0.95 ms (35 MB/s) | 0.02 ms (1587 MB/s) | 0.03 ms (1017 MB/s) |
| **B_Lookup10k** (10k in 2k) | 1.45 ms | 2.09 ms | 38.91 ms | 1.41 ms | 25.56 ms | 39.01 ms |
| **B_Write** (35 KB) | 0.13 ms (266 MB/s) | 0.32 ms (106 MB/s) | 0.20 ms (172 MB/s) | 0.22 ms (156 MB/s) | 0.02 ms (1418 MB/s) | n/a |
| **C_Parse** (981 KB strings) | 2.88 ms (325 MB/s) | 11.25 ms (83 MB/s) | 2.11 ms (443 MB/s) | 6.42 ms (146 MB/s) | 0.51 ms (1820 MB/s) | 0.19 ms (5024 MB/s) |
| **C_Write** (981 KB strings) | 2.00 ms (468 MB/s) | 5.60 ms (167 MB/s) | 1.67 ms (561 MB/s) | 4.62 ms (203 MB/s) | 0.40 ms (2350 MB/s) | n/a |

> `B_Lookup10k` runs 50 iterations for `Ada_JSON`, `GNATCOLL.JSON`, and `nlohmann/json` (checksum `Sum=9007199258101850000`) and 5 iterations for `cJSON`, `yyjson`, and `simdjson` (checksum `Sum=9007199254950275000`), as the latter perform linear key scans.
