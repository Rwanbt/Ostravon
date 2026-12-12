#!/usr/bin/env python3
"""Original RGB swatch on diversified analytic relief; review only.

The five data maps are reproduced from the relief study, not inferred from
colour. The original source is kept byte-exact and joints are untouched.
"""
import argparse
import json
from pathlib import Path
import shutil
import tempfile

import numpy as np
from PIL import Image, __version__ as PIL_VERSION

import build_structured_relief as relief
import prepare_native_structured as native
from original_recipes import srgb_to_linear, linear_to_srgb
from original_pbr import quantize
from prepare_native_4k import seam_metrics_bounded

CONTRACT = "structured-relief-rgb-v1"
TOOLS = (*relief.TOOLS, "prepare_relief_source.py", "prepare_native_structured.py",
         "prepare_generated_bricks.py", "prepare_generated_pavers.py")


def compose(mid, swatch, maps, extent, rows=64):
    size = maps["mask.png"].shape[0]
    if mid not in relief.SPECS or not native.valid_extent(extent) or not 1 <= rows <= 128:
        raise ValueError("Invalid source recipe")
    if swatch.ndim != 3 or swatch.shape[0] != swatch.shape[1] or swatch.shape[2] != 3 or not np.isfinite(swatch).all() or swatch.min() < 0 or swatch.max() > 1:
        raise ValueError("Invalid source pixels")
    if swatch.shape[0] / extent < size / relief.TILE_M:
        raise ValueError("Insufficient source density")
    target = min(swatch.shape[0], max(256, round(size * extent / relief.TILE_M)))
    tex = srgb_to_linear(np.asarray(Image.fromarray(quantize(swatch)).resize(
        (target, target), Image.Resampling.LANCZOS), dtype=np.float32) / 255)
    axis = (np.arange(size, dtype=np.float64) + .5) / size
    result = maps["albedo.png"].copy()
    for start in range(0, size, rows):
        end = min(start + rows, size)
        u, v = np.meshgrid(axis, axis[start:end])
        # New relief uses the unwarped grid, unlike canonical cobble_v2.
        sampled = native.sample_source(tex, u, v, {9: .5, 4: .5}, mid, extent)
        base = maps["albedo.png"][start:end]
        mask = maps["mask.png"][start:end].astype(np.float32) / 255
        # Preserve the original antialias/joint edge; full source on solid face.
        weight = np.clip((mask - .5) * 2, 0, 1)[..., None]
        blend = quantize(linear_to_srgb(srgb_to_linear(base.astype(np.float32) / 255) * (1-weight) + sampled*weight))
        blend[mask <= .5] = base[mask <= .5]
        result[start:end] = blend
    return result


def _compute(mid, source, size, extent, origin, rights):
    if mid not in relief.SPECS or size not in (1024, 2048) or not native.valid_extent(extent):
        raise ValueError("Invalid relief RGB identity")
    if any(not isinstance(x, str) or not 0 < len(x.strip()) <= 1024 for x in (origin, rights)):
        raise ValueError("Missing or oversized provenance")
    source_hash = relief.sha(source)
    swatch = native.read_source(source)
    maps = relief.compute(mid, size)
    base = relief.manifest(mid, size, maps)
    if not base["provisional_seam_gate"]:
        raise ValueError("Underlying relief study failed seam gate")
    maps["albedo.png"] = compose(mid, swatch, maps, extent)
    m = {**base, "contract": CONTRACT, "qualification": "original RGB with procedural relief; not measured PBR or qualified realism",
         "source_sha256": source_hash, "source_size": list(swatch.shape[:2]),
         "origin_declared": origin, "rights_declared": rights, "swatch_extent_m": extent,
         "tool_hashes": {name: relief.sha(Path(__file__).with_name(name)) for name in TOOLS}}
    m["metrics"]["albedo.png"] = seam_metrics_bounded(maps["albedo.png"])
    m["provisional_seam_gate"] = relief.passes(m["metrics"])
    if not m["provisional_seam_gate"]:
        raise ValueError("Source relief seam gate failed")
    if relief.sha(source) != source_hash:
        raise ValueError("Source changed during preparation")
    return maps, m


