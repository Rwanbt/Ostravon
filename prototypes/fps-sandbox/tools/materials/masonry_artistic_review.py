#!/usr/bin/env python3
"""Albedo-only artistic masonry review; original pixels and PBR geometry remain immutable."""
import argparse
import json
from pathlib import Path
import shutil

import numpy as np
from PIL import Image

from audit_family_rgb_batch import ROOT, inspect_candidate, read_manifest, sha, safe_path, require
from prepare_generated_plaster import linear, srgb, quantize, wrap_blur
from prepare_native_4k import seam_metrics_bounded
from prepare_generated_pavers import passes
from structured_relief import SPECS
from structured_pavers import layout


PROJECT = Path(__file__).resolve().parents[2]
PARENTS = {
    "brick_red": ("reliefmicro_d856c3bc6caa","d856c3bc6caad4b04e93c7b35955c99634b150a53c1974d8de65f48822c9981d"),
    "cobble_stone": ("reliefmicro_1440663d9a35","1440663d9a35076d16d70f3b698cd602597ade4db28d7d551eb9c7418dbae96e"),
    "plaster_aged": ("generated_539e0518ac8d","37b2cde3746754621efd3e8125e63a34f9edf94707c324e12419f814b4070b8a"),
}
POLICIES = {
    "brick_red": {"desaturation":.28,"gain_limit":.065},
    "cobble_stone": {"desaturation":0.,"gain_limit":.075},
    "plaster_aged": {"broad_contrast":.18,"gain_limit":.035},
}
LUMA = np.array([.2126,.7152,.0722],dtype=np.float32)
RUNTIME = ("albedo.png","normal.png","orm.png","depth.png")


def element_ids(mid, size):
    """Same unwarped periodic cell IDs as structured_relief.geometry."""
    cols,rows,*_ = SPECS[mid]
    axis = (np.arange(size,dtype=np.float64)+.5)/size
    u,v = np.meshgrid(axis,axis)
    if mid=="cobble_stone":
        _,_,row,col = layout(u,v)
    else:
        row = np.floor(v*rows).astype(np.int32)
        col = np.floor(u*cols+(row%2)*.5).astype(np.int32)
        row,col = row%rows,col%cols
    return row*cols+col


