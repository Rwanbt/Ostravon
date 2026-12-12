"""Analyze the temporal probe's saved images; requires Pillow, no GPU."""
import argparse
import json
import statistics
from pathlib import Path
from PIL import Image

def analyze(directory):
    manifest = json.loads((directory / "temporal-review.json").read_text())
    rows = []
    for case in manifest["cases"]:
        x, y, w, h = case["roi"]
        shift = case["shift_px"]
        if abs(abs(shift) * 4 - 1) > 0.008:
            raise ValueError("Expected calibrated quarter-pixel step")
        dx = round(shift * 4)
        def load(filename, offset=0):
            with Image.open(directory / filename) as image:
                if list(image.size) != manifest["output"]:
                    raise ValueError("Unexpected image size")
                crop = image.convert("RGB").crop((x+offset,y,x+w+offset,y+h))
                return [.2126*r+.7152*g+.0722*b for r,g,b in crop.getdata()]
        def mae(a,b):
            return statistics.mean(abs(u-v) for u,v in zip(a,b))
        files = case["pan_files"]
        errors = [mae(load(files[i]),load(files[i+4],dx)) for i in range(len(files)-4)]
        last = load(case["holds"][-1]["file"])
        rows.append({"id":case["id"],"aligned_mae":statistics.mean(errors),
                     "aligned_pairs":errors,
                     "hold_mae":[{"frames":h["frames"],"mae":mae(load(h["file"]),last)} for h in case["holds"]]})
    return rows

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory",type=Path)
    args = parser.parse_args()
    print(json.dumps(analyze(args.directory),indent=2))
