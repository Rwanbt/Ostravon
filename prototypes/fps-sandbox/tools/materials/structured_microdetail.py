#!/usr/bin/env python3
"""Review-only microrelief: preserve canonical POM depth and joint topology.

The colour-derived signal is an artistic estimate, not measured geometry.
A separate combined height is used only to derive tangent normals.
"""
import argparse
import json
from pathlib import Path
import shutil
import tempfile
import numpy as np
from PIL import Image
from original_pbr import normal_from_height, quantize, seam_metrics
from original_recipes import srgb_to_linear
from prepare_generated_plaster import wrap_blur
from prepare_generated_pavers import ROOT, sha, passes
from stage_generated_structured import validate as validate_colour, RECIPES

AMPLITUDE_M = {"brick_red": .0003, "cobble_stone": .00045}
DETAIL = "micro_height16.png"


def derive(albedo, height, mask, normal, relief_m, amplitude_m):
    """Bound the signed displacement, protect edges, preserve normal outside support."""
    if (albedo.shape != (1024,1024,3) or height.shape != (1024,1024)
            or mask.shape != height.shape or normal.shape != albedo.shape):
        raise ValueError("Invalid canonical maps")
    if not np.isfinite(relief_m) or not np.isfinite(amplitude_m) or not 0 < amplitude_m <= .00045 or relief_m <= 0:
        raise ValueError("Invalid metric amplitude")
    # Require fully solid material within a conservative 3-texel neighbourhood.
    solid = mask == 255
    interior = solid.copy()
    for axis in (0,1):
        for offset in (-3,-2,-1,1,2,3):
            interior &= np.roll(solid,offset,axis)
    # Smooth the inside-only taper; never let blur introduce support into mortar.
    weight = wrap_blur(interior.astype(np.float32),2) * interior
    rgb=srgb_to_linear(albedo.astype(np.float32)/255)
    lum=rgb @ np.array([.2126,.7152,.0722],dtype=np.float32)
    log_lum=np.log(np.maximum(lum,.015))
    # Bandpass suppresses broad pigment gradients and isolated pixel noise.
    band=wrap_blur(log_lum,1)-wrap_blur(log_lum,5)
    scale=max(float(np.percentile(np.abs(band[interior]),95)),.035) if interior.any() else .035
    signal=np.clip(band/scale,-1,1)*weight
    base=height.astype(np.float32)/65535
    combined=quantize(base+signal*(amplitude_m/relief_m),16)
    changed=combined!=height
    affected=changed.copy()
    for axis in (0,1):
        for offset in (-1,1):
            affected |= np.roll(changed,offset,axis)
    generated=quantize(normal_from_height(combined.astype(np.float32)/65535,[1.6,1.6],relief_m)*.5+.5)
    result=normal.copy()
    result[affected]=generated[affected]
    if np.any(affected & ~solid):
        raise ValueError("Microdetail crossed joint mask")
    return combined,result


def read(folder,name):
    with Image.open(folder/name) as image:
        return np.asarray(image).copy()


def metrics(folder):
    return {name:seam_metrics(read(folder,name).astype(np.float32)/(65535 if name==DETAIL else 255))
            for name in ("albedo.png","normal.png","orm.png","depth.png",DETAIL)}


def prepare(folder,destination,root=ROOT):
    folder,destination=Path(folder),Path(destination)
    if destination.exists():
        raise ValueError("Candidate destination already exists")
    m=validate_colour(folder,root)
    amplitude=AMPLITUDE_M[m["id"]]
    h,n=derive(read(folder,"albedo.png"),read(folder,"height16.png"),
               read(folder,"mask.png"),read(folder,"normal.png"),m["relief_m"],amplitude)
    destination.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        target=Path(tmp)/"candidate"
        shutil.copytree(folder,target)
        Image.fromarray(h).save(target/DETAIL)
        Image.fromarray(n).save(target/"normal.png")
        m["schema_version"]=2
        m["microdetail"]={"recipe_sha256":sha(Path(__file__)),"amplitude_m":amplitude,
                          "method":"bounded masked log-luminance bandpass; normal-only, canonical POM retained"}
        m["files"][DETAIL]=sha(target/DETAIL)
        m["files"]["normal.png"]=sha(target/"normal.png")
        m["metrics"]=metrics(target)
        m["provisional_seam_gate"]=passes(m["metrics"])
        (target/"manifest.json").write_text(json.dumps(m,indent=2,sort_keys=True)+"\n")
        target.rename(destination)
    return m