def refine(mid, maps):
    """Return independent map arrays; only albedo can change, no file access."""
    require(mid in POLICIES,"Unsupported material")
    a = maps.get("albedo.png")
    require(isinstance(a,np.ndarray) and a.dtype==np.uint8 and a.ndim==3 and
            a.shape[2]==3 and a.shape[0]==a.shape[1] and 128<=a.shape[0]<=2048,
            "Expected square RGB8 albedo")
    size = a.shape[0]
    policy = POLICIES[mid]
    result = {k:v.copy() for k,v in maps.items()}
    rgb = linear(a.astype(np.float32)/255)
    luma = rgb @ LUMA
    if mid=="plaster_aged":
        # Reinforce existing aging variation only; no new stain pattern.
        radius = max(4,size//16)
        broad = wrap_blur(wrap_blur(luma,radius),radius)
        target = float(np.mean(broad,dtype=np.float64))
        gain = 1+np.clip(policy["broad_contrast"]*(broad-target)/max(target,.025),
                         -policy["gain_limit"],policy["gain_limit"])
        rgb *= gain[:,:,None]
        result["albedo.png"] = quantize(srgb(rgb))
        return result
    mask = maps.get("mask.png")
    require(isinstance(mask,np.ndarray) and mask.dtype==np.uint8 and
            mask.shape==(size,size),"Expected parent geometry mask")
    ids = element_ids(mid,size)
    cols,rows,*_ = SPECS[mid]
    rng = np.random.default_rng(SPECS[mid][-1]+431)
    offsets = rng.uniform(-1,1,rows*cols).astype(np.float32)
    # Protect mortar and transition; full correction only on solid faces.
    weight = np.clip((mask.astype(np.float32)-127.5)/127.5,0,1)
    weight = weight*weight*(3-2*weight)
    if mid=="cobble_stone":
        # Reinforce existing element tones instead of accidentally cancelling
        # them with uncorrelated random variation.
        n = rows*cols
        counts = np.bincount(ids.ravel(),weights=weight.ravel(),minlength=n)
        means = np.bincount(ids.ravel(),weights=(luma*weight).ravel(),minlength=n)/np.maximum(counts,1e-8)
        active = counts>0
        centered = np.zeros(n,dtype=np.float32)
        if np.any(active):
            centered[active] = means[active]-means[active].mean()
            centered /= max(float(np.max(np.abs(centered))),1e-8)
        offsets = .7*centered+.3*offsets
    offsets -= offsets.mean()
    offsets /= max(1.,float(np.max(np.abs(offsets))))
    changed = rgb + policy["desaturation"]*(luma[:,:,None]-rgb)
    changed *= (1+policy["gain_limit"]*offsets[ids])[:,:,None]
    result["albedo.png"] = quantize(srgb(rgb+(changed-rgb)*weight[:,:,None]))
    result["albedo.png"][mask<=127] = a[mask<=127]
    return result


def parent_record(root,mid):
    revision,expected = PARENTS[mid]
    folder = root/"candidates"/mid/revision
    record = inspect_candidate(folder,"legacy",mid)
    m,digest = read_manifest(folder/"manifest.json")
    require(digest==expected==record["manifest_sha256"],"Parent manifest digest mismatch")
    return folder,m,digest


def measure(mid,a,b,mask=None):
    face = mask>127 if mask is not None else np.ones(a.shape[:2],dtype=bool)
    before,after = a[face].astype(np.float32),b[face].astype(np.float32)
    diff = np.abs(after-before)
    result = {"mean_rgb_before":before.mean(0).tolist(),"mean_rgb_after":after.mean(0).tolist(),
              "mean_channel_spread_before":float(np.ptp(before,axis=1).mean()),
              "mean_channel_spread_after":float(np.ptp(after,axis=1).mean()),
              "mean_absolute_change_8bit":float(diff.mean()),"max_absolute_change_8bit":float(diff.max())}
    if mask is not None:
        ids = element_ids(mid,a.shape[0])[face]
        counts = np.bincount(ids)
        means = []
        for pixels in (before,after):
            means.append(np.bincount(ids,weights=pixels @ LUMA)/np.maximum(counts,1))
        result["element_mean_luma_std_before"] = float(means[0][counts>0].std())
        result["element_mean_luma_std_after"] = float(means[1][counts>0].std())
    return result


def build_one(root,output,mid):
    folder,m,digest = parent_record(root,mid)
    maps = {}
    for key in ("albedo.png","mask.png"):
        if key in m["files"]:
            with Image.open(safe_path(folder/key)) as im:
                maps[key] = np.asarray(im).copy()
    size = m.get("size",m.get("runtime_size"))
    require(list(maps["albedo.png"].shape[:2])==size,"Parent raster dimensions mismatch")
    result = refine(mid,maps)
    albedo = result["albedo.png"]
    before = seam_metrics_bounded(maps["albedo.png"])
    after = seam_metrics_bounded(albedo)
    require(passes({"albedo.png":after}),"Derived albedo failed seam gate: "+mid)
    dest = output/mid
    dest.mkdir()
    for key in m["files"]:
        if key=="albedo.png":
            Image.fromarray(albedo).save(dest/key)
        else:
            shutil.copyfile(safe_path(folder/key),dest/key)
            require(sha(dest/key)==m["files"][key],"Parent map changed: "+key)
    files = {key:sha(dest/key) for key in sorted(m["files"])}
    require(sha(folder/"manifest.json")==digest,"Parent manifest changed")
    require(files["original.png"]==m["source_sha256"],"Original changed")
    report = {"schema_version":1,"contract":"masonry-artistic-review-v1","status":"isolated_review_only",
              "id":mid,"parent_revision":folder.name,"parent_manifest_sha256":digest,
              "source_sha256":m["source_sha256"],"origin_declared":m["origin_declared"],
              "rights_declared":m["rights_declared"],"size":size,"tile_meters":m["tile_meters"],
              "relief_m":m["relief_m"],"parent_files":m["files"],"files":files,
              "derived_maps":["albedo.png"],"preserved_maps":sorted(set(files)-{"albedo.png"}),
              "policy":POLICIES[mid],"recipe_sha256":sha(Path(__file__)),
              "metrics_before":before,"metrics_after":after,"provisional_seam_gate":True,
              "comparison":measure(mid,maps["albedo.png"],albedo,maps.get("mask.png")),
              "qualification":"Bounded artistic albedo variant; parent original and geometry preserved; not measured PBR or visual qualification"}
    (dest/"manifest.json").write_text(json.dumps(report,indent=2,sort_keys=True,allow_nan=False)+"\n")
    return report


def build(output,root=ROOT,project=PROJECT):
    output = Path(output).absolute()
    base = Path(project).absolute()/".godot"
    safe_path(base,directory=True)
    require(output!=base and output.is_relative_to(base) and ".." not in output.parts,
            "Output must be an isolated .godot descendant")
    require(not output.exists() and not output.is_symlink() and
            not any(p.is_symlink() for p in output.parents),"Unsafe or existing output")
    output.parent.mkdir(parents=True,exist_ok=True)
    output.mkdir()
    try:
        rows = [build_one(Path(root).absolute(),output,mid) for mid in PARENTS]
        (output/"review_manifest.json").write_text(json.dumps(rows,indent=2,sort_keys=True,allow_nan=False)+"\n")
    except Exception:
        shutil.rmtree(output)
        raise
    return rows


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out",required=True,type=Path)
    args = parser.parse_args()
    for row in build(args.out):
        print(json.dumps({"id":row["id"],"parent":row["parent_revision"],
                          "albedo_sha256":row["files"]["albedo.png"],"comparison":row["comparison"]}))
