#!/usr/bin/env python3
"""Native 2K structured PBR candidates; never replace the 1K master.

Evaluate the canonical analytic geometry on a new pixel lattice. The maps
are not byte-identical to 1K. Source colour is sampled at the new density.
No measured relief is inferred from colour; all data maps are procedural.
"""
import argparse
import json
from pathlib import Path
import shutil
import tempfile

import numpy as np
from PIL import Image, __version__ as PIL_VERSION

from original_recipes import RECIPES as GEOMETRY, fields, srgb_to_linear, linear_to_srgb
from original_pbr import quantize, normal_from_height, seam_metrics
from prepare_generated_pavers import ROOT, sha, read_rgb, passes
from stage_generated_structured import RECIPES
from structured_pavers import layout as stone_layout

SIZE = 2048
TILE_M = 1.6
BLOCK_ROWS = 128
MAPS = ("albedo.png", "normal.png", "orm.png", "depth.png", "height16.png", "mask.png")
CONTRACT = "native-structured-2k-v1"


def dependency_hashes(mid):
    names = ["original_recipes.py", "original_pbr.py", Path(RECIPES[mid].__file__).name]
    if mid == "cobble_stone":
        names.append("structured_pavers.py")
    return {name:sha(Path(__file__).with_name(name)) for name in names}


def valid_extent(extent):
    return not isinstance(extent,bool) and isinstance(extent,(float,int)) and np.isfinite(extent) and .4<=extent<=1.6


def read_source(path):
    if path.is_symlink() or not path.is_file() or path.stat().st_size>32*1024*1024:
        raise ValueError("Invalid source file")
    with Image.open(path) as image:
        if image.format!="PNG":
            raise ValueError("Source must be a genuine PNG")
    return read_rgb(path)


def source_texture(swatch,extent):
    size = min(swatch.shape[0], max(256, round(SIZE * extent / TILE_M)))
    image = Image.fromarray(quantize(swatch)).resize((size, size), Image.Resampling.LANCZOS)
    return srgb_to_linear(np.asarray(image, dtype=np.float32) / 255)


def sample_source(tex, u, v, noise, mid, extent):
    """Same physical per-element sampling strategy, at native 2K density."""
    size = tex.shape[0]
    recipe = RECIPES[mid]
    rng = np.random.default_rng(recipe.SEED)
    if mid == "cobble_stone":
        lx, ly, row, col = stone_layout(u, v, (noise[9]-.5)*.004, (noise[4]-.5)*.003)
        margin = .08/extent+2/size
        center = rng.uniform(margin, 1-margin, (10, 10, 2))[row, col]
        turns = rng.integers(0, 4, (10, 10))[row, col]
        x = np.where(turns==0, lx, np.where(turns==1, -ly, np.where(turns==2, -lx, ly)))
        y = np.where(turns==0, ly, np.where(turns==1, lx, np.where(turns==2, -ly, -lx)))
        tone = rng.uniform(.78, 1.15, (10, 10))[row, col]
    else:
        lx, ly, row, col = recipe.layout(u, v)
        margin = np.array([.1,.04])/extent+2/size
        center = rng.uniform(margin, 1-margin, (20, 8, 2))[row, col]
        sign = rng.choice([-1, 1], (20, 8))[row, col]
        x, y = lx*sign, ly*sign
        tone = rng.uniform(.78, 1.15, (20, 8))[row, col]
    px = (center[...,0]+x/extent)*(size-1)
    py = (center[...,1]+y/extent)*(size-1)
    if min(px.min(),py.min()) < 0 or max(px.max(),py.max()) >= size-1:
        raise ValueError("Sample outside original swatch")
    ix, iy = np.floor(px).astype(np.int32), np.floor(py).astype(np.int32)
    fx, fy = (px-ix)[...,None], (py-iy)[...,None]
    sample = (tex[iy,ix]*(1-fx)+tex[iy,ix+1]*fx)*(1-fy)+(tex[iy+1,ix]*(1-fx)+tex[iy+1,ix+1]*fx)*fy
    return np.clip(sample*tone[...,None], 0, 1)


