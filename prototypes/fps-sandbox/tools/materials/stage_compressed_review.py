#!/usr/bin/env python3
"""Prepare an isolated Godot compression review project; never execute Godot."""
import argparse
import hashlib
import json
import re
from pathlib import Path
import shutil

from PIL import Image

from audit_family_rgb_batch import ROOT, FAMILIES, inspect_candidate, read_manifest, safe_path, sha, require


PROJECT = Path(__file__).resolve().parents[2]
FAMILY = {mid: family for family, ids in FAMILIES.items() if family!="legacy" for mid in ids}
ALL_FAMILY = {mid: family for family, ids in FAMILIES.items() for mid in ids}
RUNTIME = ("albedo.png","normal.png","orm.png","depth.png")
CONTRACT = "family-refined-rgb-v1"


def import_params(name):
    normal, depth = name=="normal.png", name=="depth.png"
    # Match configure_imports.py; remaining defaults match existing Godot sidecars.
    return {
        "compress/mode": "0" if depth else "2",
        "compress/high_quality": "false" if normal else "true",
        "compress/lossy_quality": "0.7",
        "compress/uastc_level": "0",
        "compress/rdo_quality_loss": "0.0",
        "compress/hdr_compression": "1",
        "compress/normal_map": "1" if normal else "2",
        "compress/channel_pack": "0",
        "mipmaps/generate": "true",
        "mipmaps/limit": "-1",
        "roughness/mode": "0",
        "roughness/src_normal": '""',
        "process/channel_remap/red": "0",
        "process/channel_remap/green": "1",
        "process/channel_remap/blue": "2",
        "process/channel_remap/alpha": "3",
        "process/fix_alpha_border": "false",
        "process/premult_alpha": "false",
        "process/normal_map_invert_y": "false",
        "process/hdr_as_srgb": "false",
        "process/hdr_clamp_exposure": "false",
        "process/size_limit": "0",
        "detect_3d/compress_to": "0",
    }


def sidecar(relative, mobile=False):
    name = Path(relative).name
    resource = "res://"+relative
    digest = hashlib.md5(resource.encode()).hexdigest()
    base = "res://.godot/imported/"+name+"-"+digest
    normal, depth = name=="normal.png", name=="depth.png"
    suffixes = [""] if depth else ["s3tc" if normal else "bptc"]
    if mobile and not depth:
        suffixes.append("etc2" if normal else "astc")
    destinations = [base+("."+suffix if suffix else "")+".ctex" for suffix in suffixes]
    lines = ["[remap]","",'importer="texture"','type="CompressedTexture2D"']
    for suffix,dest in zip(suffixes,destinations):
        key = "path."+suffix if suffix else "path"
        lines.append(key+"="+json.dumps(dest))
    metadata = {"vram_texture":not depth}
    if not depth:
        metadata["imported_formats"] = ["s3tc_bptc"]+(["etc2_astc"] if mobile else [])
    lines.extend(["metadata="+json.dumps(metadata),"","[deps]","",
                  "source_file="+json.dumps(resource),
                  "dest_files="+json.dumps(destinations),"","[params]",""])
    lines.extend(key+"="+value for key,value in import_params(name).items())
    return "\n".join(lines)+"\n", destinations


def project_config(mobile):
    return ('config_version=5\n\n[application]\n\n'
            'config/name="Ostravon Compressed Texture Review"\n'
            'config/features=PackedStringArray("4.7", "Forward Plus")\n\n'
            '[rendering]\n\n'
            'renderer/rendering_method="forward_plus"\n'
            'textures/vram_compression/import_s3tc_bptc=true\n'
            'textures/vram_compression/import_etc2_astc='+str(mobile).lower()+'\n')


def selected_candidates(root, ids, revisions=None):
    revisions = revisions or {}
    require(isinstance(revisions,dict) and set(revisions)<=set(ids), "Unknown selected revision ID")
    safe_path(root/"candidates",directory=True)
    selected = []
    seen = set()
    for mid in ids:
        directory = safe_path(root/"candidates"/mid,directory=True)
        family = ALL_FAMILY[mid]
        if family == "legacy":
            require(mid in revisions, "Legacy material requires explicit original revision: "+mid)
        if mid in revisions:
            revision = revisions[mid]
            pattern = (r"(?:generated|native2k|reliefrgb|reliefmicro|artisticrgb)_[0-9a-f]{12}" if family == "legacy" else r"(?:refinedrgb|artisticrgb)_[0-9a-f]{12}")
            require(isinstance(revision,str) and re.fullmatch(pattern,revision) is not None, "Invalid selected revision: "+mid)
            candidates = [safe_path(directory/revision,directory=True)]
        else:
            candidates = sorted(directory.glob("refinedrgb_*"))
        require(len(candidates)==1, "Expected exactly one refined revision; select explicitly: "+mid)
        folder = candidates[0]
        record = inspect_candidate(folder,family,mid)
        m,digest = read_manifest(folder/"manifest.json")
        require((family=="legacy" or record["contract"] in (CONTRACT,"artistic-albedo-rgb-v1")) and record["manifest_sha256"]==digest,
                "Refined candidate changed: "+mid)
        require(record["source_sha256"] not in seen, "Duplicate source across selected IDs")
        seen.add(record["source_sha256"])
        size = m.get("runtime_size",m.get("size"))
        require(size in ([1024,1024],[2048,2048]), "Unsupported runtime resolution")
        for name in RUNTIME:
            path = safe_path(folder/name)
            with Image.open(path) as image:
                require(image.format=="PNG" and image.size==tuple(size)
                        and image.mode==("L" if name=="depth.png" else "RGB"),
                        "Unexpected runtime raster: "+str(path))
                image.verify()
        selected.append((folder,m,record))
    return selected