def prepare(mid, source, dest, origin, rights, extent=.4, size=1024):
    source, dest = Path(source), Path(dest)
    if dest.exists() or dest.is_symlink():
        raise ValueError("Destination must be new")
    maps, m = _compute(mid, source, size, extent, origin, rights)
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        target = Path(tmp)/"candidate"
        target.mkdir()
        shutil.copyfile(source, target/"original.png")
        if relief.sha(target/"original.png") != m["source_sha256"]:
            raise ValueError("Original changed during copy")
        for name, a in maps.items():
            Image.fromarray(a).save(target/name)
        m["files"] = {p.name: relief.sha(p) for p in sorted(target.iterdir())}
        (target/"manifest.json").write_text(json.dumps(m, indent=2, sort_keys=True)+"\n")
        if dest.exists():
            raise ValueError("Destination appeared during preparation")
        target.rename(dest)
    return m


def validate(folder):
    folder = Path(folder)
    path = folder/"manifest.json"
    if folder.is_symlink() or path.is_symlink() or path.stat().st_size > 65536:
        raise ValueError("Invalid manifest")
    m = json.loads(path.read_text())
    if not isinstance(m,dict) or m.get("contract") != CONTRACT or not isinstance(m.get("id"),str) or m.get("size") not in ([1024,1024],[2048,2048]):
        raise ValueError("Invalid identity")
    names = {"original.png", "albedo.png", "normal.png", "orm.png", "depth.png", "height16.png", "mask.png"}
    if not isinstance(m.get("files"),dict) or set(m["files"]) != names or {p.name for p in folder.iterdir()} != names|{"manifest.json"}:
        raise ValueError("Unexpected files")
    for name in names:
        p = folder/name
        if p.is_symlink() or not p.is_file() or p.stat().st_size > 64*1024*1024 or relief.sha(p) != m["files"][name]:
            raise ValueError("Map hash mismatch: "+name)
    maps, actual = _compute(m["id"], folder/"original.png", m["size"][0], m.get("swatch_extent_m"),
                            m.get("origin_declared"), m.get("rights_declared"))
    if any(m.get(k) != v for k,v in actual.items()):
        raise ValueError("Recipe or provenance mismatch")
    for name,a in maps.items():
        with Image.open(folder/name) as im:
            if im.size != tuple(m["size"]) or not np.array_equal(np.asarray(im),a):
                raise ValueError("Map reproduction mismatch: "+name)
    return m


def stage(folder, review_root=None):
    folder = Path(folder)
    m = validate(folder)
    root = Path(review_root) if review_root is not None else relief.ROOT/"source/candidates"
    dest = root/m["id"]/("reliefrgb_"+relief.sha(folder/"manifest.json")[:12])
    if root.is_symlink() or dest.parent.is_symlink() or dest.is_symlink() or dest.exists():
        raise ValueError("Unsafe or existing revision")
    dest.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        target = Path(tmp)/"candidate"
        shutil.copytree(folder,target)
        validate(target)
        if dest.exists():
            raise ValueError("Destination appeared during staging")
        target.rename(dest)
    return dest


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="action",required=True)
    b = sub.add_parser("prepare")
    b.add_argument("id",choices=sorted(relief.SPECS)); b.add_argument("source",type=Path); b.add_argument("destination",type=Path)
    b.add_argument("--origin",required=True); b.add_argument("--rights",required=True)
    b.add_argument("--swatch-m",type=float,default=.4); b.add_argument("--size",type=int,choices=(1024,2048),default=1024)
    b.add_argument("--confirm-original",action="store_true",required=True)
    for action in ("validate","stage"):
        sub.add_parser(action).add_argument("candidate",type=Path)
    a = p.parse_args()
    if a.action == "stage":
        print(stage(a.candidate))
    else:
        m = prepare(a.id,a.source,a.destination,a.origin,a.rights,a.swatch_m,a.size) if a.action=="prepare" else validate(a.candidate)
        print(m["id"],m["size"],"seam gate",m["provisional_seam_gate"])
