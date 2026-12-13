"""Prepare an isolated local game runtime material review, never a release.

Copy current bytes of tracked game resources, plus the explicitly approved
probe and optional new review scripts. No Git checkout, source assets,
authoring textures, model weights, secrets, cache, export or engine invocation.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess

from audit_family_rgb_batch import require, safe_path, sha
from prepare_runtime_material_library import (
    PROJECT, LIBRARY, MAPS, MANIFEST, CONTRACT, SELECTION_SHA,
    _isolated, material_text, settings,
)
from stage_compressed_review import ALL_FAMILY, sidecar

RUNTIME_SHA = "17b9f3a6518a4a67cf63ad53ce2f591cbdc6934c1696c9283360e6a94d7212fc"
PROBE = "tests/material_runtime_game_export_probe.gd"
REVIEW_LOADER = "labs/arena_lab/arena_runtime_materials.gd"
FEATURE = "material_runtime_review"
ROOT_FILES = {"project.godot", "default_bus_layout.tres", "icon.svg", "icon.svg.import"}
GAME_DIRS = {"assets", "labs", "network", "player", "systems", "ui", "world"}
SUFFIXES = {".gd", ".uid", ".tscn", ".tres", ".gdshader", ".gdshaderinc",
            ".png", ".jpg", ".jpeg", ".svg", ".ogg", ".wav", ".glb", ".fbx",
            ".ttf", ".import", ".json", ".txt", ".bin"}
MAX_FILE = 256*1024*1024
MAX_TOTAL = 2*1024*1024*1024
MAX_FILES = 4000
SCENE = """[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://runtime_game_probe.gd" id="1"]

[node name="RuntimeGameReview" type="Node"]
script = ExtResource("1")
"""


def relative(name):
    require(isinstance(name,str) and 0<len(name)<=512 and "\\" not in name
            and all(re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_. -]{0,150}",part)
                    and part not in (".","..") for part in name.split("/")),
            "Unsafe resource path")
    path=PurePosixPath(name)
    require(path.as_posix()==name,"Noncanonical resource path")
    return path


def allowed(name):
    if name in ROOT_FILES:
        return True
    # Git contains ignored authoring and reference resources. Do not copy
    # even tracked content in those folders or in any source/secret tree.
    if name.startswith(("assets/materials/source/","assets/materials/references/",
                        LIBRARY+"/")):
        return False
    parts=name.split("/")
    if parts[0] not in GAME_DIRS or len(parts)<2:
        return False
    if any(part.startswith(".") or re.search(
            r"(?:^|[_-])(?:secrets?|credentials?|keystore|private|authoring)(?:[_.-]|$)",
            part,re.I) for part in parts):
        return False
    path=PurePosixPath(name)
    if path.suffix==".bin":
        return name=="assets/characters/human/hair/hair_roots.bin"
    if path.suffix==".md":
        return path.name=="CREDITS.md" and parts[0]=="assets"
    return path.suffix.lower() in SUFFIXES


def tracked(project):
    raw=subprocess.run(["git","ls-files","-z","--","."],cwd=project,
                       check=True,stdout=subprocess.PIPE,timeout=30).stdout
    require(len(raw)<=4*1024*1024,"Tracked inventory too large")
    names=raw.decode("utf-8").split("\0")
    result=sorted({n for n in names if n and allowed(n)})
    require(set(ROOT_FILES)<=set(result) and len(result)<=MAX_FILES,"Incomplete game inventory")
    for name in result:
        relative(name)
    return result


def _sidecar_params(text):
    """Verify local imported sidecar params against canonical recipe."""
    require("[params]" in text,"Missing import parameters")
    result={}
    for line in text.split("[params]",1)[1].splitlines():
        if line.strip():
            key,sep,value=line.partition("=")
            require(sep and key not in result,"Malformed import parameters")
            result[key]=value
    return result


def _digest_text(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def library_inventory(source):
    path=safe_path(source/MANIFEST,max_bytes=512*1024)
    require(sha(path)==RUNTIME_SHA,"Runtime library manifest SHA mismatch")
    m=json.loads(path.read_bytes())
    require(m["contract"]==CONTRACT and m["schema_version"]==1
            and m["selection_sha256"]==SELECTION_SHA and m["material_count"]==18
            and m["runtime_map_count"]==72 and m["promotion_ready"] is False
            and m["desktop"] is True and m["mobile"] is False,"Unexpected runtime library")
    rows=m["materials"]
    require(len(rows)==18 and {r["id"] for r in rows}==set(ALL_FAMILY),"Incomplete runtime IDs")
    files={MANIFEST:RUNTIME_SHA}
    for r in rows:
        folder=f"{LIBRARY}/{r['id']}"
        name=folder+"/material.tres"
        require(r["material_path"]=="res://"+name and r["settings"]==settings(r),
                "Runtime material settings mismatch")
        require(r["material_sha256"]==_digest_text(material_text(r,settings(r)))
                and sha(source/name)==r["material_sha256"],"Runtime material hash mismatch")
        files[name]=r["material_sha256"]
        require(set(r["maps"])==set(MAPS),"Incomplete runtime maps")
        for key in MAPS:
            entry=r["maps"][key]
            rel=folder+"/"+key
            canonical,paths=sidecar(rel,False)
            require(entry["path"]=="res://"+rel and entry["sidecar"]=="res://"+rel+".import"
                    and entry["expected_import_files"]==paths
                    and entry["initial_sidecar_sha256"]==_digest_text(canonical)
                    and sha(source/rel)==entry["sha256"],"Runtime map identity mismatch")
            actual=safe_path(source/(rel+".import"),max_bytes=16384).read_text()
            require(_sidecar_params(actual)==_sidecar_params(canonical),"Runtime import settings mismatch")
            files[rel]=entry["sha256"]
    require(len(files)==91,"Unexpected runtime resource count")
    return m,files


def config_text(text,target):
    require(text.count("[application]")==1 and text.count("[rendering]")==1,
            "Unexpected game project configuration")
    text,n=re.subn(r'^run/main_scene=.*$','run/main_scene="res://runtime_game_probe.tscn"',
                   text,flags=re.M)
    require(n==1,"Missing or duplicate game main scene")
    text,n=re.subn(r'^config/name=.*$','config/name="Ostravon Local Material Game Review"',
                   text,flags=re.M)
    require(n==1,"Missing game project name")
    # Keep review user:// data separate from normal game saves/preferences.
    require("config/use_custom_user_dir" not in text and "config/custom_user_dir_name" not in text,
            "Existing custom user directory requires manual review")
    text=text.replace("[application]","[application]\nconfig/use_custom_user_dir=true\n"
                      'config/custom_user_dir_name="Ostravon-MaterialGameReview"')
    keys={"renderer/rendering_method","renderer/rendering_method.mobile",
          "textures/vram_compression/import_s3tc_bptc","textures/vram_compression/import_etc2_astc"}
    text="\n".join(line for line in text.splitlines()
                   if line.partition("=")[0].strip() not in keys)+"\n"
    mobile=target=="android"
    if mobile:
        text=text.replace('"Forward Plus"','"Mobile"')
    render='renderer/rendering_method="'+("mobile" if mobile else "forward_plus")+'"\n'
    if mobile:
        render+='renderer/rendering_method.mobile="mobile"\n'
    render+="textures/vram_compression/import_s3tc_bptc=true\n"
    render+="textures/vram_compression/import_etc2_astc="+str(mobile).lower()+"\n"
    return text.replace("[rendering]","[rendering]\n"+render)


def preset_text(target,extra_json=()):
    require(target in ("linux","android"),"Unknown target")
    require(all(relative(p).suffix==".json" for p in extra_json),"Only explicit JSON includes")
    # Godot non-resource JSON/binary files needed at runtime are explicitly
    # included; reports and the preparation inventory are not export inputs.
    includes=", ".join(["runtime_manifest.json","assets/**/*.json","systems/**/*.json",
                        "assets/characters/human/hair/hair_roots.bin",*extra_json])
    name="Linux local runtime review" if target=="linux" else "Android local runtime review"
    text=f'''[preset.0]
name="{name}"
platform="{"Linux" if target=="linux" else "Android"}"
runnable=true
custom_features="{FEATURE}"
export_filter="all_resources"
include_filter="{includes}"
exclude_filter="game_runtime_review_plan.json, *.log, *.md, *.apk, *.idsig, *.pck"
export_path=""
script_export_mode=2

[preset.0.options]
'''
    if target=="linux":
        return text+'binary_format/architecture="x86_64"\n'
    return text+'''gradle_build/use_gradle_build=false
architectures/arm64-v8a=true
architectures/armeabi-v7a=false
architectures/x86=false
architectures/x86_64=false
package/unique_name="org.ostravon.materialgameplayreview"
package/name="Ostravon Material Game Review"
package/signed=true
version/code=1
version/name="1.0"
'''


def _copy(src,dst,digest=None):
    src=safe_path(src,max_bytes=MAX_FILE)
    expected=sha(src,MAX_FILE) if digest is None else digest
    dst.parent.mkdir(parents=True,exist_ok=True)
    with src.open("rb") as f,dst.open("xb") as out:
        shutil.copyfileobj(f,out,1024*1024)
    require(sha(dst,MAX_FILE)==expected,"File changed during copy: "+dst.name)
    return expected


def _write(path,text):
    with path.open("x",encoding="utf-8",newline="\n") as f:
        f.write(text)
    return sha(path)


def prepare(source,output,target="linux",*,project=PROJECT,extra_scripts=()):
    require(target in ("linux","android"),"Explicit Linux or Android target required")
    project=Path(project).absolute()
    source,output=_isolated(source,project),_isolated(output,project)
    safe_path(source,directory=True)
    require(source!=output and not output.exists(),"Fresh output required")
    manifest,library=library_inventory(source)
    names=tracked(project)
    # Explicit opt-in only for an untracked new prime-owned game loader.
    for name in (REVIEW_LOADER,"labs/arena_lab/arena_metric_box_visual.gd",*extra_scripts):
        require(relative(name).suffix==".gd" and allowed(name)
                and name.startswith(("systems/materials/","labs/arena_lab/")),
                "Only explicit review loader scripts may be added")
        if name not in names:
            names.append(name)
        uid=name+".uid"
        if (project/uid).exists() or (project/uid).is_symlink():
            if uid not in names:
                names.append(uid)
    names=sorted(names)
    probe=safe_path(project/PROBE,max_bytes=1024*1024)
    source_config=safe_path(project/"project.godot",max_bytes=1024*1024)
    game_config=config_text(source_config.read_text(),target)
    total=sum(safe_path(project/name,max_bytes=MAX_FILE).stat().st_size for name in names)
    total+=sum(safe_path(source/name,max_bytes=MAX_FILE).stat().st_size for name in library)
    require(total<=MAX_TOTAL and len(names)+len(library)+100<=MAX_FILES,"Game review exceeds bounds")
    output.mkdir()
    try:
        hashes={}
        for name in names:
            if name!="project.godot":
                hashes[name]=_copy(project/name,output/name)
        hashes["project.godot"]=_write(output/"project.godot",game_config)
        for name,digest in sorted(library.items()):
            hashes[name]=_copy(source/name,output/name,digest)
        expected_imports=[]
        for r in manifest["materials"]:
            for key in MAPS:
                rel=f"{LIBRARY}/{r['id']}/{key}"
                config,paths=sidecar(rel,target=="android")
                hashes[rel+".import"]=_write(output/(rel+".import"),config)
                expected_imports.extend(paths)
        require(len(set(expected_imports))==len(expected_imports)==(126 if target=="android" else 72),
                "Unexpected target import count")
        hashes["runtime_game_probe.gd"]=_copy(probe,output/"runtime_game_probe.gd")
        hashes["runtime_game_probe.tscn"]=_write(output/"runtime_game_probe.tscn",SCENE)
        hashes["export_presets.cfg"]=_write(output/"export_presets.cfg",preset_text(target))
        require(sha(source/MANIFEST)==RUNTIME_SHA,"Runtime selection changed")
        report={"schema_version":1,"contract":"local-game-runtime-review-v1","target":target,
                "feature":FEATURE,"selection_sha256":SELECTION_SHA,"runtime_manifest_sha256":RUNTIME_SHA,
                "tracked_game_files":len(names),"materials":18,"runtime_maps":72,
                "expected_import_files":sorted(expected_imports),"files":dict(sorted(hashes.items())),
                "qualification":"Isolated local review only; import/export and gameplay validation pending; rights unverified",
                "promotion_ready":False,"export_executed":False,
                "runtime_manifest_import_scope":"Pinned desktop resource identity; target-specific sidecars and import inventory recorded here",
                "user_data_isolated":True}
        _write(output/"game_runtime_review_plan.json",json.dumps(report,indent=2,sort_keys=True,allow_nan=False)+"\n")
        return report
    except Exception:
        shutil.rmtree(output)
        raise


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",required=True,type=Path)
    parser.add_argument("--out",required=True,type=Path)
    parser.add_argument("--target",choices=("linux","android"),default="linux")
    parser.add_argument("--extra-script",action="append",default=[])
    args=parser.parse_args()
    try:
        result=prepare(args.source,args.out,args.target,extra_scripts=args.extra_script)
        print(json.dumps({k:v for k,v in result.items() if k not in ("files","expected_import_files")},sort_keys=True))
    except (ValueError,OSError,KeyError,TypeError,subprocess.SubprocessError) as exc:
        parser.exit(1,str(exc)+"\n")


if __name__=="__main__":
    main()
