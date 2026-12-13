#!/usr/bin/env python3
"""Check the exact A/B render matrix and report differences, not realism scores."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

from audit_original_rgb_sources import EXPECTED

VIEWS = ("near", "grazing", "wide")


def compare(folder, *, allow_fixture=False):
    folder = Path(folder)
    source = folder / "results.json"
    r = json.loads(source.read_text())
    mid = r["material"]
    if not r["complete"] or r["renderer"] != "forward_plus" or mid not in EXPECTED:
        raise ValueError("Incomplete or unexpected render report")
    fixture = r["fixture"]
    if fixture and not allow_fixture:
        raise ValueError("Fixture results are not original-source proof")
    if not fixture and (r["source_sha256"] != EXPECTED[mid] or r["smoke"]):
        raise ValueError("Wrong original source identity")
    if r["resolution"] != ([320, 180] if fixture else [1280, 720]):
        raise ValueError("Unexpected effective capture size")
    kind = r.get("comparison_kind", "rgb")
    if kind not in ("rgb", "micro-normal", "roughness-mips", "appearance-macro", "appearance-wet"):
        raise ValueError("Unexpected comparison kind")
    if kind == "roughness-mips":
        if r.get("same_candidate") is not True or r.get("control_capture") is not True or r["baseline"] != r["candidate"]:
            raise ValueError("Mip filter comparison requires the same candidate")
    elif kind.startswith("appearance-"):
        if mid == "plaster_aged" or r["size"] != 2048 or r.get("same_candidate") is not True or r.get("control_capture") is not True or r["baseline"] != r["candidate"]:
            raise ValueError("Appearance comparison requires the same structured 2K candidate and control")
        wet = kind == "appearance-wet"
        expected_parameters = {"a_wetness": 0.0, "b_wetness": 0.75 if wet else 0.0, "a_macro": 0.14 if wet else 0.0, "b_macro": 0.14, "a_stone": 0.10 if wet else 0.0, "b_stone": 0.10}
        if r.get("appearance_parameters") != expected_parameters:
            raise ValueError("Unexpected appearance parameters")
    elif kind == "micro-normal":
        if mid == "plaster_aged" or r.get("matched_non_normal_maps") is not True or r["matched_data_maps"] is not False:
            raise ValueError("Unexpected micro-normal comparison contract")
    elif r["matched_data_maps"] != (mid != "plaster_aged"):
        raise ValueError("Unexpected comparison contract")
    views = ("near",) if r["smoke"] else VIEWS
    lights = range(1 if r["smoke"] else 6)
    controlled = r.get("control_capture") is True
    sides = ("baseline", "rgb", "control") if controlled else ("baseline", "rgb")
    expected = {(v, light, side) for v in views for light in lights for side in sides}
    cases = {}
    for c in r["cases"]:
        key = (c["view"], c["light"], c["side"])
        name = f"{key[0]}_{key[1]}_{key[2]}.png"
        if key not in expected or key in cases or c["file"] != name:
            raise ValueError("Unexpected, duplicate or unsafe capture path")
        path = folder / name
        if not path.is_file() or path.is_symlink() or hashlib.sha256(path.read_bytes()).hexdigest() != c["sha256"]:
            raise ValueError("Capture integrity failure")
        cases[key] = c
    if set(cases) != expected:
        raise ValueError("Missing A/B captures")
    def load(c):
        with Image.open(folder / c["file"]) as im:
            if list(im.size) != r["resolution"]:
                raise ValueError("Capture dimensions differ")
            return np.asarray(im.convert("RGB"), dtype=np.int16)
    records = []
    for view in views:
        for light in lights:
            a, b = cases[view,light,"baseline"], cases[view,light,"rgb"]
            if a["camera"] != b["camera"] or a["light_name"] != b["light_name"]:
                raise ValueError("Mismatched A/B camera or lighting")
            x, y = load(a), load(b)
            diff = np.abs(x-y)
            h, w = diff.shape[:2]
            crop = diff[h//4:3*h//4,w//4:3*w//4]
            record = {"view":view,"light":light,"light_name":a["light_name"],
                            "mean_abs_rgb_8bit":float(diff.mean()),
                            "central_mean_abs_rgb_8bit":float(crop.mean()),
                            "fraction_pixels_any_channel_gt8":float((diff.max(axis=2)>8).mean())}
            if controlled:
                control = cases[view,light,"control"]
                if control["camera"] != a["camera"] or control["light_name"] != a["light_name"]:
                    raise ValueError("Mismatched A/A camera or light")
                drift = np.abs(load(control)-x)
                record["control_mean_abs_rgb_8bit"] = float(drift.mean())
                record["control_fraction_pixels_any_channel_gt8"] = float((drift.max(axis=2)>8).mean())
                # Report contaminated comparisons rather than interpret them.
                record["control_stable"] = record["control_mean_abs_rgb_8bit"] <= .02 and record["control_fraction_pixels_any_channel_gt8"] <= .0001
            records.append(record)
    return {"qualification":"A/B screen difference diagnostic, not realism score",
            "source_report_sha256":hashlib.sha256(source.read_bytes()).hexdigest(),
            "material":mid,"size":r["size"],"fixture":fixture,"smoke":r["smoke"],
            "adapter":r["adapter"],"resolution":r["resolution"],"source_sha256":r["source_sha256"],
            "matched_data_maps":r["matched_data_maps"],"comparison_kind":kind,"pairs":records}


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("folder", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("--allow-fixture", action="store_true")
    a = p.parse_args()
    result = compare(a.folder, allow_fixture=a.allow_fixture)
    with a.output.open("x") as f:
        json.dump(result, f, indent=2, sort_keys=True)
        f.write("\n")
