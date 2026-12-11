#!/usr/bin/env python3
"""Compare rendered hair materials on identical geometry (requires Pillow).

The green diagnostic mask selects visible fiber-dominant image pixels. Luma
is a display-space proxy, not linear radiance, BRDF energy or artistic quality.
"""
import argparse
import json
from pathlib import Path
from statistics import mean

from PIL import Image


def rgb(path):
    with Image.open(path) as image:
        converted = image.convert("RGB")
        return converted.size, list(converted.getdata())


def luma(pixel):
    return sum(c * w for c, w in zip(pixel, (0.2126, 0.7152, 0.0722)))


def analyze(folder):
    manifest = json.loads((folder / "hair-light-review.json").read_text())
    reference = {
        (item["scenario"], item["view"]): item
        for item in manifest["captures"] if item["model"] == 0
    }
    masks = {}
    rows = []
    for item in manifest["captures"]:
        if item["model"] != 1:
            continue
        view = item["view"]
        ref = reference[(item["scenario"], view)]
        if ref["camera"] != item["camera"] or ref["dimensions"] != item["dimensions"]:
            raise ValueError("Inconsistent camera or dimensions")
        if view not in masks:
            size, pixels = rgb(folder / f"coverage-{view.lower()}.png")
            masks[view] = (size, [
                i for i, (r, g, b) in enumerate(pixels)
                if g > 140 and g > r + 35 and g > b + 35
            ])
        mask_size, indices = masks[view]
        a_size, a = rgb(folder / ref["file"])
        b_size, b = rgb(folder / item["file"])
        if not indices or a_size != b_size or a_size != mask_size:
            raise ValueError("Empty or incompatible mask")
        av = [luma(a[i]) for i in indices]
        bv = [luma(b[i]) for i in indices]
        rows.append({
            "scenario": item["scenario"], "view": view,
            "pixels": len(indices), "reference_mean_luma": mean(av),
            "advanced_mean_luma": mean(bv),
            "mean_absolute_luma_difference": mean(abs(x-y) for x,y in zip(av,bv)),
        })
    return rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    folder = parser.parse_args().folder
    rows = analyze(folder)
    (folder / "hair-light-metrics.json").write_text(json.dumps(rows, indent=2)+"\n")
    for row in rows:
        print(json.dumps(row))
