#!/usr/bin/env python3
"""Original stone swatch on the verified cobble_v2 grid; review-only candidate.

The existing mask, height, normal, ORM and depth remain byte-identical.
Only surface colour changes. The source swatch is not assumed to be tileable.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import numpy as np
from PIL import Image, __version__ as PIL_VERSION
from original_recipes import grid, fields, srgb_to_linear, linear_to_srgb
from structured_pavers import layout, ROWS, COLUMNS, PITCH
from original_pbr import quantize, seam_metrics

ROOT = Path(__file__).resolve().parents[2] / "assets/materials"
SIZE = 1024
BASE_ID = "cobble_stone"
BASE_MAPS = ("normal.png", "orm.png", "depth.png")
BASE_SOURCE = ("mask.png", "height16.png")
SEED = 81307


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_rgb(path):
    with Image.open(path) as im:
        if im.mode != "RGB" or im.width != im.height or not 512 <= im.width <= 4096 or im.info.get("icc_profile"):
            raise ValueError("Expected square untagged sRGB stone swatch, 512–4096 px")
        return np.asarray(im, dtype=np.float32) / 255


def sample_stone(swatch, lx, ly, row, col, swatch_m, seed=SEED):
    """Stable independent patches, with a coherent patch across every tile wrap.

    Local coordinates and periodic stone IDs come from the original grid.
    The sampled source region never crosses the source image border.
    """
    if not np.isfinite(swatch_m) or not .4 <= swatch_m <= 1.6:
        raise ValueError("Swatch extent must be between 0.4 and 1.6 m")
    n = swatch.shape[0]
    # Reduce high frequency source before resampling to the runtime density.
    # A 16 cm stone is approximately 102 texels in the 1K, 1.6 m tile.
    target = min(n, max(256, round(SIZE * swatch_m / 1.6)))
    image = Image.fromarray(quantize(swatch)).resize((target, target), Image.Resampling.LANCZOS)
    tex = srgb_to_linear(np.asarray(image, dtype=np.float32) / 255)
    rng = np.random.default_rng(seed)
    margin = PITCH * .5 / swatch_m + 2 / target
    centers = rng.uniform(margin, 1-margin, (ROWS, COLUMNS, 2))
    turns = rng.integers(0, 4, (ROWS, COLUMNS))[row, col]
    x = np.where(turns == 0, lx, np.where(turns == 1, -ly, np.where(turns == 2, -lx, ly)))
    y = np.where(turns == 0, ly, np.where(turns == 1, lx, np.where(turns == 2, -ly, -lx)))
    center = centers[row, col]
    px = (center[..., 0] + x / swatch_m) * (target - 1)
    py = (center[..., 1] + y / swatch_m) * (target - 1)
    if px.min() < 0 or py.min() < 0 or px.max() >= target-1 or py.max() >= target-1:
        raise ValueError("Stone patch exceeds source extent")
    ix, iy = np.floor(px).astype(np.int32), np.floor(py).astype(np.int32)
    fx, fy = (px-ix)[...,None], (py-iy)[...,None]
    sample = (tex[iy,ix]*(1-fx)+tex[iy,ix+1]*fx)*(1-fy)+(tex[iy+1,ix]*(1-fx)+tex[iy+1,ix+1]*fx)*fy
    tone = rng.uniform(.78, 1.15, (ROWS, COLUMNS))[row,col]
    return np.clip(sample * tone[...,None], 0, 1)


def compose(swatch, base_rgb, mask, swatch_m=.8, seed=SEED):
    if base_rgb.shape != (SIZE, SIZE, 3) or mask.shape != (SIZE, SIZE):
        raise ValueError("Expected canonical 1K base and mask")
    if not all(np.isfinite(a).all() and a.min() >= 0 and a.max() <= 1 for a in (swatch,base_rgb,mask)):
        raise ValueError("Nonfinite or out-of-range pixels")
    if swatch.ndim != 3 or swatch.shape[0] != swatch.shape[1] or swatch.shape[2] != 3:
        raise ValueError("Invalid swatch shape")
    # Identical warps to cobble_v2; no displacement of the authored joint mask.
    u,v = grid(SIZE)
    n = fields(np.random.default_rng(28719), u, v)
    lx,ly,row,col = layout(u,v,(n[9]-.5)*.004,(n[4]-.5)*.003)
    sample = sample_stone(swatch,lx,ly,row,col,swatch_m,seed)
    result = linear_to_srgb(srgb_to_linear(base_rgb)*(1-mask[...,None])+sample*mask[...,None])
    result = quantize(result)
    # Exact mortar pixels even after the linear round trip.
    result[mask == 0] = quantize(base_rgb)[mask == 0]
    return result


def base_contract(root):
    source, runtime = root/"source"/BASE_ID, root/"library"/BASE_ID
    manifest = json.loads((source/"manifest.json").read_text())
    if (manifest.get("recipe"),manifest.get("seed"),manifest.get("resolution"),
        manifest.get("tile_meters"),manifest.get("relief_m")) != ("cobble_v2",28719,[SIZE,SIZE],[1.6,1.6],.018):
        raise ValueError("Incompatible base geometry")
    for folder,key,names in ((source,"source_files",BASE_SOURCE),
                             (runtime,"runtime_files",("albedo.png",)+BASE_MAPS)):
        for name in names:
            if sha(folder/name) != manifest[key][name]:
                raise ValueError("Base hash mismatch: "+name)
    return source,runtime,manifest


def passes(metrics):
    return all((v["ratio"] is not None and v["ratio"]<=1.5 or v["ratio"] is None and v["edge_p95"]==0)
            and (v["gradient_ratio"] is not None and v["gradient_ratio"]<=1.5 or v["gradient_ratio"] is None and v["gradient_edge_p95"]==0)
            for axes in metrics.values() for v in axes.values())


def prepare(source, destination, origin, rights, swatch_m=.8, root=ROOT):
    source,destination = Path(source),Path(destination)
    if destination.exists() or not source.is_file() or not origin.strip() or not rights.strip():
        raise ValueError("Require original swatch, new destination and declared provenance")
    base_source,base_runtime,base = base_contract(root)
    with Image.open(base_runtime/"albedo.png") as im:
        rgb = np.asarray(im,dtype=np.float32)/255
    with Image.open(base_source/"mask.png") as im:
        mask = np.asarray(im,dtype=np.float32)/255
    swatch = read_rgb(source)
    result = compose(swatch,rgb,mask,swatch_m)
    destination.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        stage=Path(tmp)/"candidate";stage.mkdir()
        original=stage/("original"+source.suffix.lower())
        shutil.copyfile(source,original)
        Image.fromarray(result).save(stage/"albedo.png")
        for name in BASE_MAPS:
            shutil.copyfile(base_runtime/name,stage/name)
        for name in BASE_SOURCE:
            shutil.copyfile(base_source/name,stage/name)
        metrics={}
        for name in ("albedo.png",)+BASE_MAPS:
            with Image.open(stage/name) as im:
                metrics[name]=seam_metrics(np.asarray(im,dtype=np.float32)/255)
        manifest={"schema_version":1,"id":BASE_ID,"status":"candidate","pattern":"structured",
            "method":"generated swatch mapped to periodic V2 stone IDs; original joint mask and relief unchanged",
            "origin_declared":origin,"rights_declared":rights,"source_sha256":sha(original),
            "recipe_sha256":sha(Path(__file__)), "seed":SEED,"swatch_extent_m":swatch_m,
            "runtime_size":[SIZE,SIZE],"tile_meters":[1.6,1.6],"relief_m":.018,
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
    m=prepare(a.source,a.destination,a.origin,a.rights,a.swatch_m)
    print("Review candidate only; provisional seam gate:",m["provisional_seam_gate"])
