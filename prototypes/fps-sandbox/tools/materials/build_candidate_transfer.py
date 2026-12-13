"""Local-only candidate transfer. No promotion, publishing, scripts or model weights.

The archive contains selected source candidates, their audited parent closure,
legacy base source dependencies, matching provenance sidecars and the review
selection. Verify using the independently communicated transfer manifest SHA.
Extraction is exclusively to a fresh quarantine directory, never a merge.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import tempfile
import zipfile

from audit_family_rgb_batch import ROOT, FAMILIES, inspect_candidate, read_manifest, safe_path, sha, is_digest, require

PROJECT = Path(__file__).resolve().parents[2]
DEFAULT_REVIEW = PROJECT/".godot/material-compressed-review/run04-final18/review_manifest.json"
MANIFEST = "transfer_manifest.json"
REVIEW = "review_manifest.json"
CONTRACT = "local-candidate-transfer-v1"
RIGHTS = "Rights and provenance pending verification; quarantine only; no redistribution or promotion."
MAX_FILE = 64*1024*1024
MAX_JSON = 2*1024*1024
MAX_TOTAL = 2*1024*1024*1024
MAX_ENTRIES = 512
REVISION = re.compile(r"[a-z0-9]+_[a-f0-9]{12}")
COMPONENT = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}")
MAP_NAME = re.compile(r"[a-z][a-z0-9_]*[.]png")
BLOCK = 1024*1024


def _json_bytes(obj):
    return (json.dumps(obj,sort_keys=True,indent=2,allow_nan=False)+"\n").encode()


def _json_file(path):
    return json.loads(safe_path(path,max_bytes=MAX_JSON).read_bytes())


def _path(name):
    require(isinstance(name,str) and 0<len(name)<=512 and "\\" not in name
            and all(COMPONENT.fullmatch(x) and not x.endswith(".")
                    for x in name.split("/")), "Unsafe archive path")
    path = PurePosixPath(name)
    require(not path.is_absolute() and path.as_posix()==name, "Noncanonical archive path")
    return path


def _payload_path(name):
    """Allow only the archive's explicit data layout, before extracting bytes."""
    path = _path(name)
    if name == REVIEW:
        return path
    parts = path.parts
    ids = {mid for mids in FAMILIES.values() for mid in mids}
    require(len(parts)>=3 and parts[0]=="source", "Unexpected payload layout")
    if len(parts)==5 and parts[1]=="candidates":
        valid = (parts[2] in ids and REVISION.fullmatch(parts[3])
                 and (parts[4]=="manifest.json" or MAP_NAME.fullmatch(parts[4])))
    elif len(parts)==3:
        valid = (parts[1] in FAMILIES.get("legacy",())
                 and (parts[2]=="manifest.json" or MAP_NAME.fullmatch(parts[2])))
    elif len(parts)==5 and parts[1:3]==("incoming","provenance"):
        valid = parts[4] in {mid+".json" for mid in ids}
    elif len(parts)==6 and parts[1:3]==("incoming","alternatives"):
        valid = parts[3] in ids and is_digest(parts[4]) and parts[5]=="provenance.json"
    else:
        valid = False
    require(valid, "Unexpected payload type or path: "+name)
    return path


def _fresh(path):
    path = Path(path).absolute()
    require(".." not in path.parts, "Unsafe destination")
    safe_path(path.parent,directory=True)
    require(not path.exists() and not path.is_symlink(), "Destination already exists")
    return path


def _selection(review):
    data = _json_file(review)
    require(isinstance(data,dict) and data.get("contract")=="compressed-review-project-v1"
            and data.get("schema_version")==1, "Invalid review selection")
    rows = data.get("materials")
    families = {mid:family for family,ids in FAMILIES.items() for mid in ids}
    require(isinstance(rows,list) and len(rows)==len(families), "Expected explicit complete selection")
    result = []
    seen = set()
    for row in rows:
        require(isinstance(row,dict), "Invalid review entry")
        mid,rev = row.get("id"),row.get("revision")
        require(isinstance(mid,str) and mid in families and mid not in seen
                and isinstance(rev,str) and REVISION.fullmatch(rev)
                and is_digest(row.get("manifest_sha256")) and is_digest(row.get("source_sha256")),
                "Invalid or duplicate selection")
        seen.add(mid)
        result.append((mid,families[mid],rev,row))
    require(seen==set(families), "Incomplete material set")
    return result