def compute(swatch, mid, base, extent, block_rows=BLOCK_ROWS):
    if mid not in RECIPES or not 1 <= block_rows <= SIZE or not valid_extent(extent):
        raise ValueError("Invalid native recipe")
    if swatch.ndim!=3 or swatch.shape[0]!=swatch.shape[1] or swatch.shape[2]!=3 or not np.isfinite(swatch).all() or swatch.min()<0 or swatch.max()>1:
        raise ValueError("Invalid source pixels")
    if swatch.shape[0] / extent < SIZE / TILE_M:
        raise ValueError("Source density insufficient for native 2K; do not upscale")
    tex = source_texture(swatch,extent)
    axis = (np.arange(SIZE,dtype=np.float32)+.5)/SIZE
    albedo = np.empty((SIZE,SIZE,3), np.uint8)
    height = np.empty((SIZE,SIZE), np.uint16)
    mask = np.empty((SIZE,SIZE), np.uint8)
    orm = np.empty((SIZE,SIZE,3), np.uint8)
    for start in range(0,SIZE,block_rows):
        end = min(start+block_rows,SIZE)
        u,v = np.meshgrid(axis,axis[start:end])
        # Each block replays the same seeded toroidal lattice and stone table.
        # Row partitioning changes memory cost only, never the material phase.
        rng = np.random.default_rng(base["seed"])
        n = fields(rng,u,v)
        color,h,rough,ao,solid = GEOMETRY[base["recipe"]](rng,u,v,n)
        sampled = sample_source(tex,u,v,n,mid,extent)
        linear = srgb_to_linear(color)*(1-solid[...,None])+sampled*solid[...,None]
        albedo[start:end] = quantize(linear_to_srgb(linear))
        mask[start:end] = quantize(solid)
        height[start:end] = quantize(h,16)
        orm[start:end,:,0] = quantize(ao)
        orm[start:end,:,1] = quantize(rough)
        orm[start:end,:,2] = 0
    h = height.astype(np.float32)/65535
    normal = quantize(normal_from_height(h,[TILE_M,TILE_M],base["relief_m"])*.5+.5)
    return dict(zip(MAPS,(albedo,normal,orm,quantize(1-h),height,mask)))


def diagnostics(maps):
    return {name:seam_metrics(maps[name].astype(np.float32)/255) for name in MAPS[:4]}


def prepare(mid, original, destination, origin, rights, extent=.4, root=ROOT):
    original,destination = Path(original),Path(destination)
    if mid not in RECIPES or destination.exists() or original.suffix.lower()!=".png":
        raise ValueError("Require supported ID, original PNG, new destination")
    if not origin.strip() or not rights.strip() or not valid_extent(extent):
        raise ValueError("Provenance and metric source extent required")
    source,_,base = RECIPES[mid].base_contract(root)
    maps = compute(read_source(original),mid,base,extent)
    metrics = diagnostics(maps)
    destination.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        target = Path(tmp)/"candidate";target.mkdir()
        shutil.copyfile(original,target/"original.png")
        for name,value in maps.items():
            Image.fromarray(value).save(target/name)
        m = {"schema_version":3,"contract":CONTRACT,"id":mid,"status":"candidate",
             "pattern":"structured","origin_declared":origin,"rights_declared":rights,
             "source_sha256":sha(target/"original.png"),"recipe_sha256":sha(Path(__file__)),
             "seed":RECIPES[mid].SEED,"swatch_extent_m":extent,"runtime_size":[SIZE,SIZE],
             "tile_meters":base["tile_meters"],"relief_m":base["relief_m"],
             "base_recipe":base["recipe"],"base_manifest_sha256":sha(source/"manifest.json"),
             "geometry_method":"canonical analytic recipe evaluated at native 2048; not byte-identical to 1K",
             "dependency_hashes":dependency_hashes(mid),
             "tool_versions":{"numpy":np.__version__,"pillow":PIL_VERSION},
             "metrics":metrics,"provisional_seam_gate":passes(metrics),
             "files":{p.name:sha(p) for p in sorted(target.iterdir())}}
        (target/"manifest.json").write_text(json.dumps(m,indent=2,sort_keys=True)+"\n")
        target.rename(destination)
    return m