def validate(folder,root=ROOT):
    folder=Path(folder)
    path=folder/"manifest.json"
    if not path.is_file() or path.is_symlink() or path.stat().st_size>262144:
        raise ValueError("Invalid manifest")
    m=json.loads(path.read_text())
    recipe=RECIPES.get(m.get("id"))
    detail=m.get("microdetail",{})
    if (recipe is None or m.get("schema_version")!=2 or
        detail.get("recipe_sha256")!=sha(Path(__file__)) or detail.get("amplitude_m")!=AMPLITUDE_M[m["id"]]):
        raise ValueError("Unknown microdetail contract")
    files=m.get("files",{})
    if not isinstance(files,dict) or DETAIL not in files or "normal.png" not in files:
        raise ValueError("Missing detail maps")
    if set(files)|{"manifest.json"}!={p.name for p in folder.iterdir()}:
        raise ValueError("Unexpected files")
    for name,digest in files.items():
        p=folder/name
        if Path(name).name!=name or p.is_symlink() or not p.is_file() or p.stat().st_size>64*1024*1024 or sha(p)!=digest:
            raise ValueError("File mismatch: "+name)
    source,runtime,base=recipe.base_contract(root)
    # Restore the colour-only candidate in a disposable directory and invoke
    # the existing full validator (including exact colour reconstruction).
    with tempfile.TemporaryDirectory() as tmp:
        restored=Path(tmp)/"candidate";shutil.copytree(folder,restored)
        (restored/DETAIL).unlink()
        shutil.copyfile(runtime/"normal.png",restored/"normal.png")
        old=json.loads(json.dumps(m));old["schema_version"]=1;old.pop("microdetail")
        old["files"].pop(DETAIL);old["files"]["normal.png"]=base["runtime_files"]["normal.png"]
        (restored/"manifest.json").write_text(json.dumps(old))
        validate_colour(restored,root)
    h,n=derive(read(folder,"albedo.png"),read(source,"height16.png"),read(source,"mask.png"),
               read(runtime,"normal.png"),m["relief_m"],AMPLITUDE_M[m["id"]])
    if not np.array_equal(h,read(folder,DETAIL)) or not np.array_equal(n,read(folder,"normal.png")):
        raise ValueError("Microdetail does not reproduce")
    if not passes(metrics(folder)) or m.get("provisional_seam_gate") is not True:
        raise ValueError("Seam gate failed")
    return m


def stage(folder,root=ROOT):
    m=validate(folder,root)
    dest=root/"source/candidates"/m["id"]/("micro_"+m["source_sha256"][:12])
    if dest.exists():
        raise ValueError("Candidate already exists")
    dest.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        target=Path(tmp)/"candidate";shutil.copytree(folder,target)
        validate(target,root);target.rename(dest)
    return dest


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    sub=p.add_subparsers(dest="action",required=True)
    make=sub.add_parser("prepare");make.add_argument("candidate",type=Path);make.add_argument("destination",type=Path)
    for action in ("validate","stage"):
        cmd=sub.add_parser(action);cmd.add_argument("candidate",type=Path)
    args=p.parse_args()
    if args.action=="prepare":
        print("Review candidate only; provisional seam gate:",prepare(args.candidate,args.destination)["provisional_seam_gate"])
    elif args.action=="validate":
        print(validate(args.candidate)["id"],"verified; not promoted")
    else:
        print(stage(args.candidate))
