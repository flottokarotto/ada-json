#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Generate shared JSON benchmark workloads for Ada_JSON comparisons."""

import os
import sys


def main() -> None:
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "data"
    )
    os.makedirs(out_dir, exist_ok=True)

    # Workload A: array of 5,000 structured objects (~673 KB)
    items_a = []
    for i in range(1, 5001):
        items_a.append(
            f'{{"id":{i},"uid":{90071992540000 + 1000 + i},"name":"user_item_{i}",'
            f'"active":true,"score":123.456,"role":"developer","tags":["ada","json","fast"]}}'
        )
    wa = "[" + ",".join(items_a) + "]"
    with open(os.path.join(out_dir, "workload_a.json"), "w", encoding="utf-8") as f:
        f.write(wa)

    # Workload B: single object with 2,000 fields (~35 KB)
    items_b = [f'"field_{i}":{i * 7}' for i in range(1, 2001)]
    wb = "{" + ",".join(items_b) + "}"
    with open(os.path.join(out_dir, "workload_b.json"), "w", encoding="utf-8") as f:
        f.write(wb)

    # Workload C: array of 5,000 long strings (~981 KB)
    long_tail = "a" * 180
    items_c = []
    for i in range(1, 5001):
        if i % 10 == 0:
            items_c.append(f'"prefix_{i}\\n\\t\\"escaped\\\\_{long_tail}"')
        else:
            items_c.append(f'"prefix_{i}_{long_tail}"')
    wc = "[" + ",".join(items_c) + "]"
    with open(os.path.join(out_dir, "workload_c.json"), "w", encoding="utf-8") as f:
        f.write(wc)

    for name, s in [
        ("workload_a.json", wa),
        ("workload_b.json", wb),
        ("workload_c.json", wc),
    ]:
        print(f"{name}: {len(s.encode('utf-8'))} bytes")


if __name__ == "__main__":
    main()
