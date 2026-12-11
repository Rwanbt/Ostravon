#!/usr/bin/env python3
"""Offline 4K structured PBR candidate, bounded row work and integer histograms.

No production promotion or editor loader. Colour source density must suffice.
The normal map is derived from the native procedural height, not a scan.
"""
import argparse
import json
from pathlib import Path
import shutil
import tempfile

import numpy as np
from PIL import Image, __version__ as PIL_VERSION

import prepare_native_structured as native
from original_recipes import RECIPES as GEOMETRY, fields, srgb_to_linear, linear_to_srgb
from original_pbr import quantize, normal_from_height

SIZE = 4096
BLOCK_ROWS = 64
CONTRACT = "native-structured-4k-offline-v1"


def percentile(hist):
    total = int(hist.sum())
    if total == 0:
        raise ValueError("Empty histogram")
    rank = .95*(total-1)
    cumulative = np.cumsum(hist)
    lo, hi = np.searchsorted(cumulative, [int(np.floor(rank))+1,int(np.ceil(rank))+1])
    return float((lo+(hi-lo)*(rank-np.floor(rank)))/255)


def seam_metrics_bounded(image, rows=64):
    """Same p95 value/gradient definition as original_pbr on uint8 maps.

    Histograms have exact integer bins, then convert to normalized values.
    No full-size float64 intermediate or percentile sorting.
    """
    if image.dtype != np.uint8 or image.ndim not in (2,3) or min(image.shape[:2])<3:
        raise ValueError("Expected uint8 raster")
    result = {}
    for axis,label in ((1,"x"),(0,"y")):
        a=np.moveaxis(image,axis,0)
        counts=np.zeros(256,np.int64);gradients=np.zeros(511,np.int64)
        for start in range(0,len(a)-1,rows):
            stop=min(start+rows,len(a)-1)
            block=a[start:min(stop+2,len(a))].astype(np.int16)
            d=np.diff(block,axis=0)
            counts+=np.bincount(np.abs(d[:stop-start]).ravel(),minlength=256)
            g=np.diff(d,axis=0)
            gradients+=np.bincount(np.abs(g).ravel(),minlength=511)
        wrap=a[0].astype(np.int16)-a[-1]
        first=a[1].astype(np.int16)-a[0]
        last=a[-1].astype(np.int16)-a[-2]
        edge=float(np.percentile(np.abs(wrap),95)/255)
        jump=float(np.percentile(np.abs(np.stack((wrap-last,first-wrap))),95)/255)
        p95,gp95=percentile(counts),percentile(gradients)
        result[label]={"edge_p95":edge,"interior_p95":p95,"ratio":edge/p95 if p95 else None,
            "gradient_edge_p95":jump,"gradient_interior_p95":gp95,
            "gradient_ratio":jump/gp95 if gp95 else None}
    return result


