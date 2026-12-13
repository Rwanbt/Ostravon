#!/usr/bin/env python3
"""Offline original geometry study, separate from the canonical library."""
import argparse
import hashlib
import json
from pathlib import Path
import tempfile
import shutil
import numpy as np
from PIL import Image, __version__ as PIL_VERSION
from structured_relief import compute, SPECS, TILE_M
from prepare_native_4k import seam_metrics_bounded
from prepare_generated_pavers import ROOT, passes

CONTRACT="structured-relief-study-v1"
TOOLS=("build_structured_relief.py","structured_relief.py","original_recipes.py","structured_pavers.py","original_pbr.py","prepare_native_4k.py")


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def manifest(mid,size,maps):
    metrics={k:seam_metrics_bounded(maps[k]) for k in ("albedo.png","normal.png","orm.png","depth.png")}
    return {"schema_version":1,"contract":CONTRACT,"id":mid,"status":"offline_candidate",
            "qualification":"procedural relief study, not measured or qualified realism",
            "size":[size,size],"tile_meters":[TILE_M,TILE_M],"relief_m":SPECS[mid][4],
            "seed":SPECS[mid][5],"strength":1.0,
            "base_manifest_sha256":sha(ROOT/"source"/mid/"manifest.json"),
            "tool_hashes":{name:sha(Path(__file__).with_name(name)) for name in TOOLS},
            "tool_versions":{"numpy":np.__version__,"pillow":PIL_VERSION},
            "metrics":metrics,"provisional_seam_gate":passes(metrics)}


def build(mid,destination,size=1024):
    destination=Path(destination)
    if mid not in SPECS or destination.exists() or destination.is_symlink() or size not in (1024,2048):
        raise ValueError("Unsupported material, resolution or destination")
    maps=compute(mid,size)
    m=manifest(mid,size,maps)
    destination.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        target=Path(tmp)/"candidate";target.mkdir()
        for k,a in maps.items():Image.fromarray(a).save(target/k)
        m["files"]={k:sha(target/k) for k in maps}
        (target/"manifest.json").write_text(json.dumps(m,indent=2,sort_keys=True)+"\n")
        if destination.exists():raise ValueError("Destination appeared during generation")
        target.rename(destination)
    return m


def validate(folder):
    folder=Path(folder)
    path=folder/"manifest.json"
    if folder.is_symlink() or path.is_symlink() or path.stat().st_size>65536:raise ValueError("Invalid manifest")
    m=json.loads(path.read_text())
    mid=m.get("id"); size=m.get("size")
    if not isinstance(mid,str) or mid not in SPECS or size not in ([1024,1024],[2048,2048]):raise ValueError("Invalid identity")
    maps=compute(mid,size[0])
    actual=manifest(mid,size[0],maps)
    if any(m.get(k)!=v for k,v in actual.items()) or not actual["provisional_seam_gate"]:
        raise ValueError("Recipe or seam gate mismatch")
    if not isinstance(m.get("files"),dict) or set(m["files"])!=set(maps) or {p.name for p in folder.iterdir()}!=set(maps)|{"manifest.json"}:
        raise ValueError("Unexpected files")
    for k,a in maps.items():
        p=folder/k
        if p.is_symlink() or p.stat().st_size>64*1024*1024 or sha(p)!=m["files"][k]:raise ValueError("Hash mismatch")
        with Image.open(p) as im:
            if im.size!=tuple(size) or not np.array_equal(np.asarray(im),a):raise ValueError("Map reproduction mismatch")
    return m


def stage(folder,review_root=None):
    folder=Path(folder)
    m=validate(folder)
    root=Path(review_root) if review_root is not None else ROOT/"source/candidates"
    dest=root/m["id"]/("relief_"+sha(folder/"manifest.json")[:12])
    if root.is_symlink() or dest.parent.is_symlink() or dest.is_symlink() or dest.exists():
        raise ValueError("Unsafe or existing revision")
    dest.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        target=Path(tmp)/"candidate"
        shutil.copytree(folder,target)
        validate(target)
        if dest.exists():raise ValueError("Destination appeared during staging")
        target.rename(dest)
    return dest


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);sub=p.add_subparsers(dest="action",required=True)
    b=sub.add_parser("build");b.add_argument("id",choices=sorted(SPECS));b.add_argument("destination",type=Path);b.add_argument("--size",type=int,choices=(1024,2048),default=1024)
    for action in ("validate","stage"):
        v=sub.add_parser(action);v.add_argument("candidate",type=Path)
    a=p.parse_args()
    if a.action=="stage":
        print(stage(a.candidate));raise SystemExit(0)
    m=build(a.id,a.destination,a.size) if a.action=="build" else validate(a.candidate)
    print(m["id"],m["size"],"seam gate",m["provisional_seam_gate"],flush=True)
    raise SystemExit(int(not m["provisional_seam_gate"]))
