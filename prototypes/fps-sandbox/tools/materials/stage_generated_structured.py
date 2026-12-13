#!/usr/bin/env python3
"""Verify structured candidates against their immutable canonical geometry."""
import argparse
import json
from pathlib import Path
import tempfile
import shutil
import numpy as np
from PIL import Image
import prepare_generated_pavers as pavers
import prepare_generated_bricks as bricks
from original_pbr import seam_metrics

RECIPES = {"brick_red": bricks, "cobble_stone": pavers}
MAPS = {"albedo.png", *pavers.BASE_MAPS, *pavers.BASE_SOURCE}
ORIGINALS = {"original.png","original.jpg","original.jpeg","original.webp"}


def validate(folder, root=pavers.ROOT):
    folder=Path(folder)
    path=folder/"manifest.json"
    if not path.is_file() or path.is_symlink() or path.stat().st_size>262144:
        raise ValueError("Invalid manifest")
    m=json.loads(path.read_text())
    recipe=RECIPES.get(m.get("id"))
    if recipe is None or m.get("schema_version")!=1 or m.get("status")!="candidate" or m.get("pattern")!="structured":
        raise ValueError("Unknown structured candidate")
    source,runtime,base=recipe.base_contract(root)
    if (m.get("recipe_sha256")!=pavers.sha(Path(recipe.__file__)) or
        m.get("base_manifest_sha256")!=pavers.sha(source/"manifest.json") or
        m.get("base_recipe")!=base["recipe"] or m.get("runtime_size")!=[1024,1024] or
        m.get("tile_meters")!=base["tile_meters"] or m.get("relief_m")!=base["relief_m"]):
        raise ValueError("Recipe or canonical geometry mismatch")
    if any(not isinstance(m.get(k),str) or not m[k].strip() for k in ("origin_declared","rights_declared")):
        raise ValueError("Missing provenance")
    files=m.get("files",{})
    originals=set(files)-MAPS
    if not MAPS<=set(files) or len(originals)!=1 or not originals<=ORIGINALS:
        raise ValueError("Invalid file list")
    if {p.name for p in folder.iterdir()}!=set(files)|{"manifest.json"}:
        raise ValueError("Unexpected folder contents")
    for name,digest in files.items():
        p=folder/name
        if not p.is_file() or p.is_symlink() or p.stat().st_size>64*1024*1024 or pavers.sha(p)!=digest:
            raise ValueError("File integrity mismatch: "+name)
    original=next(iter(originals))
    if files[original]!=m.get("source_sha256"):
        raise ValueError("Original hash mismatch")
    swatch=recipe.read_rgb(folder/original)
    for name in pavers.BASE_MAPS+pavers.BASE_SOURCE:
        expected=pavers.sha((source if name in pavers.BASE_SOURCE else runtime)/name)
        if files[name]!=expected or m.get("base_files",{}).get(name)!=expected:
            raise ValueError("Canonical geometry changed: "+name)
    with Image.open(source/"mask.png") as im:
        mask=np.asarray(im,dtype=np.float32)/255
    with Image.open(runtime/"albedo.png") as im:
        base_rgb=np.asarray(im,dtype=np.float32)/255
    with Image.open(folder/"albedo.png") as im:
        if im.mode!="RGB" or im.size!=(1024,1024):
            raise ValueError("Invalid albedo")
        actual=np.asarray(im)
    if m.get("seed")!=recipe.SEED or not np.array_equal(actual,recipe.compose(swatch,base_rgb,mask,m.get("swatch_extent_m",0))):
        raise ValueError("Albedo does not reproduce from declared source")
    metrics={}
    for name in ("albedo.png",)+pavers.BASE_MAPS:
        with Image.open(folder/name) as im: metrics[name]=seam_metrics(np.asarray(im,dtype=np.float32)/255)
    if not pavers.passes(metrics) or m.get("provisional_seam_gate") is not True:
        raise ValueError("Seam gate failed")
    return m


def stage(folder, root=pavers.ROOT):
    m=validate(folder,root)
    dest=root/"source/candidates"/m["id"]/("generated_"+m["source_sha256"][:12])
    if dest.exists():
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
    p.add_argument("candidate",type=Path);p.add_argument("--stage",action="store_true")
    a=p.parse_args()
    print(stage(a.candidate) if a.stage else validate(a.candidate)["id"]+" verified; not promoted")
