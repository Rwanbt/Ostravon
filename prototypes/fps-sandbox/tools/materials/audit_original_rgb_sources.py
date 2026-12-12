#!/usr/bin/env python3
"""CPU audit of the actual original RGB bundle; no staging or production writes."""
import argparse
import hashlib
import json
from pathlib import Path
import tempfile

import numpy as np
from PIL import Image, __version__ as PIL_VERSION

from import_original_sources import read_bundle, digest
from build_structured_relief import compute, SPECS
from prepare_relief_source import compose
from prepare_generated_plaster import build_maps
from prepare_native_4k import seam_metrics_bounded
from prepare_generated_pavers import passes

EXPECTED = {
    "brick_red": "fca9b733a7c18de20187e753cd9c494b5e5a5e85efcfb2e30214c263066bee1b",
    "cobble_stone": "231d7017a72aec32e6f9c9c6d41ca7a93b311243faf4136c58001c83dfac3446",
    "plaster_aged": "539e0518ac8dc3a98b704adb8a27cbda25c1a326ed396a3f068eb08ef4d83c61",
}
BUNDLE_SHA = "17096e6ffd2cf1eee45b532ab1d0f6690ddccd2b48714b9cabfcc19d8a68d46f"
RUNTIME = ("albedo.png", "normal.png", "orm.png", "depth.png")


def pixel_digest(a):
    return hashlib.sha256(a.tobytes()).hexdigest()


def audit(archive, *, fixture=False, native_2k=True):
    archive = Path(archive)
    if not fixture and digest(archive) != BUNDLE_SHA:
        raise ValueError("Unexpected original source bundle")
    result = {"qualification": "CPU raster audit; not Godot or realism qualification",
              "fixture": fixture, "bundle_sha256": digest(archive),
              "versions": {"numpy": np.__version__, "pillow": PIL_VERSION}, "cases": []}
    with tempfile.TemporaryDirectory() as work:
        sources = read_bundle(archive, Path(work))
        if not fixture and {e["id"]: e["sha256"] for e, _ in sources} != EXPECTED:
            raise ValueError("Unexpected source identities")
        for entry, path in sources:
            mid = entry["id"]
            with Image.open(path) as im:
                rgb = np.asarray(im, dtype=np.float32) / 255
            for size in ([1024, 2048] if native_2k and mid in SPECS else [1024]):
                unchanged = None
                if mid in SPECS:
                    maps = compute(mid, size)
                    base = maps["albedo.png"].copy()
                    previous = {k: pixel_digest(v) for k, v in maps.items() if k != "albedo.png"}
                    maps["albedo.png"] = compose(mid, rgb, maps, entry["swatch_m"])
                    unchanged = all(pixel_digest(maps[k]) == v for k, v in previous.items())
                    mortar = maps["mask.png"] <= 127
                    if not unchanged or not np.array_equal(base[mortar], maps["albedo.png"][mortar]):
                        raise ValueError("Data map or mortar mutation")
                else:
                    maps = build_maps(rgb, size)
                metrics = {k: seam_metrics_bounded(maps[k]) for k in RUNTIME}
                result["cases"].append({"id": mid, "size": size,
                    "source_sha256": entry["sha256"], "data_maps_unchanged": unchanged,
                    "seam_gate": passes(metrics), "metrics": metrics,
                    "pixel_sha256": {k: pixel_digest(v) for k, v in maps.items()}})
    return result


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("--fixture", action="store_true")
    p.add_argument("--1k-only", action="store_true", dest="one_k")
    a = p.parse_args()
    result = audit(a.archive, fixture=a.fixture, native_2k=not a.one_k)
    with a.output.open("x") as f:
        json.dump(result, f, indent=2, sort_keys=True)
        f.write("\n")
    raise SystemExit(int(not all(c["seam_gate"] for c in result["cases"])))