def fresh_output(output, project):
    output, project = Path(output).absolute(), Path(project).absolute()
    safe_path(project,directory=True)
    base = project/".godot"
    safe_path(base,directory=True)
    require(output!=base and output.is_relative_to(base) and ".." not in output.parts,
            "Output must be a fresh descendant of project .godot")
    for path in (*reversed(output.parents),output):
        require(not path.is_symlink(), "Symlink output path: "+str(path))
    require(not output.exists(), "Output already exists")
    return output


def copy_material(output, folder, m, record, mobile):
    mid = m["id"]
    directory = output/"textures"/mid
    directory.mkdir(parents=True)
    maps = {}
    for name in RUNTIME:
        relative = "textures/"+mid+"/"+name
        dest = directory/name
        shutil.copyfile(safe_path(folder/name),dest)
        digest = sha(dest)
        require(digest==m["files"][name], "Source changed during copy: "+relative)
        config, expected = sidecar(relative,mobile)
        side = dest.with_suffix(".png.import")
        side.write_text(config)
        maps[name] = {"path":relative,"sha256":digest,"sidecar":relative+".import",
                      "initial_sidecar_sha256":sha(side),"expected_import_files":expected,
                      "params":import_params(name)}
    require(sha(folder/"manifest.json")==record["manifest_sha256"], "Refined manifest changed")
    return {"id":mid,"revision":folder.name,"manifest_sha256":record["manifest_sha256"],
            "parent_revision":m.get("parent_revision"),"parent_manifest_sha256":m.get("parent_manifest_sha256"),
            "runtime_size":m.get("runtime_size",m.get("size")),
            "pattern":m.get("pattern","structured" if mid in ("brick_red","cobble_stone") else "organic"),
            "source_contract":record["contract"],
            "source_sha256":m["source_sha256"],"tile_meters":m["tile_meters"],
            "relief_m":m["relief_m"],"maps":maps}


def stage(output, ids=None, mobile=False, *, root=ROOT, project=PROJECT, revisions=None):
    ids = list(FAMILY if ids is None else ids)
    require(ids and len(ids)==len(set(ids)) and all(mid in ALL_FAMILY for mid in ids),
            "Unique known family IDs required")
    output = fresh_output(output,project)
    root = Path(root).absolute()
    selected = selected_candidates(root,ids,revisions)
    output.parent.mkdir(parents=True,exist_ok=True)
    output = fresh_output(output,project)
    output.mkdir()
    try:
        config = output/"project.godot"
        config.write_text(project_config(mobile))
        materials = [copy_material(output,*selection,mobile) for selection in selected]
        report = {"schema_version":1,"contract":"compressed-review-project-v1",
                  "qualification":"Source lineage and import settings only; actual Godot import and GPU review pending",
                  "project_sha256":sha(config),"desktop":True,"mobile":mobile,
                  "materials":materials,"expected_sidecar_count":len(materials)*len(RUNTIME)}
        (output/"review_manifest.json").write_text(json.dumps(report,indent=2,sort_keys=True)+"\n")
    except Exception:
        shutil.rmtree(output)
        raise
    return report


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out",required=True,type=Path)
    parser.add_argument("--ids",nargs="+",choices=ALL_FAMILY)
    parser.add_argument("--mobile",action="store_true")
    parser.add_argument("--revision",action="append",default=[],metavar="ID=REVISION",help="Explicit refined candidate for an ambiguous material; repeatable")
    args = parser.parse_args()
    revisions = {}
    for pair in args.revision:
        mid,sep,revision = pair.partition("=")
        if not sep or mid in revisions:
            parser.error("Unique ID=REVISION expected")
        revisions[mid] = revision
    result = stage(args.out,args.ids,args.mobile,revisions=revisions)
    print(json.dumps({"output":str(args.out),"materials":len(result["materials"]),
                      "sidecars":result["expected_sidecar_count"],"mobile":args.mobile},indent=2))
