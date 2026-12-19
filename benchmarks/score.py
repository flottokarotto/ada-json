#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Parse benchmark output, verify checksums, and print a 1..100 ranking."""

import math
import re
import sys
from typing import Dict, List, Optional

EXPECTED_LEN_A = 1377860
EXPECTED_SUMS = {9007199258101850000, 9007199254950275000}

PARSE_METRICS = ["A_Parse", "B_Parse", "C_Parse"]
LOOKUP_METRICS = ["A_Lookup", "B_Lookup10k"]
WRITE_METRICS = ["A_Write", "B_Write", "C_Write"]
ALL_METRICS = [
    "A_Parse",
    "A_Lookup",
    "A_Write",
    "B_Parse",
    "B_Lookup10k",
    "B_Write",
    "C_Parse",
    "C_Write",
]

HEADER_RE = re.compile(r"^===\s*\d+\.\s*(.+?)\s*===\s*$")
METRIC_RE = re.compile(r"^(\S+)\s+ms/iter=\s*([^\s]+)")
CHECKSUM_RE = re.compile(r"^CHECKSUM\s+Sum=\s*(-?\d+)\s+LenA=\s*(\d+)")


def clamp_round(val: float) -> int:
    return max(1, min(100, int(round(val))))


def parse_results(text: str) -> List[Dict[str, object]]:
    entries: List[Dict[str, object]] = []
    current: Optional[Dict[str, object]] = None

    for raw in text.splitlines():
        line = raw.strip()
        hm = HEADER_RE.match(line)
        if hm:
            current = {
                "name": hm.group(1),
                "metrics": {},
                "sum": None,
                "len_a": None,
            }
            entries.append(current)
            continue

        if current is None:
            continue

        cm = CHECKSUM_RE.match(line)
        if cm:
            current["sum"] = int(cm.group(1))
            current["len_a"] = int(cm.group(2))
            continue

        mm = METRIC_RE.match(line)
        if mm:
            label, val_str = mm.group(1), mm.group(2)
            if label in ALL_METRICS and val_str != "n/a":
                metrics = current["metrics"]
                assert isinstance(metrics, dict)
                metrics[label] = float(val_str)

    return entries


def score_metric(val: float, t_min: float, t_max: float) -> float:
    if t_max <= t_min or val <= 0.0:
        return 100.0
    log_min = math.log(t_min)
    log_max = math.log(t_max)
    log_val = math.log(val)
    return 1.0 + 99.0 * (log_max - log_val) / (log_max - log_min)


def main() -> int:
    if len(sys.argv) > 1:
        with open(sys.argv[1], "r", encoding="utf-8") as f:
            text = f.read()
    else:
        text = sys.stdin.read()

    entries = parse_results(text)
    if not entries:
        print("ERROR: No benchmark sections found in input.", file=sys.stderr)
        return 1

    # Verify checksums
    for e in entries:
        name = e["name"]
        s = e["sum"]
        la = e["len_a"]
        if la != EXPECTED_LEN_A or s not in EXPECTED_SUMS:
            print(
                f"ERROR: Checksum mismatch for {name}: Sum={s}, LenA={la}",
                file=sys.stderr,
            )
            return 1

    # Compute min/max per metric
    metric_scores: Dict[str, Dict[str, float]] = {}
    for m in ALL_METRICS:
        vals = [
            float(e["metrics"][m])  # type: ignore[index]
            for e in entries
            if m in e["metrics"]  # type: ignore[operator]
        ]
        if not vals:
            continue
        t_min, t_max = min(vals), max(vals)
        for e in entries:
            name = str(e["name"])
            metrics = e["metrics"]
            assert isinstance(metrics, dict)
            if m in metrics:
                metric_scores.setdefault(name, {})[m] = score_metric(
                    metrics[m], t_min, t_max
                )

    # Compute category and overall scores
    rows = []
    for e in entries:
        name = str(e["name"])
        ms = metric_scores.get(name, {})
        parse_vals = [ms[m] for m in PARSE_METRICS if m in ms]
        lookup_vals = [ms[m] for m in LOOKUP_METRICS if m in ms]
        write_vals = [ms[m] for m in WRITE_METRICS if m in ms]

        p_avg = sum(parse_vals) / len(parse_vals) if parse_vals else None
        l_avg = sum(lookup_vals) / len(lookup_vals) if lookup_vals else None
        w_avg = sum(write_vals) / len(write_vals) if write_vals else None

        cats = [x for x in (p_avg, l_avg, w_avg) if x is not None]
        overall = sum(cats) / len(cats) if cats else 1.0
        note = "read-only (ohne Write)" if w_avg is None else ""

        rows.append(
            {
                "name": name,
                "overall": clamp_round(overall),
                "overall_f": overall,
                "parse": clamp_round(p_avg) if p_avg is not None else None,
                "lookup": clamp_round(l_avg) if l_avg is not None else None,
                "write": clamp_round(w_avg) if w_avg is not None else None,
                "note": note,
                "ms": ms,
            }
        )

    rows.sort(key=lambda r: (-float(r["overall_f"]), str(r["name"])))

    print("")
    print("=== Checksums OK (alle Bibliotheken identisch) ===")
    print("")
    print("=== Rangliste (1..100 Punkte, log-skaliert) ===")
    print(
        f"{'Rang':>4}  {'Bibliothek':<36} {'Gesamt':>6} {'Parse':>6} "
        f"{'Lookup':>6} {'Write':>6}  Hinweis"
    )
    print("-" * 92)
    for rank, r in enumerate(rows, start=1):
        w_str = f"{r['write']:>6}" if r["write"] is not None else f"{'n/a':>6}"
        p_str = f"{r['parse']:>6}" if r["parse"] is not None else f"{'n/a':>6}"
        l_str = f"{r['lookup']:>6}" if r["lookup"] is not None else f"{'n/a':>6}"
        print(
            f"{rank:>4}  {r['name']:<36} {r['overall']:>6} {p_str} "
            f"{l_str} {w_str}  {r['note']}"
        )

    print("")
    print("=== Einzelscores je Benchmark (1..100 Punkte) ===")
    hdr = f"{'Bibliothek':<36} " + " ".join(f"{m:>11}" for m in ALL_METRICS)
    print(hdr)
    print("-" * len(hdr))
    for r in rows:
        ms = r["ms"]
        assert isinstance(ms, dict)
        cols = [
            f"{clamp_round(ms[m]):>11}" if m in ms else f"{'n/a':>11}"
            for m in ALL_METRICS
        ]
        print(f"{r['name']:<36} " + " ".join(cols))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
