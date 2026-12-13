#!/usr/bin/env python3
"""Original organic RGB to immutable review-only 1K PBR, no measured height claim."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import numpy as np
from PIL import Image, __version__ as PIL_VERSION
from prepare_generated_plaster import build_maps, quantize, normal_from_height
from prepare_native_4k import seam_metrics_bounded

ROOT = Path(__file__).resolve().parents[2] / "assets/materials/source/candidates"
# tile m, maximum geometric range m, roughness bounds, height contrast
PROFILES = {
    "concrete_smooth": (2.08, .002, .58, .80, .65),
    "concrete_rough": (1.23, .007, .76, .94, 1.15),
    "asphalt_road": (3.0, .008, .79, .96, 1.2),
}
MAPS = {"albedo.png", "normal.png", "orm.png", "height16.png", "depth.png"}
SIZE = 1024
CONTRACT = "organic-original-rgb-v1"
DEPS = ("prepare_organic_rgb.py", "prepare_generated_plaster.py", "prepare_native_4k.py")

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def compute(mid, rgb, size=SIZE):
    tile, relief, lo, hi, contrast = PROFILES[mid]
    maps = build_maps(rgb, size, tile, relief)
    h = quantize(.5 + contrast * (maps["height16.png"].astype(np.float32)/65535-.5), 16)
    maps["height16.png"] = h
    h = h.astype(np.float32)/65535
    maps["normal.png"] = quantize(normal_from_height(h, tile, relief)*.5+.5)
    maps["depth.png"] = quantize(1-h)
    orm = maps["orm.png"]
    g = np.clip((orm[:,:,1].astype(np.float32)/255-.78)/.14, 0, 1)
    orm[:,:,1] = quantize(lo+(hi-lo)*g)
    return maps

def source_pixels(source):
    if source.is_symlink() or not source.is_file() or source.stat().st_size > 32*1024*1024:
        raise ValueError("Invalid source")
    with Image.open(source) as im:
        if im.format != "PNG" or im.mode != "RGB" or im.width != im.height or not 1040 <= im.width <= 1365 or im.info.get("icc_profile"):
            raise ValueError("Expected untagged square RGB PNG with 1K overscan")
        return np.asarray(im, dtype=np.float32)/255

def calculate(mid, source, origin, rights):
    if mid not in PROFILES or any(not isinstance(x,str) or not 0<len(x.strip())<=1024 for x in (origin,rights)):
        raise ValueError("Invalid material or provenance")
    digest = sha(source)
    rgb = source_pixels(source)
    maps = compute(mid,rgb)
    metrics = {k:seam_metrics_bounded(v) for k,v in maps.items() if k != "height16.png"}
    for axes in metrics.values():
        for m in axes.values():
            for ratio,edge in (("ratio","edge_p95"),("gradient_ratio","gradient_edge_p95")):
                if (m[ratio] is None and m[edge]!=0) or (m[ratio] is not None and m[ratio]>1.5):
                    raise ValueError("Provisional seam gate failed")
    tile,relief,*_ = PROFILES[mid]
    if sha(source)!=digest: raise ValueError("Source changed")
    return maps,{"schema_version":1,"contract":CONTRACT,"id":mid,"status":"candidate",
        "pattern":"organic","source_sha256":digest,"source_size":list(rgb.shape[:2]),
        "origin_declared":origin,"rights_declared":rights,"runtime_size":[SIZE,SIZE],
        "tile_meters":[tile,tile],"relief_m":relief,"provisional_seam_gate":True,
        "recipe_sha256":sha(Path(__file__)),
        "dependency_hashes":{n:sha(Path(__file__).with_name(n)) for n in DEPS},
        "tool_versions":{"numpy":np.__version__,"pillow":PIL_VERSION},"metrics":metrics,
        "qualification":"RGB-derived bounded artistic PBR estimates; review only, not measured PBR"}

def prepare(mid,source,dest,origin,rights):
    source,dest = Path(source),Path(dest)
    if dest.exists() or dest.is_symlink(): raise ValueError("Destination must be new")
    maps,m=calculate(mid,source,origin,rights)
    dest.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        target=Path(tmp)/"candidate"; target.mkdir()
        shutil.copyfile(source,target/"original.png")
        if sha(target/"original.png")!=m["source_sha256"]: raise ValueError("Source copy mismatch")
        for k,v in maps.items(): Image.fromarray(v).save(target/k)
        m["files"]={k:sha(target/k) for k in sorted(MAPS|{"original.png"})}
        (target/"manifest.json").write_text(json.dumps(m,indent=2,sort_keys=True)+"\n")
        if dest.exists(): raise ValueError("Destination appeared")
        target.rename(dest)
    return m

def validate(folder):
    folder=Path(folder); p=folder/"manifest.json"
    if folder.is_symlink() or p.is_symlink() or not p.is_file() or p.stat().st_size>65536: raise ValueError("Invalid manifest")
    m=json.loads(p.read_text()); names=MAPS|{"original.png"}
    if not isinstance(m,dict) or set(m.get("files",{}))!=names or {p.name for p in folder.iterdir()}!=names|{"manifest.json"}:
        raise ValueError("Unexpected files")
    for k in names:
        p=folder/k
        if p.is_symlink() or not p.is_file() or p.stat().st_size>64*1024*1024 or sha(p)!=m["files"][k]: raise ValueError("Map hash mismatch: "+k)
    maps,actual=calculate(m.get("id"),folder/"original.png",m.get("origin_declared"),m.get("rights_declared"))
    if any(m.get(k)!=v for k,v in actual.items()): raise ValueError("Recipe/provenance mismatch")
    for k,v in maps.items():
        with Image.open(folder/k) as im:
            if not np.array_equal(np.asarray(im),v): raise ValueError("Map reproduction mismatch: "+k)
    return m

def stage(folder,root=ROOT):
    folder,root=Path(folder),Path(root)
    m=validate(folder); dest=root/m["id"]/("organicrgb_"+sha(folder/"manifest.json")[:12])
    if root.is_symlink() or dest.parent.is_symlink() or dest.exists() or dest.is_symlink(): raise ValueError("Unsafe or existing revision")
    dest.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        target=Path(tmp)/"candidate"; shutil.copytree(folder,target); validate(target)
        if dest.exists(): raise ValueError("Destination appeared")
        target.rename(dest)
    return dest

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__); sub=p.add_subparsers(dest="action",required=True)
    b=sub.add_parser("prepare"); b.add_argument("id",choices=PROFILES); b.add_argument("source",type=Path); b.add_argument("destination",type=Path)
    b.add_argument("--origin",required=True); b.add_argument("--rights",required=True)
    for action in ("validate","stage"): sub.add_parser(action).add_argument("candidate",type=Path)
    a=p.parse_args()
    if a.action=="prepare": print(prepare(a.id,a.source,a.destination,a.origin,a.rights)["source_sha256"])
    elif a.action=="validate": print(validate(a.candidate)["contract"])
    else: print(stage(a.candidate))
