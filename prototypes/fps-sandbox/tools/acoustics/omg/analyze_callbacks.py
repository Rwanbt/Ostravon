#!/usr/bin/env python3
"""Offline analysis of native recorder callbacks from the eight-source screening."""
import argparse
from collections import Counter
import csv
import json
import math
from pathlib import Path
import statistics


def timing(values):
    if not values:
        return None
    ordered = sorted(values)
    return {"median": statistics.median(ordered),
            "p95": ordered[math.ceil(0.95 * len(ordered)) - 1], "max": ordered[-1]}


def read_case(folder):
    report = json.loads((folder / "report.json").read_text())
    rate = report["audio"]["rate_hz"]
    with (folder / "native.wav.csv").open(newline="") as stream:
        rows = [(float(row["at_ms"]), int(row["frames"]), int(row["take_us"]), int(row["late"]))
                for row in csv.DictReader(stream)]
    if not rows or not report["native_callback_timing"]["valid"]:
        raise ValueError(f"Invalid native recording: {folder}")
    if any(not math.isfinite(at) or at <= 0 or frames <= 0 or take < 0 or not 0 <= late <= frames
           for at, frames, take, late in rows):
        raise ValueError(f"Invalid callback row: {folder}")
    if any(b[0] < a[0] for a, b in zip(rows, rows[1:])):
        raise ValueError(f"Nonmonotonic callback timestamps: {folder}")
    if sum(row[1] for row in rows) != report["native_callback_timing"]["frames"]:
        raise ValueError(f"Callback frame total mismatch: {folder}")
    return rate, rows, report["counters_after"]["ring"]


def analyze(rate, rows, gap_ms):
    groups = [[]]
    for row in rows:
        if groups[-1] and row[0] - groups[-1][-1][0] > gap_ms:
            groups.append([])
        groups[-1].append(row)
    classes = {"zero_late": [], "partial_late": [], "full_late": []}
    for row in rows:
        classes["zero_late" if row[3] == 0 else "full_late" if row[3] == row[1] else "partial_late"].append(row)
    complete = [group for group in groups if len(group) == 8 and all(row[1] == 512 for row in group)]
    signatures = Counter("".join("R" if r[3] == 0 else "F" if r[3] == r[1] else "P" for r in group)
                         for group in complete)
    return {
        "callbacks": len(rows), "frames": sum(row[1] for row in rows), "late_frames": sum(row[3] for row in rows),
        "classes": {name: {"count": len(values), "take_us": timing([r[2] for r in values]),
                           "takes_over_nominal": sum(r[2] >= r[1] * 1e6 / rate for r in values)}
                    for name, values in classes.items()},
        "callback_end_gap_ms": timing([b[0] - a[0] for a, b in zip(rows, rows[1:])]),
        "group_sizes": dict(Counter(len(group) for group in groups)),
        "intergroup_last_end_to_next_first_end_ms": timing([b[0][0] - a[-1][0] for a, b in zip(groups, groups[1:])]),
        "group_first_to_first_ms": timing([b[0][0] - a[0][0] for a, b in zip(groups, groups[1:])]),
        "complete_group_signatures": dict(signatures),
        "complete_group_positions": [{"position": i + 1, "take_us": timing([g[i][2] for g in complete]),
                                      "fallback_callbacks": sum(g[i][3] > 0 for g in complete),
                                      "takes_over_nominal": sum(g[i][2] >= g[i][1] * 1e6 / rate for g in complete)}
                                     for i in range(8)],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("campaign", type=Path)
    parser.add_argument("--gap-ms", type=float, default=50.0,
                        help="Descriptive grouping threshold, not an audio validity criterion")
    args = parser.parse_args()
    if not math.isfinite(args.gap_ms) or args.gap_ms <= 0:
        parser.error("Gap threshold must be positive and finite")
    cases = {}
    for csv_path in sorted(args.campaign.glob("*/native.wav.csv")):
        rate, rows, target = read_case(csv_path.parent)
        cases[csv_path.parent.name] = {"sample_rate_hz": rate, "ring_target_frames": target,
                                       **analyze(rate, rows, args.gap_ms)}
    if not cases:
        parser.error("No native recordings found")
    print(json.dumps({"gap_ms": args.gap_ms, "cases": cases}, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