def inventory(root, review):
    """Return exact portable payload plan, with file identities and parent closure."""
    root,review = Path(root).absolute(),Path(review).absolute()
    safe_path(root,directory=True)
    selected = _selection(review)
    entries, closure, sidecars, bases = {}, {}, [], {}
    source_ids = {}

    def add(name,path,expected=None):
        _payload_path(name)
        path = safe_path(path,max_bytes=MAX_JSON if name.endswith(".json") else MAX_FILE)
        digest = sha(path)
        require(expected is None or digest==expected,"Payload digest mismatch: "+name)
        record = {"sha256":digest,"size":path.stat().st_size}
        require(name not in entries or entries[name][1]==record,"Conflicting payload")
        entries[name]=(path,record)

    def visit(mid,family,rev,expected,depth=0):
        require(depth<=8 and REVISION.fullmatch(rev),"Invalid parent chain")
        key=(mid,rev)
        if key in closure:
            require(closure[key]["manifest_sha256"]==expected,"Conflicting parent identity")
            return closure[key]
        folder=root/"candidates"/mid/rev
        record=inspect_candidate(folder,family,mid)
        m,digest=read_manifest(folder/"manifest.json")
        require(digest==expected==record["manifest_sha256"],"Candidate identity mismatch")
        if "parent_revision" in m or "parent_manifest_sha256" in m:
            parent,pd=m.get("parent_revision"),m.get("parent_manifest_sha256")
            require(isinstance(parent,str) and is_digest(pd) and parent!=rev,"Invalid parent reference")
            parent_row=visit(mid,family,parent,pd,depth+1)
            require(parent_row["source_sha256"]==m["source_sha256"],"Parent source mismatch")
        if "base_manifest_sha256" in m:
            # Offline structured studies depend on the original procedural base
            # source, not a second candidate or the installed runtime material.
            base=root/mid
            bm,bd=read_manifest(base/"manifest.json")
            require(family=="legacy" and bd==m["base_manifest_sha256"] and bm.get("id")==mid,
                    "Legacy base manifest mismatch")
            files=bm.get("source_files")
            require(isinstance(files,dict) and 0<len(files)<=16,"Invalid base map list")
            add(f"source/{mid}/manifest.json",base/"manifest.json",bd)
            for name,d in files.items():
                require(MAP_NAME.fullmatch(name) and is_digest(d),"Invalid base file")
                add(f"source/{mid}/{name}",base/name,d)
            bases[mid]=bd
        prefix=f"source/candidates/{mid}/{rev}"
        add(prefix+"/manifest.json",folder/"manifest.json",digest)
        for name,d in m["files"].items():
            require(MAP_NAME.fullmatch(name),"Unexpected candidate payload")
            add(prefix+"/"+name,folder/name,d)
        item={"id":mid,"revision":rev,"manifest_sha256":digest,"source_sha256":m["source_sha256"]}
        closure[key]=item
        source_ids.setdefault(mid,set()).add(m["source_sha256"])
        return item

    for mid,family,rev,row in selected:
        record=visit(mid,family,rev,row["manifest_sha256"])
        require(record["source_sha256"]==row["source_sha256"],"Review source mismatch")
        m,_=read_manifest(root/"candidates"/mid/rev/"manifest.json")
        maps=row.get("maps")
        require(isinstance(maps,dict) and set(maps)=={"albedo.png","normal.png","orm.png","depth.png"},
                "Invalid selected map list")
        require(all(isinstance(v,dict) and v.get("sha256")==m["files"][k] for k,v in maps.items()),
                "Review map identity mismatch")

    # Only small JSON sidecars whose source SHA matches the closure. Do not
    # export unrelated alternative originals, nested archives, models or caches.
    incoming=root/"incoming"
    provenance=incoming/"provenance"
    if provenance.exists() or provenance.is_symlink():
        safe_path(provenance,directory=True)
        for directory in sorted(provenance.iterdir()):
            safe_path(directory,directory=True)
            require(COMPONENT.fullmatch(directory.name),"Invalid provenance directory")
            for mid in sorted(source_ids):
                path=directory/(mid+".json")
                if path.exists() or path.is_symlink():
                    include_sidecar(path,root,mid,source_ids[mid],add,sidecars)
    alternatives=incoming/"alternatives"
    if alternatives.exists() or alternatives.is_symlink():
        safe_path(alternatives,directory=True)
        for mid,digests in sorted(source_ids.items()):
            for digest in sorted(digests):
                path=alternatives/mid/digest/"provenance.json"
                if path.exists() or path.is_symlink():
                    include_sidecar(path,root,mid,{digest},add,sidecars)
    add(REVIEW,review)
    require(len(entries)+1<=MAX_ENTRIES and sum(r["size"] for _,r in entries.values())<=MAX_TOTAL,
            "Transfer exceeds bounds")
    manifest={"schema_version":1,"contract":CONTRACT,"rights":RIGHTS,"quarantine_only":True,
              "selected":[closure[(mid,rev)] for mid,_,rev,_ in selected],
              "closure":sorted(closure.values(),key=lambda x:(x["id"],x["revision"])),
              "legacy_base_manifests":bases,"provenance_sidecars":sorted(sidecars),
              "files":{k:v[1] for k,v in sorted(entries.items())}}
    return entries,manifest


