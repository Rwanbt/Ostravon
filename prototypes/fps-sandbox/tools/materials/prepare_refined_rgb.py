#!/usr/bin/env python3
"""Immutable second-generation review candidates derived from verified family RGB maps."""
import argparse
import hashlib
import importlib
import json
from pathlib import Path
import shutil
import tempfile

import numpy as np
from PIL import Image, __version__ as PIL_VERSION
from audit_family_rgb_batch import ROOT, BASE_FILES, FAMILIES, inspect_candidate, validate_seam_claim, sha, safe_path
from prepare_native_4k import seam_metrics_bounded
from prepare_generated_plaster import linear, wrap_blur

CONTRACT = "family-refined-rgb-v1"
PREFIX = "refinedrgb_"
PERCEPTUAL = {"aluminum_painted","technical_polymer","carbon_composite","fabric_technical","steel_plate","wood_oak"}
ENVIRONMENT = {"asphalt_road","soil_dry","rock_natural","sand_dry","grass_ground","concrete_rough","concrete_smooth","steel_corroded","leather"}
MAPS = BASE_FILES-{"original.png"}
FAMILY = {mid: family for family, ids in FAMILIES.items() if family!="legacy" for mid in ids}

def algorithm(mid):
    if mid in PERCEPTUAL:
        return "refine_rgb_perceptual"
    if mid in ENVIRONMENT:
        return "refine_rgb_environment"
    raise ValueError("Unsupported refinement ID")

def load_maps(folder):
    maps = {}
    for key in MAPS:
        with Image.open(folder/key) as image:
            if image.size != (1024,1024):
                raise ValueError("Wrong map resolution")
            maps[key] = np.asarray(image).copy()
    check_maps(maps)
    return maps

def check_maps(maps):
    if set(maps)!=MAPS:
        raise ValueError("Unexpected map names")
    for key, a in maps.items():
        shape = (1024,1024,3) if key in {"albedo.png","normal.png","orm.png"} else (1024,1024)
        dtype = np.uint16 if key=="height16.png" else np.uint8
        if a.shape!=shape or a.dtype!=dtype:
            raise ValueError("Unexpected map type "+key)

def stats(maps):
    lum = linear(maps["albedo.png"].astype(np.float32)/255) @ np.array([.2126,.7152,.0722],dtype=np.float32)
    broad=wrap_blur(lum,64)
    fine=lum-wrap_blur(lum,4)
    return {"linear_luma_mean":float(lum.mean()),"broad_luma_std":float(broad.std()),
            "fine_luma_std":float(fine.std()),"normal_xy_std":float(maps["normal.png"][:,:,:2].astype(np.float32).std())}

def calculate(parent):
    parent=Path(parent).absolute()
    mid=parent.parent.name
    family=FAMILY[mid]
    if not parent.name.startswith(family+"rgb_"):
        raise ValueError("Expected first-generation family parent")
    record=inspect_candidate(parent,family,mid)
    pm=importlib.import_module("prepare_"+family+"_rgb").validate(parent)
    raw=load_maps(parent)
    name=algorithm(mid)
    module=importlib.import_module(name)
    refined=module.refine(mid,{k:v.copy() for k,v in raw.items()})
    check_maps(refined)
    metrics={k:seam_metrics_bounded(v) for k,v in refined.items() if k!="height16.png"}
    validate_seam_claim(metrics)
    if np.array_equal(refined["albedo.png"],raw["albedo.png"]) and all(np.array_equal(refined[k],raw[k]) for k in MAPS):
        raise ValueError("Refinement is identical to parent")
    if sha(parent/"manifest.json")!=record["manifest_sha256"]:
        raise ValueError("Parent changed")
    deps={k:sha(Path(__file__).with_name(k)) for k in ("prepare_refined_rgb.py",name+".py","prepare_generated_plaster.py","prepare_native_4k.py")}
    m={k:pm[k] for k in ("id","pattern","source_sha256","source_size","origin_declared","rights_declared","runtime_size","tile_meters","relief_m")}
    m.update(schema_version=1,contract=CONTRACT,status="candidate",provisional_seam_gate=True,
             parent_revision=parent.name,parent_manifest_sha256=record["manifest_sha256"],
             recipe_sha256=deps["prepare_refined_rgb.py"],dependency_hashes=deps,
             algorithm=name,metrics=metrics,comparison={"before":stats(raw),"after":stats(refined)},
             tool_versions={"numpy":np.__version__,"pillow":PIL_VERSION},
             qualification="Bounded artistic map refinement; original preserved; not measured PBR or production qualification")
    return refined,m

def validate(folder,parent):
    folder=Path(folder).absolute()
    m=json.loads(safe_path(folder/"manifest.json",max_bytes=65536).read_text())
    maps,expected=calculate(parent)
    if set(m.get("files",{}))!=BASE_FILES or {p.name for p in folder.iterdir()}!=BASE_FILES|{"manifest.json"}:
        raise ValueError("Unexpected files")
    if any(m.get(k)!=v for k,v in expected.items()):
        raise ValueError("Manifest reproduction failed")
    for key,digest in m["files"].items():
        if sha(folder/key)!=digest:
            raise ValueError("Map digest mismatch: "+key)
    if m["files"]["original.png"]!=m["source_sha256"]:
        raise ValueError("Original changed")
    actual=load_maps(folder)
    if any(not np.array_equal(actual[k],v) for k,v in maps.items()):
        raise ValueError("Map reproduction failed")
    return m

def stage(parent,root=ROOT):
    parent=Path(parent).absolute()
    root=Path(root).absolute()
    maps,m=calculate(parent)
    destroot=safe_path(root/"candidates"/m["id"],directory=True)
    with tempfile.TemporaryDirectory(dir=destroot) as tmp:
        folder=Path(tmp)/"candidate";folder.mkdir()
        shutil.copyfile(parent/"original.png",folder/"original.png")
        for key,a in maps.items():Image.fromarray(a).save(folder/key)
        m["files"]={k:sha(folder/k) for k in sorted(BASE_FILES)}
        (folder/"manifest.json").write_text(json.dumps(m,indent=2,sort_keys=True,allow_nan=False)+"\n")
        dest=destroot/(PREFIX+sha(folder/"manifest.json")[:12])
        if dest.exists() or dest.is_symlink():
            validate(dest,parent)
            return dest
        validate(folder,parent)
        folder.rename(dest)
    return dest

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("parents",nargs="+",type=Path)
    p.add_argument("--root",type=Path,default=ROOT)
    a=p.parse_args()
    errors=0
    for parent in a.parents:
        try:
            path=stage(parent,a.root)
            print(json.dumps({"id":parent.parent.name,"parent":parent.name,"revision":path.name,"status":"staged"}),flush=True)
        except (ValueError,OSError,RuntimeError,KeyError) as e:
            errors+=1
            print(json.dumps({"id":parent.parent.name,"parent":parent.name,"status":"error","error":str(e)}),flush=True)
    raise SystemExit(int(errors>0))