def compute(swatch,mid,base,extent,*,size=SIZE,rows=BLOCK_ROWS):
    if mid not in native.RECIPES or size not in (64,128,2048,4096) or not 1<=rows<=128 or not native.valid_extent(extent):
        raise ValueError("Invalid bounded native recipe")
    if swatch.ndim!=3 or swatch.shape[0]!=swatch.shape[1] or swatch.shape[2]!=3 or not np.isfinite(swatch).all() or swatch.min()<0 or swatch.max()>1:
        raise ValueError("Invalid source pixels")
    if swatch.shape[0]/extent < size/native.TILE_M:
        raise ValueError("Source density insufficient; do not upscale")
    target=min(swatch.shape[0],max(256,round(size*extent/native.TILE_M)))
    tex=srgb_to_linear(np.asarray(Image.fromarray(quantize(swatch)).resize((target,target),Image.Resampling.LANCZOS),dtype=np.float32)/255)
    axis=(np.arange(size,dtype=np.float32)+.5)/size
    albedo=np.empty((size,size,3),np.uint8)
    height=np.empty((size,size),np.uint16)
    mask=np.empty((size,size),np.uint8)
    orm=np.empty_like(albedo)
    for start in range(0,size,rows):
        end=min(start+rows,size)
        u,v=np.meshgrid(axis,axis[start:end])
        rng=np.random.default_rng(base["seed"])
        n=fields(rng,u,v)
        color,h,rough,ao,solid=GEOMETRY[base["recipe"]](rng,u,v,n)
        sampled=native.sample_source(tex,u,v,n,mid,extent)
        linear=srgb_to_linear(color)*(1-solid[...,None])+sampled*solid[...,None]
        albedo[start:end]=quantize(linear_to_srgb(linear))
        height[start:end]=quantize(h,16)
        mask[start:end]=quantize(solid)
        orm[start:end,:,0]=quantize(ao)
        orm[start:end,:,1]=quantize(rough)
        orm[start:end,:,2]=0
    normal=np.empty_like(albedo);depth=np.empty_like(mask)
    for start in range(0,size,rows):
        end=min(start+rows,size)
        h=height[np.arange(start-1,end+1)%size].astype(np.float32)/65535
        # The local band's physical height includes its two halo rows.
        n=normal_from_height(h,[native.TILE_M,native.TILE_M*h.shape[0]/size],base["relief_m"])
        normal[start:end]=quantize(n[1:-1]*.5+.5)
        depth[start:end]=quantize(1-h[1:-1])
    return dict(zip(native.MAPS,(albedo,normal,orm,depth,height,mask)))


def prepare(mid,source,destination,origin,rights,extent):
    source,destination=Path(source),Path(destination)
    if mid not in native.RECIPES or destination.exists() or not origin.strip() or not rights.strip():
        raise ValueError("Require supported ID, new destination and provenance")
    base_source,_,base=native.RECIPES[mid].base_contract(native.ROOT)
    source_sha=native.sha(source)
    maps=compute(native.read_source(source),mid,base,extent)
    metrics={name:seam_metrics_bounded(maps[name]) for name in native.MAPS[:4]}
    destination.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        target=Path(tmp)/"candidate";target.mkdir()
        shutil.copyfile(source,target/"original.png")
        if native.sha(target/"original.png")!=source_sha:
            raise ValueError("Source changed during preparation")
        for name,value in maps.items():
            Image.fromarray(value).save(target/name)
        manifest={"schema_version":4,"contract":CONTRACT,"id":mid,"status":"offline_candidate",
            "runtime_size":[SIZE,SIZE],"tile_meters":base["tile_meters"],"relief_m":base["relief_m"],
            "source_sha256":source_sha,"swatch_extent_m":extent,"origin_declared":origin,"rights_declared":rights,
            "base_manifest_sha256":native.sha(base_source/"manifest.json"),"base_recipe":base["recipe"],
            "recipe_sha256":native.sha(Path(__file__)),"native_2k_dependency_sha256":native.sha(Path(native.__file__)),
            "dependency_hashes":native.dependency_hashes(mid),"tool_versions":{"numpy":np.__version__,"pillow":PIL_VERSION},
            "metrics":metrics,"provisional_seam_gate":native.passes(metrics),
            "files":{p.name:native.sha(p) for p in sorted(target.iterdir())}}
        (target/"manifest.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n")
        target.rename(destination)
    return manifest


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("id",choices=sorted(native.RECIPES));p.add_argument("source",type=Path);p.add_argument("destination",type=Path)
    p.add_argument("--origin",required=True);p.add_argument("--rights",required=True)
    p.add_argument("--swatch-m",type=float,default=.4);p.add_argument("--confirm-original",action="store_true",required=True)
    a=p.parse_args()
    m=prepare(a.id,a.source,a.destination,a.origin,a.rights,a.swatch_m)
    print("Offline 4K candidate; seam gate:",m["provisional_seam_gate"])
    raise SystemExit(int(not m["provisional_seam_gate"]))
