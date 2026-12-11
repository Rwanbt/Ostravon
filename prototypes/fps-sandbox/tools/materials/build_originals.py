#!/usr/bin/env python3
"""Build original CPU pilots and verify immutable output provenance, offline."""
import argparse
import hashlib
import json
from pathlib import Path
import tempfile
import shutil
import numpy as np
from PIL import Image, __version__ as PIL_VERSION
from original_recipes import generate, RECIPE_VERSION, RECIPES
from original_pbr import quantize, normal_from_height, seam_metrics

ROOT=Path(__file__).resolve().parents[2]
ASSETS=ROOT/"assets/materials"
PILOTS={"brick_red":17321,"cobble_stone":28719,"plaster_aged":39107}
SIZE=1024
TOOLS=("original_recipes.py","original_pbr.py","build_originals.py")


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def save(path,array,bits=8):
    Image.fromarray(quantize(array,bits)).save(path,compress_level=6)


def resource(entry):
    base=f"res://assets/materials/library/{entry['id']}"
    scale=1/entry["tile_meters"]
    # UV remains explicit for structured patterns. World triplanar is organic only.
    tri="true" if entry["pattern"]=="organic" else "false"
    return f'''[gd_resource type="ORMMaterial3D" load_steps=4 format=3]

[ext_resource type="Texture2D" path="{base}/albedo.png" id="1"]
[ext_resource type="Texture2D" path="{base}/normal.png" id="2"]
[ext_resource type="Texture2D" path="{base}/orm.png" id="3"]

[resource]
resource_name = "{entry['id']}"
albedo_texture = ExtResource("1")
orm_texture = ExtResource("3")
roughness = 1.0
metallic = 1.0
ao_enabled = true
normal_enabled = true
normal_texture = ExtResource("2")
uv1_scale = Vector3({scale:.8f}, {scale:.8f}, {scale:.8f})
uv1_triplanar = {tri}
uv1_world_triplanar = {tri}
'''


def build(entry,source,runtime):
    key=entry["id"]
    seed=PILOTS[key]
    revision=int(entry["recipe"].rsplit("_v",1)[1])
    recipe_tools=TOOLS+("structured_pavers.py",) if entry["recipe"]=="cobble_v2" else TOOLS
    maps=generate(entry["recipe"],SIZE,seed)
    for name,value in maps.items():
        save(source/(name+(".png" if name!="height" else "16.png")),value,16 if name=="height" else 8)
    # Derive from the preserved 16-bit source, not a higher-precision hidden height.
    h=np.asarray(Image.open(source/"height16.png"),dtype=np.float32)/65535
    normal=normal_from_height(h,[entry["tile_meters"]]*2,entry["relief_m"])
    orm=np.stack([maps["ao"],maps["roughness"],maps["metallic"]],axis=-1)
    shutil.copyfile(source/"albedo.png",runtime/"albedo.png")
    save(runtime/"normal.png",normal*.5+.5)
    save(runtime/"orm.png",orm)
    # Godot depth convention is 0 at top / 1 deep; not enabled on the native master.
    save(runtime/"depth.png",1-h)
    (runtime/"material.tres").write_text(resource(entry),encoding="utf-8")
    metrics={name:seam_metrics(np.asarray(Image.open(runtime/name),dtype=np.float32)/255)
        for name in ("albedo.png","normal.png","orm.png","depth.png")}
    manifest={"schema_version":1,"id":key,"revision":revision,"origin":"ostravon_procedural",
        "qualification":"candidate","source_license":"project-authored; distribution license pending maintainer review",
        "recipe":entry["recipe"],"recipe_version":revision,"seed":seed,
        "resolution":[SIZE,SIZE],"tile_meters":[entry["tile_meters"]]*2,
        "relief_m":entry["relief_m"],"pattern":entry["pattern"],
        "normal_convention":"OpenGL +Y; image v down, tangent Y up",
        "height_convention":"0 low, 1 high; depth runtime inverted and quantized to 8 bits",
        "tool_versions":{"numpy":np.__version__,"pillow":PIL_VERSION},
        "recipe_hashes":{name:sha(Path(__file__).with_name(name)) for name in recipe_tools},
        "source_files":{p.name:sha(p) for p in sorted(source.iterdir())},
        "runtime_files":{p.name:sha(p) for p in sorted(runtime.iterdir())},
        "seam_metrics":metrics}
    if entry["recipe"]=="cobble_v2":
        from structured_pavers import COLUMNS,ROWS,PITCH
        manifest["layout"]={"kind":"running_bond","columns":COLUMNS,"rows":ROWS,
            "pitch_m":PITCH,"stagger_fraction":0.5,"phase_cells":[0.25,0.5],
            "origin":"continuous periodic coordinates; phase offsets in cell units"}
    (source/"manifest.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n",encoding="utf-8")


