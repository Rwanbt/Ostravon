#!/usr/bin/env python3
"""Add a local export-only resource probe to an already isolated review project."""
import argparse
import json
from pathlib import Path
import shutil
from audit_family_rgb_batch import safe_path, sha, require

PROJECT=Path(__file__).resolve().parents[2]

def prepare(root):
    root=Path(root).absolute()
    require(root.is_relative_to(PROJECT/".godot"/"material-compressed-review") and ".." not in root.parts,"Isolated review project required")
    safe_path(root,directory=True)
    source=root/"review_manifest.json"
    manifest=json.loads(safe_path(source,max_bytes=262144).read_text())
    require(manifest["contract"]=="compressed-review-project-v1" and len(manifest["materials"])==18,"Complete material selection required")
    materials=[]
    for row in manifest["materials"]:
        for map in row["maps"].values():
            require(sha(root/map["path"])==map["sha256"],"Source changed")
            for path in map["expected_import_files"]:
                safe_path(root/path.removeprefix("res://"))
        materials.append({"id":row["id"],"size":row["runtime_size"][0]})
    require(len({m["id"] for m in materials})==18,"Duplicate material")
    files={
        "runtime_selection.json":json.dumps({"contract":"material-export-pack-review-v1","selection_sha256":sha(source),"materials":materials},indent=2)+"\n",
        "pack_probe.gd":(PROJECT/"tests/material_export_pack_probe.gd").read_text(),
        "pack_probe.tscn":'[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://pack_probe.gd" id="1"]\n\n[node name="PackProbe" type="Node"]\nscript = ExtResource("1")\n',
        "export_presets.cfg":'''[preset.0]
name="Linux review"
platform="Linux"
runnable=true
export_filter="all_resources"
include_filter="runtime_selection.json"
exclude_filter="review_manifest.json, *.log, mixed_*, review_probe.gd, runtime_report.json, *.pck"
export_path=""
script_export_mode=2

[preset.0.options]
binary_format/architecture="x86_64"
'''}
    config=root/"project.godot"
    text=safe_path(config,max_bytes=65536).read_text()
    require("run/main_scene" not in text and all(not (root/name).exists() and not (root/name).is_symlink() for name in files),"Probe already exists")
    for name,value in files.items():
        with (root/name).open("x") as f:f.write(value)
    config.write_text(text.replace("[application]","[application]\nrun/main_scene=\"res://pack_probe.tscn\""))
    return {"selection_sha256":sha(source),"materials":len(materials)}

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("project",type=Path)
    print(json.dumps(prepare(p.parse_args().project)))
