"""Compare the face crop of the fixed 1280x720 skin lab captures."""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageStat


def compare(directory, a, b):
    box = (704, 135, 1005, 520)
    with Image.open(directory / a) as first, Image.open(directory / b) as second:
        if first.size != (1280, 720) or second.size != first.size:
            raise ValueError("Expected fixed 1280x720 captures")
        diff = ImageChops.difference(first.convert("RGB").crop(box), second.convert("RGB").crop(box))
    return {
        "mean_abs_rgb_8bit": round(sum(ImageStat.Stat(diff).mean) / 3, 4),
        "pixels_delta_gt5": sum(max(rgb) > 5 for rgb in diff.getdata()),
        "pixels": diff.width * diff.height,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    names = ("freckles", "wrinkles", "lip_tint", "mole_strength", "scar_strength", "pores")
    results = {name: compare(args.directory, "skin-neutral.png", f"ab-{name}-1.0.png")
               for name in names}
    results["sss_0_to_1"] = compare(args.directory, "ab-subsurface-0.0.png", "ab-subsurface-1.0.png")
    results["reset"] = compare(args.directory, "skin-neutral.png", "skin-reset.png")
    results["deep"] = compare(args.directory, "skin-custom.png", "skin-deep.png")
    print(json.dumps(results, indent=2))
    # This is a pixel-response smoke test, not a perceptual quality benchmark.
    if any(results[name]["pixels_delta_gt5"] == 0 for name in (*names, "sss_0_to_1", "deep")):
        raise SystemExit("A control produced no detectable change in this reference render")
    if results["reset"]["pixels_delta_gt5"] > 10:
        raise SystemExit("Reset did not reproduce the reference appearance")


if __name__ == "__main__":
    main()