def include_sidecar(path,root,mid,digests,add,sidecars):
    m=_json_file(path)
    require(isinstance(m,dict),"Invalid provenance sidecar")
    if m.get("id")==mid and m.get("source_sha256") in digests:
        name="source/"+path.relative_to(root).as_posix()
        add(name,path)
        sidecars.append(name)


def _zip_info(name):
    info=zipfile.ZipInfo(name,date_time=(1980,1,1,0,0,0))
    info.create_system=3
    info.external_attr=(stat.S_IFREG|0o600)<<16
    info.compress_type=zipfile.ZIP_STORED
    return info


def build(review,output,root=ROOT):
    output=_fresh(output)
    require(output.suffix.lower()==".zip","Expected ZIP destination")
    entries,manifest=inventory(root,review)
    raw=_json_bytes(manifest)
    require(len(raw)<=MAX_JSON,"Oversized transfer manifest")
    digest=hashlib.sha256(raw).hexdigest()
    # Exclusive creation; any failure removes only the file created here.
    with output.open("xb") as stream:
        try:
            with zipfile.ZipFile(stream,"w",compression=zipfile.ZIP_STORED) as z:
                z.writestr(_zip_info(MANIFEST),raw)
                for name,(path,record) in sorted(entries.items()):
                    h=hashlib.sha256()
                    size=0
                    with safe_path(path,max_bytes=MAX_FILE).open("rb") as src,z.open(_zip_info(name),"w") as dst:
                        for block in iter(lambda:src.read(BLOCK),b""):
                            size+=len(block)
                            require(size<=record["size"],"Source grew during transfer")
                            h.update(block)
                            dst.write(block)
                    require(size==record["size"] and h.hexdigest()==record["sha256"],
                            "Source changed during transfer")
        except Exception:
            stream.close()
            output.unlink()
            raise
    return {"archive":str(output),"manifest_sha256":digest,"selected":len(manifest["selected"]),
            "closure":len(manifest["closure"]),"files":len(entries),"rights":RIGHTS}


