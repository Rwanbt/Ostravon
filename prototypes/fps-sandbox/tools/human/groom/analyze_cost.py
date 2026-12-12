"""Summarize counterbalanced groom viewport measurements (standard library)."""
import argparse
import json
import math
import statistics
from pathlib import Path

def quantile(values, q):
    return sorted(values)[math.ceil(q * len(values)) - 1]

def analyze(manifest):
    rows = []
    for case in manifest["cases"]:
        pairs = case["pairs"]
        if len(pairs) != manifest["repeats"]:
            raise ValueError("Incomplete repeats")
        deltas = []
        values = {"visible": [], "hidden": []}
        primitives = {"visible": [], "hidden": []}
        for pair in pairs:
            medians = {}
            for state in values:
                samples = pair[state]["gpu_ms"]
                if len(samples) != manifest["samples"] or not all(math.isfinite(x) and x > 0 for x in samples):
                    raise ValueError("Invalid GPU samples")
                medians[state] = quantile(samples, .5)
                values[state].extend(samples)
                primitives[state].extend(pair[state]["primitives"])
            delta = medians["visible"] - medians["hidden"]
            if abs(delta - pair["delta_p50_ms"]) > 1e-6:
                raise ValueError("Recorded paired delta mismatch")
            deltas.append(delta)
        rows.append({"id": case["id"], "pairs": len(pairs),
                     "samples_per_state": len(values["visible"]),
                     "visible_p50_ms": quantile(values["visible"], .5),
                     "hidden_p50_ms": quantile(values["hidden"], .5),
                     "visible_p95_ms": quantile(values["visible"], .95),
                     "hidden_p95_ms": quantile(values["hidden"], .95),
                     "paired_delta_median_ms": statistics.median(deltas),
                     "paired_delta_min_ms": min(deltas),
                     "paired_delta_max_ms": max(deltas),
                     "paired_deltas_ms": deltas,
                     "visible_primitives_median": statistics.median(primitives["visible"]),
                     "hidden_primitives_median": statistics.median(primitives["hidden"])})
    return rows

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path)
    args = parser.parse_args()
    print(json.dumps(analyze(json.loads(args.manifest.read_text())), indent=2))
