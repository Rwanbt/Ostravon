#!/usr/bin/env python3
"""Original RGB equipment materials, review-only. Artist-assigned PBR, not scans."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tempfile

import numpy as np
from PIL import Image, __version__ as PIL_VERSION
from prepare_generated_plaster import build_maps, normal_from_height, quantize
from prepare_organic_rgb import source_pixels
from prepare_native_4k import seam_metrics_bounded

ROOT = Path(__file__).resolve().parents[2] / "assets/materials/source/candidates"
# tile m, relief range m, pattern, roughness min/max, metallic policy
PROFILES = {
    "steel_plate": (.5, .0005, "directional", .25, .45, "metal"),
    "steel_corroded": (2., .003, "organic", .28, .94, "oxidation_estimate"),
    "aluminum_painted": (.5, .0005, "organic", .35, .65, "dielectric"),
    "carbon_composite": (.2, .00035, "directional", .30, .55, "dielectric"),
    "technical_polymer": (1., .0008, "organic", .40, .70, "dielectric"),
    "wood_oak": (1.2, .0015, "directional", .55, .88, "dielectric"),
    "leather": (.35, .001, "organic", .45, .80, "dielectric"),
    "fabric_technical": (.1, .00055, "directional", .70, .95, "dielectric"),
}
SIZE = 1024
CONTRACT = "equipment-original-rgb-v1"
PREFIX = "equipmentrgb_"
MAPS = {"albedo.png", "normal.png", "orm.png", "height16.png", "depth.png"}
DEPS = ("prepare_equipment_rgb.py", "prepare_generated_plaster.py",
        "prepare_organic_rgb.py", "prepare_native_4k.py")

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def compute(mid, rgb, size=SIZE):
    tile, relief, pattern, lo, hi, policy = PROFILES[mid]
    maps = build_maps(rgb, size, tile, relief)
    orm = maps["orm.png"]
    grain = np.clip((orm[:,:,1].astype(np.float32)/255-.78)/.14, 0, 1)
    if policy == "metal":
        orm[:,:,0] = 255
        orm[:,:,2] = 255
        orm[:,:,1] = quantize(lo+(hi-lo)*grain)
    elif policy == "oxidation_estimate":
        # Conservative artist rule for a gray-steel / red-brown-rust swatch.
        # Color does not identify a real substance; ambiguous regions require review.
        a = maps["albedo.png"].astype(np.float32)/255
        warmth = np.minimum(a[:,:,0]-a[:,:,1], a[:,:,0]-a[:,:,2])
        rust = np.clip((warmth-.025)/.16, 0, 1)
        rust = rust*rust*(3-2*rust)
        orm[:,:,2] = quantize(1-rust)
        metal_r = .28+.18*grain
        rust_r = .76+.18*grain
        orm[:,:,1] = quantize(metal_r*(1-rust)+rust_r*rust)
        orm[:,:,0] = quantize(1-rust*(1-orm[:,:,0].astype(np.float32)/255))
    else:
        orm[:,:,2] = 0
        orm[:,:,1] = quantize(lo+(hi-lo)*grain)
    return maps

def calculate(mid, source, origin, rights):
    if mid not in PROFILES or any(not isinstance(x,str) or not 0<len(x.strip())<=1024 for x in (origin,rights)):
        raise ValueError("Invalid identity or provenance")
    digest = sha(source)
    rgb = source_pixels(source)
    maps = compute(mid,rgb)
    metrics = {k:seam_metrics_bounded(v) for k,v in maps.items() if k != "height16.png"}
    for axes in metrics.values():
        for m in axes.values():
            for ratio,edge in (("ratio","edge_p95"),("gradient_ratio","gradient_edge_p95")):
                if (m[ratio] is None and m[edge]!=0) or (m[ratio] is not None and m[ratio]>1.5):
                    raise ValueError("Provisional seam gate failed")
    tile,relief,pattern,lo,hi,policy = PROFILES[mid]
    if sha(source)!=digest: raise ValueError("Source changed")
    return maps,{"schema_version":1,"contract":CONTRACT,"id":mid,"status":"candidate",
        "pattern":pattern,"source_sha256":digest,"source_size":list(rgb.shape[:2]),
        "origin_declared":origin,"rights_declared":rights,"runtime_size":[SIZE,SIZE],
        "tile_meters":[tile,tile],"relief_m":relief,"provisional_seam_gate":True,
        "recipe_sha256":sha(Path(__file__)),
        "dependency_hashes":{n:sha(Path(__file__).with_name(n)) for n in DEPS},
        "tool_versions":{"numpy":np.__version__,"pillow":PIL_VERSION},"metrics":metrics,
        "metallic_policy":policy,"roughness_bounds":[lo,hi],
        "qualification":"Artist-assigned material response and RGB-derived relief estimates; review only, not measured PBR"}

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
    if not isinstance(m,dict) or not isinstance(m.get("files"),dict) or set(m["files"])!=names or {p.name for p in folder.iterdir()}!=names|{"manifest.json"}:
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
    m=validate(folder); dest=root/m["id"]/(PREFIX+sha(folder/"manifest.json")[:12])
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