def _extract(archive,destination,expected_sha):
    require(is_digest(expected_sha),"Expected independent manifest SHA-256")
    archive=safe_path(Path(archive).absolute(),max_bytes=MAX_TOTAL+MAX_JSON+1024*1024)
    destination=_fresh(destination)
    with zipfile.ZipFile(archive) as z:
        infos=z.infolist()
        require(0<len(infos)<=MAX_ENTRIES,"Archive entry count exceeded")
        names=set()
        total=0
        for info in infos:
            name=info.filename
            _path(name)
            require(info.orig_filename==name and name.casefold() not in names,
                    "Duplicate or truncated archive path")
            names.add(name.casefold())
            mode=info.external_attr>>16
            require(info.create_system==3 and stat.S_ISREG(mode) and not info.is_dir()
                    and info.compress_type==zipfile.ZIP_STORED and not info.flag_bits&1
                    and 0<info.file_size<=MAX_FILE and info.compress_size==info.file_size,
                    "Unsupported or unsafe ZIP entry")
            total+=info.file_size
        require(total<=MAX_TOTAL+MAX_JSON,"Archive payload too large")
        require(MANIFEST in z.namelist() and z.getinfo(MANIFEST).file_size<=MAX_JSON,"Missing/oversized manifest")
        raw=z.read(MANIFEST)
        require(hashlib.sha256(raw).hexdigest()==expected_sha,"Transfer manifest SHA mismatch")
        m=json.loads(raw)
        require(isinstance(m,dict) and m.get("contract")==CONTRACT and m.get("schema_version")==1
                and m.get("rights")==RIGHTS and m.get("quarantine_only") is True
                and isinstance(m.get("files"),dict),"Invalid transfer manifest")
        require(set(z.namelist())==set(m["files"])|{MANIFEST} and MANIFEST not in m["files"],
                "Unexpected archive entries")
        for name,record in m["files"].items():
            _payload_path(name)
            require(isinstance(record,dict) and set(record)=={"sha256","size"}
                    and is_digest(record["sha256"]) and type(record["size"]) is int
                    and record["size"]==z.getinfo(name).file_size,"Invalid payload record")
        destination.mkdir()  # exclusive, no merge
        try:
            (destination/MANIFEST).write_bytes(raw)
            for name,record in m["files"].items():
                path=destination.joinpath(*_path(name).parts)
                path.parent.mkdir(parents=True,exist_ok=True)
                safe_path(path.parent,directory=True)
                h=hashlib.sha256()
                size=0
                with z.open(name) as src,path.open("xb") as dst:
                    for block in iter(lambda:src.read(BLOCK),b""):
                        size+=len(block)
                        require(size<=record["size"],"Expanded size mismatch")
                        h.update(block)
                        dst.write(block)
                require(size==record["size"] and h.hexdigest()==record["sha256"],
                        "Payload hash mismatch: "+name)
            # Reconstruct the full allowed closure from the extracted audited
            # manifests and original review selection, not ZIP-supplied paths.
            _,actual=inventory(destination/"source",destination/REVIEW)
            require(actual==m,"Transfer inventory or lineage mismatch")
        except Exception:
            shutil.rmtree(destination)
            raise
    return {"manifest_sha256":expected_sha,"selected":len(m["selected"]),
            "closure":len(m["closure"]),"files":len(m["files"]),"rights":RIGHTS}


def extract(archive,destination,manifest_sha):
    # Explicit fresh quarantine path; reject live source or any ancestor/descendant.
    dest=Path(destination).absolute()
    live=ROOT.absolute()
    require(not dest.is_relative_to(live) and not live.is_relative_to(dest),
            "Extraction into live source tree forbidden")
    return _extract(archive,dest,manifest_sha)


def verify(archive,manifest_sha):
    with tempfile.TemporaryDirectory(prefix="candidate_transfer_verify_") as tmp:
        return _extract(archive,Path(tmp)/"quarantine",manifest_sha)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    sub=parser.add_subparsers(dest="action",required=True)
    b=sub.add_parser("build")
    b.add_argument("--review",type=Path,default=DEFAULT_REVIEW)
    b.add_argument("--out",type=Path,required=True)
    b.add_argument("--root",type=Path,default=ROOT)
    for action in ("verify","extract"):
        p=sub.add_parser(action)
        p.add_argument("archive",type=Path)
        p.add_argument("--manifest-sha",required=True)
        if action=="extract":
            p.add_argument("--out",type=Path,required=True)
    args=parser.parse_args()
    try:
        if args.action=="build":
            result=build(args.review,args.out,args.root)
        elif args.action=="verify":
            result=verify(args.archive,args.manifest_sha)
        else:
            result=extract(args.archive,args.out,args.manifest_sha)
        print(json.dumps(result,sort_keys=True,allow_nan=False))
    except (ValueError,OSError,zipfile.BadZipFile) as exc:
        parser.exit(1,str(exc)+"\n")


if __name__=="__main__":
    main()
