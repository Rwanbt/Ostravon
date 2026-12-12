"""Matched-pose screen-space metrics. Display labels, not physical opacity."""
import argparse
import json
from pathlib import Path
from PIL import Image, ImageChops, ImageStat

THRESHOLD = 32


def band(channel):
    return channel.point(lambda x: 255 if x >= THRESHOLD else 0)


def both(a, b):
    return ImageChops.multiply(a, b)


def either(a, b):
    return ImageChops.lighter(a, b)


def without(a, b):
    return ImageChops.subtract(a, b)


def count(mask):
    return mask.histogram()[255]


def labels(img):
    r, g, b = img.convert("RGB").split()
    # Strict channel dominance, with floor excluding near-black noise.
    hair = both(band(g), ImageChops.subtract(g, ImageChops.lighter(r, b)).point(lambda x: 255 if x else 0))
    body = both(band(b), ImageChops.subtract(b, ImageChops.lighter(r, g)).point(lambda x: 255 if x else 0))
    bg = ImageChops.invert(band(ImageChops.lighter(r, ImageChops.lighter(g, b))))
    return {"hair": hair, "body": body, "background": bg}


def error(actual, reference, mask):
    n = count(mask)
    if not n:
        return {"pixels": 0, "rgb_mae": None}
    diff = ImageChops.difference(actual.convert("RGB"), reference.convert("RGB"))
    return {"pixels": n, "rgb_mae": sum(ImageStat.Stat(diff, mask).mean) / 3}


def transitions(reference, previous):
    r, p = labels(reference), labels(previous)
    return {
        "newly_hair": without(r["hair"], p["hair"]),
        "newly_body": both(p["hair"], r["body"]),
        "newly_background": both(p["hair"], r["background"]),
    }


def identical(a, b):
    return ImageChops.difference(a.convert("RGB"), b.convert("RGB")).getbbox() is None


def require_pose_alignment(taa, actual, reference, actual_color, color, angle, case):
    # Non-temporal controls must reproduce the static pose byte-for-byte.
    # Otherwise this is not a qualified camera/readback protocol.
    if not taa and not (identical(actual, reference) and identical(actual_color, color)):
        raise ValueError(f"Unaligned non-temporal control: {case}, {angle} degrees")


def compare(actual, reference, bare, previous=None, shaded=None):
    a, r, b = labels(actual), labels(reference), labels(bare)
    # Outside the bare-body projected footprint (blue label at same pose).
    outside = b["background"]
    sa, sr = both(a["hair"], outside), both(r["hair"], outside)
    missing, extra = without(sr, sa), without(sa, sr)
    union = either(sa, sr)
    silhouette = {
        "reference_pixels": count(sr), "actual_pixels": count(sa),
        "missing_pixels": count(missing), "extra_pixels": count(extra),
        "iou": count(both(sa, sr)) / count(union) if count(union) else None,
    }
    regions = {"hair_union": either(a["hair"], r["hair"]), "silhouette_union": union}
    if previous is not None:
        regions.update(transitions(reference, previous))
    result = {"silhouette": silhouette, "label_errors": {}}
    for name, mask in regions.items():
        result["label_errors"][name] = error(actual, reference, mask)
    if shaded:
        result["shaded_errors"] = {name: error(*shaded, mask) for name, mask in regions.items()}
    return result


def analyze(directory):
    directory = Path(directory)
    manifest = json.loads((directory / "silhouette-review.json").read_text())
    size = tuple(manifest["output"])
    angles = list(range(0, manifest["end_deg"] + 1, manifest["key_deg"]))
    if (manifest["step_deg"] <= 0 or manifest["key_deg"] % manifest["step_deg"]
            or manifest["end_deg"] % manifest["key_deg"] or manifest.get("pose_frames", 0) < 2
            or not manifest.get("manual_draw", False) or manifest.get("camera_physics_interpolation", True)):
        raise ValueError("Invalid or unqualified pose sampling")
    cases = {c["id"]: c for c in manifest["cases"]}
    if len(cases) != len(manifest["cases"]) or "spatial200" not in cases:
        raise ValueError("Missing or duplicate reference")

    def load(name):
        with Image.open(directory / name) as img:
            if img.size != size:
                raise ValueError(f"Incorrect image size: {name}")
            return img.convert("RGB")

    def pair(case, stage, key):
        return tuple(load(case["passes"][kind][stage][key]) for kind in ("label", "shaded"))

    rows = []
    for case in cases.values():
        motion, spatial = [], []
        previous = None
        spatial_previous = None
        for angle in angles:
            key = str(angle)
            bare = load(manifest["bare"][key])
            ref, color = pair(case, "static", key)
            if not count(labels(ref)["hair"]) or not count(labels(bare)["body"]):
                raise ValueError("Empty labelled hair or bare body")
            actual, actual_color = pair(case, "moving", key)
            require_pose_alignment(case["taa"], actual, ref, actual_color, color, angle, case["id"])
            row = {"angle": angle, **compare(actual, ref, bare, previous, (actual_color, color))}
            spatial_ref, spatial_color = pair(cases["spatial200"], "static", key)
            if spatial_previous is not None:
                common = transitions(spatial_ref, spatial_previous)
                row["common_spatial_label_errors"] = {name: error(actual, ref, mask) for name, mask in common.items()}
                row["common_spatial_shaded_errors"] = {name: error(actual_color, color, mask) for name, mask in common.items()}
            motion.append(row)
            spatial_previous = spatial_ref
            spatial.append({"angle": angle, **compare(ref, spatial_ref, bare, shaded=(color, spatial_color))})
            previous = ref
        final = str(angles[-1])
        bare = load(manifest["bare"][final])
        ref, color = pair(case, "static", final)
        prev, _ = pair(case, "static", str(angles[-2]))
        holds = []
        for n in (1, 4, 12, 32):
            a, ac = pair(case, "holds", str(n))
            holds.append({"frames": n, **compare(a, ref, bare, prev, (ac, color))})
        repeat, repeat_color = (load(case["passes"][kind]["static_repeat_180"]) for kind in ("label", "shaded"))
        rows.append({"id": case["id"], "motion": motion, "static_vs_spatial200": spatial, "holds": holds,
                     "static_repeat": compare(repeat, ref, bare, shaded=(repeat_color, color))})
    return {"threshold_display_8bit": THRESHOLD, "angles": angles, "pose_frames": manifest["pose_frames"],
            "non_temporal_pose_alignment": "exact", "cases": rows}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory")
    args = parser.parse_args()
    print(json.dumps(analyze(args.directory), indent=2, allow_nan=False))
