"""Display-space hair ROI comparison; no physical reflectance inference."""
import argparse
import json
import math
from pathlib import Path
from PIL import Image, ImageChops, ImageStat

THRESHOLD = 100
MARGIN = 30


def dominant(image, channel):
    rgb = image.convert("RGB").split()
    other = ImageChops.lighter(rgb[(channel + 1) % 3], rgb[(channel + 2) % 3])
    return ImageChops.multiply(
        rgb[channel].point(lambda x: 255 if x > THRESHOLD else 0),
        ImageChops.subtract(rgb[channel], other).point(lambda x: 255 if x > MARGIN else 0),
    )


def intersection(*masks):
    result = masks[0]
    for mask in masks[1:]:
        result = ImageChops.multiply(result, mask)
    return result


def luma(image):
    # Pillow RGB->L uses Rec.601 weights on display-encoded RGB.
    return image.convert("L")


def count(mask):
    return mask.histogram()[255]


def quantile(hist, q):
    target = math.ceil(sum(hist) * q)
    cumulative = 0
    for i, n in enumerate(hist):
        cumulative += n
        if cumulative >= target:
            return i
    raise ValueError("Empty histogram")


def measure(image, mask):
    n = count(mask)
    if n == 0:
        return {"pixels": 0}
    hist = luma(image).histogram(mask)
    return {
        "pixels": n,
        "mean_rgb": ImageStat.Stat(image.convert("RGB"), mask).mean,
        "mean_luma": ImageStat.Stat(luma(image), mask).mean[0],
        "p50_luma": quantile(hist, 0.5),
        "p95_luma": quantile(hist, 0.95),
        "p99_luma": quantile(hist, 0.99),
        "near_white_fraction": sum(hist[250:]) / n,
        "near_black_fraction": sum(hist[:6]) / n,
    }


def compare(actual, reference, mask):
    if not count(mask):
        return {"pixels": 0}
    diff = ImageChops.difference(actual.convert("RGB"), reference.convert("RGB"))
    return {"pixels": count(mask), "rgb_mae": sum(ImageStat.Stat(diff, mask).mean) / 3,
            "luma_delta": measure(actual, mask)["mean_luma"] - measure(reference, mask)["mean_luma"]}


def analyze(directory):
    directory = Path(directory)
    m = json.loads((directory / "optics-review.json").read_text())
    if m["failures"] or m["taa"] or m["scale"] != 2.0:
        raise ValueError("Unqualified capture")
    size = tuple(m["output"])
    reps = m["representations"]
    if set(reps) != {"coherent", "legacy", "reference"}:
        raise ValueError("Unexpected representations")

    def load(filename):
        with Image.open(directory / filename) as im:
            if im.size != size:
                raise ValueError(f"Incorrect image size: {filename}")
            return im.convert("RGB")

    masks = {}
    diagnostics = {}
    for view in ("Front", "Left"):
        labels = {rep: load(row["labels"][view]) for rep, row in reps.items()}
        # Restrict all comparisons to pixels dominated by the same label
        # under both layered shaders and hair under the tube-only reference.
        # This excludes mixed/uncertain pixels; not a segmentation ground truth.
        ref = dominant(labels["reference"], 1)
        core = intersection(dominant(labels["coherent"], 1), dominant(labels["legacy"], 1), ref)
        tube = intersection(dominant(labels["coherent"], 0), dominant(labels["legacy"], 0), ref)
        # Exclude facial red elements by requiring reference green hair.
        masks[view] = {"core": core, "tube": tube}
        if min(count(core), count(tube)) < 100:
            raise ValueError(f"Insufficient common ROI: {view}")
        diagnostics[view] = {key: count(mask) for key, mask in masks[view].items()}
        diagnostics[view]["label_identity"] = ImageChops.difference(labels["coherent"], labels["legacy"]).getbbox() is None

    images = {}
    for row in m["rows"]:
        key = (row["rep"], row["pigment"], row["light"], row["view"], row.get("control", "baseline"))
        if key in images:
            raise ValueError("Duplicate capture")
        images[key] = row["file"]
    results = []
    for pigment in m["pigments"]:
        for light in m["lights"]:
            for view in masks:
                key = (pigment["id"], light, view, "baseline")
                ims = {rep: load(images[(rep, *key)]) for rep in reps}
                row = {"pigment":key[0],"light":light,"view":view,"regions":{}}
                for region, mask in masks[view].items():
                    row["regions"][region] = {
                        "measurements": {rep: measure(im, mask) for rep, im in ims.items()},
                        "coherent_vs_reference": compare(ims["coherent"], ims["reference"], mask),
                        "legacy_vs_reference": compare(ims["legacy"], ims["reference"], mask),
                        "coherent_vs_legacy": compare(ims["coherent"], ims["legacy"], mask),
                    }
                results.append(row)
    controls = []
    for rep in reps:
        for pigment in ("blond", "brown"):
            for name, light in (("transmission0", "backlight"), ("transmission50", "backlight"),
                                ("occlusion0", "side"), ("occlusion1", "side")):
                base = load(images[(rep, pigment, light, "Front", "baseline")])
                actual = load(images[(rep, pigment, light, "Front", name)])
                controls.append({"rep":rep,"pigment":pigment,"control":name,
                                 "regions":{k:compare(actual,base,v) for k,v in masks["Front"].items()}})
    repeats = {}
    for rep, row in reps.items():
        a = load(images[(rep,"brown","soft","Front","baseline")])
        b = load(row["repeat"])
        repeats[rep] = ImageChops.difference(a,b).getbbox() is None
    if not all(repeats.values()):
        raise ValueError(f"Nonreproducible baseline: {repeats}")
    return {"diagnostics":diagnostics,"repeats_exact":repeats,"matrix":results,"controls":controls}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory")
    args = parser.parse_args()
    print(json.dumps(analyze(args.directory), indent=2, allow_nan=False))
