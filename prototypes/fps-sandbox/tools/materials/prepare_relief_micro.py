#!/usr/bin/env python3
"""Independent review revision of a validated RGB relief, normal-only."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tempfile

import numpy as np
from PIL import Image

import prepare_relief_source as rgb
import build_structured_relief as relief
from relief_rgb_micro import derive, AMPLITUDE
from prepare_native_4k import seam_metrics_bounded

CONTRACT = "structured-relief-rgb-micro-v1"
DETAIL = "micro_delta16.png"
NAMES = {"original.png", "albedo.png", "normal.png", "orm.png", "depth.png", "height16.png", "mask.png", DETAIL}


def _revision(source, m):
    mid, size = m["id"], m["size"][0]
    maps, base = rgb._compute(mid, source, size, m["swatch_extent_m"], m["origin_declared"], m["rights_declared"])
    normal = maps["normal.png"]
    delta, changed = derive(mid, maps["albedo.png"], maps["height16.png"], maps["mask.png"], normal, m["relief_m"])
    maps["normal.png"] = changed
    maps[DETAIL] = np.rint(np.clip(delta/AMPLITUDE[mid], -1, 1)*32767+32768).astype(np.uint16)
    base["contract"] = CONTRACT
    base["qualification"] = "RGB original and estimated micro-normal; not measured PBR or qualified realism"
    base["microdetail"] = {"amplitude_m": AMPLITUDE[mid], "signed_delta_zero":32768, "signed_delta_scale":32767,
                           "base_normal_pixel_sha256":hashlib.sha256(normal.tobytes()).hexdigest(),
                           "method":"metric bandpass, protected face-only incremental normal slope"}
    base["tool_hashes"].update({name:relief.sha(Path(__file__).with_name(name))
                                for name in ("prepare_relief_micro.py","relief_rgb_micro.py")})
    base["metrics"]["normal.png"] = seam_metrics_bounded(changed)
    base["provisional_seam_gate"] = relief.passes(base["metrics"])
    if not base["provisional_seam_gate"]:
        raise ValueError("Micro-normal seam gate failed")
    return maps, base


def prepare(parent, destination):
    parent, destination = Path(parent), Path(destination)
    if destination.exists() or destination.is_symlink():
        raise ValueError("Destination must be new")
    m = rgb.validate(parent)
    maps, actual = _revision(parent/"original.png", m)
    destination.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        target = Path(tmp)/"candidate"
        shutil.copytree(parent,target)
        for key in ("normal.png", DETAIL):
            Image.fromarray(maps[key]).save(target/key)
        for key in NAMES-{"normal.png",DETAIL}:
            if relief.sha(target/key) != m["files"][key]:
                raise ValueError("Parent map changed: "+key)
        actual["files"] = {key:relief.sha(target/key) for key in sorted(NAMES)}
        (target/"manifest.json").write_text(json.dumps(actual,indent=2,sort_keys=True)+"\n")
        if destination.exists():
            raise ValueError("Destination appeared")
        target.rename(destination)
    return actual


def validate(folder):
    folder = Path(folder)
    path = folder/"manifest.json"
    if folder.is_symlink() or path.is_symlink() or path.stat().st_size>65536:
        raise ValueError("Invalid manifest")
    m = json.loads(path.read_text())
    if not isinstance(m,dict) or m.get("contract")!=CONTRACT or m.get("id") not in AMPLITUDE or m.get("size") not in ([1024,1024],[2048,2048]):
        raise ValueError("Unknown micro-normal contract")
    if set(m.get("files",{}))!=NAMES or {p.name for p in folder.iterdir()}!=NAMES|{"manifest.json"}:
        raise ValueError("Unexpected files")
    for key in NAMES:
        p = folder/key
        if p.is_symlink() or not p.is_file() or p.stat().st_size>64*1024*1024 or relief.sha(p)!=m["files"][key]:
            raise ValueError("Map hash mismatch: "+key)
    maps, actual = _revision(folder/"original.png",m)
    if any(m.get(k)!=v for k,v in actual.items()):
        raise ValueError("Recipe or provenance mismatch")
    for key,a in maps.items():
        with Image.open(folder/key) as im:
            if im.size!=tuple(m["size"]) or not np.array_equal(np.asarray(im),a):
                raise ValueError("Map reproduction mismatch: "+key)
    return m


def stage(folder, review_root=None):
    folder=Path(folder)
    m=validate(folder)
    root=Path(review_root) if review_root is not None else relief.ROOT/"source/candidates"
    dest=root/m["id"]/("reliefmicro_"+relief.sha(folder/"manifest.json")[:12])
    if root.is_symlink() or dest.parent.is_symlink() or dest.is_symlink() or dest.exists():
        raise ValueError("Unsafe or existing revision")
    dest.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        target=Path(tmp)/"candidate"
        shutil.copytree(folder,target)
        validate(target)
        if dest.exists():
            raise ValueError("Destination appeared")
        target.rename(dest)
    return dest


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    sub=p.add_subparsers(dest="action",required=True)
    b=sub.add_parser("prepare")
    b.add_argument("parent",type=Path);b.add_argument("destination",type=Path)
    for action in ("validate","stage"):
        sub.add_parser(action).add_argument("candidate",type=Path)
    a=p.parse_args()
    if a.action=="prepare":
        print(prepare(a.parent,a.destination)["contract"])
    elif a.action=="validate":
        print(validate(a.candidate)["contract"])
    else:
        print(stage(a.candidate))
