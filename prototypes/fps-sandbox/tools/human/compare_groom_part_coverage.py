"""Measure rendered scalp visibility around the sagittal part, at fixed cameras.

Inputs are the probe's blue bare scalp and green geometry-only masks. Pixel
majority classification is intentionally independent of pigment and lighting.
The central corridor is a projected ROI, not a physical part width in mm.
"""
import argparse
import hashlib
import statistics
import json
from pathlib import Path
from PIL import Image


def measure(folder, angle):
    stem = f"part-{angle}"
    with Image.open(folder / f"{stem}-mask.png") as im:
        size = im.size
        mask = im.convert("RGB").tobytes()
    with Image.open(folder / f"{stem}-geometry.png") as im:
        if im.size != size:
            raise ValueError("Mask/capture size mismatch")
        geometry = im.convert("RGB").tobytes()
    w, h = size
    scalp = []
    for i in range(0, len(mask), 3):
        r, g, b = mask[i:i+3]
        if b > 140 and b-r > 60 and b-g > 60:
            idx = i//3
            scalp.append((idx % w, idx//w, i))
    if not scalp:
        raise ValueError("No scalp mask")
    x0 = min(v[0] for v in scalp)
    x1 = max(v[0] for v in scalp)
    y0 = min(v[1] for v in scalp)
    y1 = max(v[1] for v in scalp)
    cx = (x0+x1)/2
    width = x1-x0+1
    counts = {name:[0,0,0,0] for name in ("scalp","center","flanks")}
    rows = {}
    skin_rows = {}
    open_rows = {}
    for x,y,i in scalp:
        r,g,b = geometry[i:i+3]
        covered = g>100 and g-r>30 and g-b>30
        skin = b>100 and b-r>30 and b-g>30
        regions = ["scalp"]
        if y0+0.18*(y1-y0) <= y <= y0+0.82*(y1-y0):
            if abs(x-cx) <= width*0.045:
                regions.append("center")
                row = rows.setdefault(y,[0,0])
                row[0] += 1
                row[1] += int(skin)
                if skin:
                    skin_rows.setdefault(y, []).append(x)
                if not covered:
                    open_rows.setdefault(y, []).append(x)
            elif width*0.08 <= abs(x-cx) <= width*0.30:
                regions.append("flanks")
        for name in regions:
            c=counts[name]
            c[0]+=1
            c[1]+=int(covered)
            c[2]+=int(skin)
            c[3]+=int(not (covered or skin))
    def region(name):
        n,f,s,m=counts[name]
        return {"pixels":n,"fiber_fraction":f/n,"skin_fraction":s/n,"mixed_fraction":m/n} if n else {"pixels":0}
    samples=[s/n for n,s in rows.values() if n>=5]
    # Longest connected run in the same central corridor. Report strict
    # skin separately from all non-majority-fibre pixels (including mixed).
    # These are projected pixel spans, not anatomical part widths.
    def longest_run(xs):
        best = run = 0
        prev = None
        for x in sorted(xs):
            run = run + 1 if prev is not None and x == prev + 1 else 1
            best = max(best, run)
            prev = x
        return best
    def spans(by_row):
        values = sorted(longest_run(by_row.get(y, [])) for y,(n,_) in rows.items() if n>=5)
        if not values:
            return {}
        return {"median_px":statistics.median(values),
                "p95_px":values[round(0.95*(len(values)-1))],
                "max_px":values[-1],
                "mean_fraction_of_scalp_width":statistics.mean(values)/width}
    return {"angle_deg":angle,"mask_sha256":hashlib.sha256(mask).hexdigest(),"mask_bounds":[x0,y0,x1,y1],
            "scalp":region("scalp"),"center":region("center"),"flanks":region("flanks"),
            "central_rows":len(samples),
            "strict_skin_run":spans(skin_rows),"nonfiber_run":spans(open_rows),
            "rows_with_visible_skin_fraction_ge_0_1":sum(v>=0.1 for v in samples)/len(samples) if samples else None}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", type=Path, required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    base = [measure(args.baseline, a) for a in (55, 89)]
    cand = [measure(args.candidate, a) for a in (55, 89)]
    for a, b in zip(base, cand):
        if a["mask_sha256"] != b["mask_sha256"] or a["mask_bounds"] != b["mask_bounds"] or a["scalp"]["pixels"] != b["scalp"]["pixels"]:
            raise ValueError("Non-identical scalp projections; cannot compare")
    record = {"note": "Projected mask proxy; not anatomical or photograph-calibrated width.",
              "baseline": base, "candidate": cand}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(record, indent=2)+"\n", encoding="utf-8")
    print(json.dumps(record))


if __name__ == "__main__":
    main()
