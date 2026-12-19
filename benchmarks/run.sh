#!/usr/bin/env bash
# SPDX-License-Identifier: 0BSD
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="${SCRIPT_DIR}/data"
THIRD_PARTY="${SCRIPT_DIR}/third_party"
C_BENCH="${SCRIPT_DIR}/c_bench"
C_BIN="${SCRIPT_DIR}/c_bin"
ADA_BENCH="${SCRIPT_DIR}/ada_bench"

CJSON_TAG="v1.7.19"
YYJSON_TAG="0.13.0"
NLOHMANN_TAG="v3.12.0"
SIMDJSON_TAG="v5.4.1"

echo "=== Generating shared JSON workloads ==="
python3 "${SCRIPT_DIR}/generate_data.py" "${DATA_DIR}"

mkdir -p "${THIRD_PARTY}" "${C_BIN}"

echo "=== Fetching pinned C/C++ JSON libraries (if missing) ==="
[[ -f "${THIRD_PARTY}/cJSON.h" ]] || \
  curl -fsSL -o "${THIRD_PARTY}/cJSON.h" "https://raw.githubusercontent.com/DaveGamble/cJSON/${CJSON_TAG}/cJSON.h"
[[ -f "${THIRD_PARTY}/cJSON.c" ]] || \
  curl -fsSL -o "${THIRD_PARTY}/cJSON.c" "https://raw.githubusercontent.com/DaveGamble/cJSON/${CJSON_TAG}/cJSON.c"
[[ -f "${THIRD_PARTY}/yyjson.h" ]] || \
  curl -fsSL -o "${THIRD_PARTY}/yyjson.h" "https://raw.githubusercontent.com/ibireme/yyjson/${YYJSON_TAG}/src/yyjson.h"
[[ -f "${THIRD_PARTY}/yyjson.c" ]] || \
  curl -fsSL -o "${THIRD_PARTY}/yyjson.c" "https://raw.githubusercontent.com/ibireme/yyjson/${YYJSON_TAG}/src/yyjson.c"
[[ -f "${THIRD_PARTY}/json.hpp" ]] || \
  curl -fsSL -o "${THIRD_PARTY}/json.hpp" "https://github.com/nlohmann/json/releases/download/${NLOHMANN_TAG}/json.hpp"
[[ -f "${THIRD_PARTY}/simdjson.h" ]] || \
  curl -fsSL -o "${THIRD_PARTY}/simdjson.h" "https://github.com/simdjson/simdjson/releases/download/${SIMDJSON_TAG}/simdjson.h"
[[ -f "${THIRD_PARTY}/simdjson.cpp" ]] || \
  curl -fsSL -o "${THIRD_PARTY}/simdjson.cpp" "https://github.com/simdjson/simdjson/releases/download/${SIMDJSON_TAG}/simdjson.cpp"

echo "=== Building Ada benchmarks (release mode, -O2 -gnatn) ==="
(cd "${ADA_BENCH}" && alr -n --no-color build --profiles=*=release)

echo "=== Building C/C++ benchmarks (-O2) ==="
gcc -O2 -I"${THIRD_PARTY}" "${C_BENCH}/bench_cjson.c" "${THIRD_PARTY}/cJSON.c" -lm -o "${C_BIN}/bench_cjson"
gcc -O2 -I"${THIRD_PARTY}" "${C_BENCH}/bench_yyjson.c" "${THIRD_PARTY}/yyjson.c" -o "${C_BIN}/bench_yyjson"
g++ -O2 -std=c++17 -I"${THIRD_PARTY}" "${C_BENCH}/bench_nlohmann.cpp" -o "${C_BIN}/bench_nlohmann"
g++ -O2 -std=c++17 -I"${THIRD_PARTY}" "${C_BENCH}/bench_simdjson.cpp" "${THIRD_PARTY}/simdjson.cpp" -o "${C_BIN}/bench_simdjson"

echo ""
OUT_LOG="${DATA_DIR}/last_run.txt"
{
  echo "=== 1. Ada_JSON ==="
  "${ADA_BENCH}/bin/bench_ada_json" "${DATA_DIR}"
  echo "=== 2. GNATCOLL.JSON ==="
  "${ADA_BENCH}/bin/bench_gnatcoll_json" "${DATA_DIR}"
  echo "=== 3. cJSON ${CJSON_TAG} ==="
  "${C_BIN}/bench_cjson" "${DATA_DIR}"
  echo "=== 4. nlohmann/json ${NLOHMANN_TAG} ==="
  "${C_BIN}/bench_nlohmann" "${DATA_DIR}"
  echo "=== 5. yyjson ${YYJSON_TAG} ==="
  "${C_BIN}/bench_yyjson" "${DATA_DIR}"
  echo "=== 6. simdjson ${SIMDJSON_TAG} (dom::parser reused) ==="
  "${C_BIN}/bench_simdjson" "${DATA_DIR}"
} | tee "${OUT_LOG}"

python3 "${SCRIPT_DIR}/score.py" "${OUT_LOG}"