def validate(folder,root=ROOT):
    folder=Path(folder)
    path=folder/"manifest.json"
    if not path.is_file() or path.is_symlink() or path.stat().st_size>262144:
        raise ValueError("Invalid manifest")
    m=json.loads(path.read_text())
    mid=m.get("id")
    if mid not in RECIPES or m.get("schema_version")!=3 or m.get("contract")!=CONTRACT or m.get("status")!="candidate":
        raise ValueError("Unknown candidate contract")
    source,_,base=RECIPES[mid].base_contract(root)
    expected={"recipe_sha256":sha(Path(__file__)),"base_manifest_sha256":sha(source/"manifest.json"),
              "runtime_size":[SIZE,SIZE],"base_recipe":base["recipe"],"tile_meters":base["tile_meters"],
              "relief_m":base["relief_m"],"pattern":"structured","seed":RECIPES[mid].SEED,
              "dependency_hashes":dependency_hashes(mid)}
    if any(m.get(k)!=v for k,v in expected.items()):
        raise ValueError("Canonical geometry or recipe mismatch")
    if any(not isinstance(m.get(k),str) or not m[k].strip() for k in ("origin_declared","rights_declared")):
        raise ValueError("Missing provenance")
    files=m.get("files",{})
    if not isinstance(files,dict) or set(files)!=set(MAPS)|{"original.png"} or {p.name for p in folder.iterdir()}!=set(files)|{"manifest.json"}:
        raise ValueError("Unexpected candidate files")
    for name,digest in files.items():
        p=folder/name
        if p.is_symlink() or not p.is_file() or p.stat().st_size>64*1024*1024 or sha(p)!=digest:
            raise ValueError("File mismatch: "+name)
    if files["original.png"]!=m.get("source_sha256"):
        raise ValueError("Original digest mismatch")
    extent=m.get("swatch_extent_m")
    if not valid_extent(extent):
        raise ValueError("Invalid swatch extent")
    maps=compute(read_source(folder/"original.png"),mid,base,extent)
    for name,value in maps.items():
        with Image.open(folder/name) as image:
            if image.size!=(SIZE,SIZE) or not np.array_equal(np.asarray(image),value):
                raise ValueError("Native map does not reproduce: "+name)
    metrics=diagnostics(maps)
    if not passes(metrics) or m.get("provisional_seam_gate") is not True or metrics!=m.get("metrics"):
        raise ValueError("Native seam gate failed")
    return m


def stage(folder,root=ROOT):
    m=validate(folder,root)
    dest=root/"source/candidates"/m["id"]/("native2k_"+m["source_sha256"][:12])
    if dest.exists() or dest.is_symlink():
        raise ValueError("Candidate already exists")
    dest.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        target=Path(tmp)/"candidate"
        shutil.copytree(folder,target)
        validate(target,root)
        target.rename(dest)
    return dest


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    sub=p.add_subparsers(dest="action",required=True)
    make=sub.add_parser("prepare")
    make.add_argument("id",choices=sorted(RECIPES));make.add_argument("source",type=Path);make.add_argument("destination",type=Path)
    make.add_argument("--origin",required=True);make.add_argument("--rights",required=True)
    make.add_argument("--swatch-m",type=float,default=.4);make.add_argument("--confirm-original",action="store_true",required=True)
    for action in ("validate","stage"):
        sub.add_parser(action).add_argument("candidate",type=Path)
    a=p.parse_args()
    if a.action=="prepare":
        m=prepare(a.id,a.source,a.destination,a.origin,a.rights,a.swatch_m)
        print("Review only, seam gate:",m["provisional_seam_gate"])
    elif a.action=="validate":
        print(validate(a.candidate)["id"],"verified; not promoted")
    else:
        print(stage(a.candidate))