def verify(entry):
    key=entry["id"]; source=ASSETS/"source"/key; runtime=ASSETS/"library"/key
    m=json.loads((source/"manifest.json").read_text())
    if (m["id"],m["origin"],m["recipe"],m["seed"],m["pattern"],m["tile_meters"],m["relief_m"]) != (key,"ostravon_procedural",entry["recipe"],PILOTS[key],entry["pattern"],[entry["tile_meters"]]*2,entry["relief_m"]):
        raise ValueError(f"{key}: manifest/catalog mismatch")
    revision=int(entry["recipe"].rsplit("_v",1)[1])
    if m["revision"]!=revision or m["recipe_version"]!=revision:
        raise ValueError(f"{key}: revision mismatch")
    for folder,files in ((source,m["source_files"]),(runtime,m["runtime_files"])):
        for name,expected in files.items():
            if Path(name).name!=name or sha(folder/name)!=expected:
                raise ValueError(f"{key}: hash mismatch {name}")
    if set(m["source_files"])!={"albedo.png","height16.png","roughness.png","ao.png","metallic.png","mask.png"} or set(m["runtime_files"])!={"albedo.png","normal.png","orm.png","depth.png","material.tres"}:
        raise ValueError(f"{key}: map set mismatch")
    if (runtime/"material.tres").read_text()!=resource(entry):
        raise ValueError(f"{key}: resource drift")
    for name in ("albedo.png","normal.png","orm.png","depth.png"):
        with Image.open(runtime/name) as image:
            if image.size!=(SIZE,SIZE):
                raise ValueError(f"{key}: wrong dimensions")
    print(f"PASS {key}: original maps and provenance",flush=True)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--generate",action="store_true",help="Generate only absent pilots, never overwrite a master")
    parser.add_argument("--reproduce",action="store_true",help="Rebuild in temporary directory and compare hashes")
    args=parser.parse_args()
    catalog=json.loads((ASSETS/"catalog.json").read_text())
    entries=[e for e in catalog["materials"] if e["visual_kind"]=="original" and e["id"] in PILOTS]
    if catalog["schema_version"]!=2 or set(e["id"] for e in entries)!=set(PILOTS):
        raise ValueError("Unexpected pilot catalog")
    for entry in entries:
        key=entry["id"]
        if entry["recipe"] not in RECIPES:
            raise ValueError("Unknown recipe")
        source=ASSETS/"source"/key; runtime=ASSETS/"library"/key
        if args.generate and not source.exists() and not runtime.exists():
            with tempfile.TemporaryDirectory(dir=ASSETS) as temp:
                s=Path(temp)/"source"; r=Path(temp)/"runtime"; s.mkdir();r.mkdir()
                build(entry,s,r)
                source.parent.mkdir(parents=True,exist_ok=True)
                runtime.parent.mkdir(parents=True,exist_ok=True)
                s.rename(source);r.rename(runtime)
        verify(entry)
        if args.reproduce:
            with tempfile.TemporaryDirectory() as temp:
                s=Path(temp)/"source";r=Path(temp)/"runtime";s.mkdir();r.mkdir()
                build(entry,s,r)
                previous=json.loads((source/"manifest.json").read_text())
                rebuilt=json.loads((s/"manifest.json").read_text())
                if any(previous[k]!=rebuilt[k] for k in ("source_files","runtime_files")):
                    raise ValueError(f"{key}: non-reproducible output")
                print(f"PASS {key}: reproduced bit-for-bit",flush=True)


if __name__=="__main__":
    main()
