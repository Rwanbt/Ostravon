"""Copy the exact R4 review runtime maps into an isolated existing Godot project.

Only review manifests, four maps per material and canonical desktop sidecars
are staged. The source remains untouched, no import or production writes.
"""
import argparse
import json
from pathlib import Path
import re
import shutil

from PIL import Image
from audit_family_rgb_batch import require, safe_path, sha, is_digest
from stage_compressed_review import sidecar

PROJECT = Path(__file__).resolve().parents[2]
ROOT_SHA = "71a7d200c01648f07d254257118d768ad2f692fc512eb43594fbc355b8239b57"
CONTRACT = "realism-rgb-review-v1"
DEST = "assets/materials/realism_review"
MAPS = ("albedo.png","normal.png","orm.png","depth.png")
PROFILES = {"clay_plain":(.4,.0008),"concrete_cast":(1.2,.0016),
            "concrete_fine":(1.2,.0012),"mortar_lime":(.4,.0009)}
SOURCE_FILES = set(MAPS)|{"original.png","height16.png","provenance.json"}


def pinned_json(path,digest):
    require(is_digest(digest) and sha(path,65536)==digest,
            "Pinned manifest hash mismatch: "+path.name)
    data=json.loads(safe_path(path,max_bytes=65536).read_bytes())
    require(isinstance(data,dict),"Expected manifest object")
    return data


def inventory(source):
    source=safe_path(Path(source).absolute(),directory=True)
    data=pinned_json(source/"review_manifest.json",ROOT_SHA)
    require(data.get("contract")==CONTRACT and data.get("schema_version")==1
            and data.get("completed") is True and data.get("review_only") is True
            and data.get("promotion_ready") is False,"Invalid review root contract")
    rows=data["materials"]
    require(isinstance(rows,list) and len(rows)==4 and
            {r["id"] for r in rows}==set(PROFILES),"Expected exact four R4 materials")
    files={"review_manifest.json":ROOT_SHA}
    for r in sorted(rows,key=lambda x:x["id"]):
        mid=r["id"]
        folder=safe_path(source/mid,directory=True)
        m=pinned_json(folder/"manifest.json",r["manifest_sha256"])
        tile,relief=PROFILES[mid]
        require(m["id"]==mid and m["contract"]==CONTRACT and m["schema_version"]==1
                and m["status"]=="review_only" and m["pattern"]=="organic"
                and m["provisional_seam_gate"] is True
                and m["runtime_size"]==[1024,1024] and m["source_size"]==[1152,1152]
                and m["tile_meters"]==r["tile_meters"]==[tile,tile]
                and m["relief_m"]==r["relief_m"]==relief
                and m["source_sha256"]==r["source_sha256"]
                and m["provenance_sha256"]==r["provenance_sha256"],
                "Material review identity mismatch: "+mid)
        hashes=m["files"]
        require(set(hashes)==SOURCE_FILES
                and hashes["original.png"]==r["source_sha256"]
                and hashes["provenance.json"]==r["provenance_sha256"],
                "Invalid source inventory: "+mid)
        # Recheck the complete pinned input, including authoring-only files.
        for name,digest in sorted(hashes.items()):
            path=folder/name
            require(is_digest(digest) and sha(path)==digest,
                    "Review payload hash mismatch: "+mid+"/"+name)
            if name in MAPS:
                with Image.open(path) as image:
                    require(image.format=="PNG" and image.size==(1024,1024)
                            and image.mode==("L" if name=="depth.png" else "RGB"),
                            "Unexpected runtime raster: "+mid+"/"+name)
                    image.verify()
                files[mid+"/"+name]=digest
        files[mid+"/manifest.json"]=r["manifest_sha256"]
    require(len(files)==21,"Incomplete runtime inventory")
    return files


def _copy(source,target,digest):
    with safe_path(source).open("rb") as src,target.open("xb") as dst:
        shutil.copyfileobj(src,dst,1024*1024)
    require(sha(target)==digest,"Copied payload changed: "+target.name)


def stage(source,project,*,root=PROJECT):
    """Stage inside a fresh resource folder of an existing isolated project.

    root is the trusted game checkout, injectable for disposable CPU tests.
    The CLI never accepts a different trusted root or a custom destination.
    """
    root=Path(root).absolute()
    safe_path(root,directory=True)
    source=Path(source).absolute()
    project=Path(project).absolute()
    base=safe_path(root/".godot/material-compressed-review",directory=True)
    require(project.parent==base and re.fullmatch(r"[a-zA-Z0-9_-]{1,100}",project.name),
            "Expected direct child of isolated material-compressed-review")
    safe_path(project,directory=True)
    safe_path(project/"project.godot",max_bytes=1024*1024)
    require(source==root/".godot/realism-rgb-review-r4","Expected exact local R4 review directory")
    dest=project/DEST
    for parent in (project/"assets",project/"assets/materials"):
        require(not parent.is_symlink(),"Symlink destination parent")
        if parent.exists():
            safe_path(parent,directory=True)
    require(not dest.exists() and not dest.is_symlink(),"Fresh realism_review destination required")
    files=inventory(source)
    created=[]
    try:
        for folder in (project/"assets",project/"assets/materials",dest):
            if folder==dest or not folder.exists():
                folder.mkdir()
                created.append(folder)
            else:
                safe_path(folder,directory=True)
        for name,digest in sorted(files.items()):
            target=dest/name
            target.parent.mkdir(exist_ok=True)
            _copy(source/name,target,digest)
        expected=[]
        for mid in sorted(PROFILES):
            for name in MAPS:
                rel=f"{DEST}/{mid}/{name}"
                config,paths=sidecar(rel,False)
                with (project/(rel+".import")).open("x",encoding="utf-8",newline="\n") as f:
                    f.write(config)
                expected.extend(paths)
        require(len(set(expected))==len(expected)==16,"Unexpected import inventory")
        require(sha(source/"review_manifest.json")==ROOT_SHA,"Source manifest changed")
        return {"schema_version":1,"contract":"realism-rgb-runtime-staging-v1",
                "review_sha256":ROOT_SHA,"materials":4,"runtime_maps":16,
                "preserved_manifests":5,"sidecars":16,"expected_import_files":sorted(expected),
                "destination":"res://"+DEST,"review_only":True,"import_completed":False,
                "promotion_ready":False}
    except Exception:
        if dest in created:
            shutil.rmtree(dest)
        for folder in reversed(created):
            if folder!=dest:
                try:
                    folder.rmdir()
                except OSError:
                    pass
        raise


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",required=True,type=Path)
    parser.add_argument("--project",required=True,type=Path)
    args=parser.parse_args()
    try:
        print(json.dumps(stage(args.source,args.project),indent=2,sort_keys=True))
    except (ValueError,OSError,KeyError,TypeError) as exc:
        parser.exit(1,str(exc)+"\n")


if __name__=="__main__":
    main()
