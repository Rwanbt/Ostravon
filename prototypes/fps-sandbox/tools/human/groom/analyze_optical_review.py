#!/usr/bin/env python3
"""Display-space luma and contrast on a fixed diagnostic fiber mask."""
import argparse
import json
from pathlib import Path
from statistics import mean, pstdev
from PIL import Image


def rgb(path):
    with Image.open(path) as image:
        converted = image.convert("RGB")
        return converted.size, list(converted.getdata())


def analyze(folder):
    records = json.loads((folder / "optical-review.json").read_text())["captures"]
    refs = {(r["scenario"], r["view"]): r for r in records if r["strength"] == 0}
    masks = {}
    rows = []
    for r in records:
        ref = refs[r["scenario"], r["view"]]
        if ref["camera"] != r["camera"] or ref["dimensions"] != r["dimensions"]:
            raise ValueError("Mismatched camera")
        view = r["view"]
        if view not in masks:
            size, pixels = rgb(folder / f"coverage-{view.lower()}.png")
            masks[view] = (size, [i for i, (red, green, blue) in enumerate(pixels)
                                  if green > 140 and green > red + 35 and green > blue + 35])
        size, ids = masks[view]
        actual_size, pixels = rgb(folder / r["file"])
        if actual_size != size or not ids:
            raise ValueError("Invalid mask")
        values = [sum(c*w for c, w in zip(pixels[i], (.2126, .7152, .0722))) for i in ids]
        rows.append(dict(scenario=r["scenario"], view=view, strength=r["strength"],
                         pixels=len(ids), luma=mean(values), contrast=pstdev(values)))
    return rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    folder = parser.parse_args().folder
    rows = analyze(folder)
    (folder / "optical-metrics.json").write_text(json.dumps(rows, indent=2)+"\n")
    for row in rows:
        print(json.dumps(row))
