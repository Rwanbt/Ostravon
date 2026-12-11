#!/usr/bin/env python3
"""Map an original clay swatch onto the immutable aged_brick_v1 running bond."""
import argparse
import json
from pathlib import Path
import shutil
import tempfile
import numpy as np
from PIL import Image, __version__ as PIL_VERSION
from original_recipes import grid, srgb_to_linear, linear_to_srgb
from original_pbr import quantize, seam_metrics
from prepare_generated_pavers import ROOT, SIZE, BASE_MAPS, BASE_SOURCE, sha, read_rgb, passes

BASE_ID = "brick_red"
SEED = 81308


def layout(u, v):
    y = v * 20
    row = np.floor(y).astype(np.int32)
    x = u * 8 + (row % 2) * .5
    col = np.floor(x).astype(np.int32)
    return (x-col-.5)*.2, (y-row-.5)*.08, row % 20, col % 8


def sample_clay(swatch, lx, ly, row, col, swatch_m, seed=SEED):
    if not np.isfinite(swatch_m) or not .4 <= swatch_m <= 1.6:
        raise ValueError("Swatch extent must be between 0.4 and 1.6 m")
    target = min(swatch.shape[0], max(256, round(SIZE*swatch_m/1.6)))
    image = Image.fromarray(quantize(swatch)).resize((target,target), Image.Resampling.LANCZOS)
    tex = srgb_to_linear(np.asarray(image,dtype=np.float32)/255)
    rng = np.random.default_rng(seed)
    margin = np.array([.1,.04])/swatch_m + 2/target
    center = rng.uniform(margin,1-margin,(20,8,2))[row,col]
    # Keep horizontal grain orientation: only 180-degree rotations.
    sign = rng.choice([-1,1],(20,8))[row,col]
    px = (center[...,0]+lx*sign/swatch_m)*(target-1)
    py = (center[...,1]+ly*sign/swatch_m)*(target-1)
    if px.min()<0 or py.min()<0 or px.max()>=target-1 or py.max()>=target-1:
        raise ValueError("Clay patch exceeds source extent")
    ix,iy=np.floor(px).astype(np.int32),np.floor(py).astype(np.int32)
    fx,fy=(px-ix)[...,None],(py-iy)[...,None]
    sample=(tex[iy,ix]*(1-fx)+tex[iy,ix+1]*fx)*(1-fy)+(tex[iy+1,ix]*(1-fx)+tex[iy+1,ix+1]*fx)*fy
    tone=rng.uniform(.78,1.15,(20,8))[row,col]
    return np.clip(sample*tone[...,None],0,1)


def compose(swatch, base_rgb, mask, swatch_m=.8):
    if base_rgb.shape!=(SIZE,SIZE,3) or mask.shape!=(SIZE,SIZE):
        raise ValueError("Expected canonical 1K base and mask")
    if swatch.ndim!=3 or swatch.shape[0]!=swatch.shape[1] or swatch.shape[2]!=3:
        raise ValueError("Invalid swatch shape")
    if not all(np.isfinite(a).all() and a.min()>=0 and a.max()<=1 for a in (swatch,base_rgb,mask)):
        raise ValueError("Invalid pixels")
    sample=sample_clay(swatch,*layout(*grid(SIZE)),swatch_m)
    result=quantize(linear_to_srgb(srgb_to_linear(base_rgb)*(1-mask[...,None])+sample*mask[...,None]))
    result[mask==0]=quantize(base_rgb)[mask==0]
    return result


def base_contract(root):
    source,runtime=root/"source"/BASE_ID,root/"library"/BASE_ID
    manifest=json.loads((source/"manifest.json").read_text())
    if (manifest.get("recipe"),manifest.get("seed"),manifest.get("resolution"),
        manifest.get("tile_meters"),manifest.get("relief_m"))!=("aged_brick_v1",17321,[SIZE,SIZE],[1.6,1.6],.012):
        raise ValueError("Incompatible brick geometry")
    for folder,key,names in ((source,"source_files",BASE_SOURCE),(runtime,"runtime_files",("albedo.png",)+BASE_MAPS)):
        for name in names:
            if sha(folder/name)!=manifest[key][name]:
                raise ValueError("Base hash mismatch: "+name)
    return source,runtime,manifest


def prepare(source,destination,origin,rights,swatch_m=.8,root=ROOT):
    source,destination=Path(source),Path(destination)
    if destination.exists() or not source.is_file() or not origin.strip() or not rights.strip():
        raise ValueError("Require original swatch, new destination and declared provenance")
    base_source,base_runtime,base=base_contract(root)
    with Image.open(base_runtime/"albedo.png") as im:
        rgb=np.asarray(im,dtype=np.float32)/255
    with Image.open(base_source/"mask.png") as im:
        mask=np.asarray(im,dtype=np.float32)/255
    result=compose(read_rgb(source),rgb,mask,swatch_m)
    destination.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        stage=Path(tmp)/"candidate";stage.mkdir()
        original=stage/("original"+source.suffix.lower());shutil.copyfile(source,original)
        Image.fromarray(result).save(stage/"albedo.png")
        for name in BASE_MAPS: shutil.copyfile(base_runtime/name,stage/name)
        for name in BASE_SOURCE: shutil.copyfile(base_source/name,stage/name)
        metrics={}
        for name in ("albedo.png",)+BASE_MAPS:
            with Image.open(stage/name) as im: metrics[name]=seam_metrics(np.asarray(im,dtype=np.float32)/255)
        manifest={"schema_version":1,"id":BASE_ID,"status":"candidate","pattern":"structured",
            "method":"original clay swatch mapped to 8x20 running bond; unchanged joints and relief",
            "origin_declared":origin,"rights_declared":rights,"source_sha256":sha(original),
            "recipe_sha256":sha(Path(__file__)),"seed":SEED,"swatch_extent_m":swatch_m,
            "runtime_size":[SIZE,SIZE],"tile_meters":[1.6,1.6],"relief_m":.012,
            "base_recipe":base["recipe"],"base_manifest_sha256":sha(base_source/"manifest.json"),
            "base_files":{name:sha(stage/name) for name in BASE_MAPS+BASE_SOURCE},
            "metrics":metrics,"provisional_seam_gate":passes(metrics),
            "tool_versions":{"numpy":np.__version__,"pillow":PIL_VERSION},
            "files":{p.name:sha(p) for p in sorted(stage.iterdir())}}
        (stage/"manifest.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n")
        stage.rename(destination)
    return manifest


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path);p.add_argument("destination",type=Path)
    p.add_argument("--origin",required=True);p.add_argument("--rights",required=True)
    p.add_argument("--swatch-m",type=float,default=.8);p.add_argument("--confirm-original",action="store_true",required=True)
    a=p.parse_args()
    print("Review candidate only; provisional seam gate:",prepare(a.source,a.destination,a.origin,a.rights,a.swatch_m)["provisional_seam_gate"])
