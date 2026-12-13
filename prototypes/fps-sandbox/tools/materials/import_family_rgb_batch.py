#!/usr/bin/env python3
"""Ingest explicitly visually accepted local RGBs into review candidates; never promote."""
import argparse
import hashlib
import importlib
import json
import os
from pathlib import Path
import tempfile

from PIL import Image

from audit_family_rgb_batch import ROOT, FAMILIES, audit, safe_path, sha, require, is_digest


FAMILY_BY_ID = {mid: family for family, ids in FAMILIES.items()
                if family != "legacy" for mid in ids}
MODEL_KEYS = {"diffusion_models", "text_encoders", "vae"}
RIGHTS = "Local generated output; redistribution and physical realism review pending"
SOURCE_LIMIT = 32*1024*1024


def read_job(folder, mid):
    source = folder/(mid+".png")
    sidecar = safe_path(folder/(mid+".json"), max_bytes=65536)
    raw = sidecar.read_bytes()
    job = json.loads(raw)
    require(isinstance(job,dict) and job.get("id")==mid, "Sidecar identity mismatch")
    digest = job.get("source_sha256")
    require(is_digest(digest) and sha(source,SOURCE_LIMIT)==digest, "Source SHA mismatch")
    require(job.get("review_status")=="unreviewed", "Unexpected sidecar review status")
    require(isinstance(job.get("origin"),str)
            and job["origin"].startswith("local FLUX.3 generated RGB;"), "Unexpected origin declaration")
    prompt = job.get("prompt")
    seed = job.get("seed")
    require(isinstance(prompt,str) and 0<len(prompt.strip())<=768
            and type(seed) is int and 0<=seed<2**63, "Invalid prompt or seed")
    models = job.get("model_files")
    require(isinstance(models,dict) and set(models)==MODEL_KEYS, "Invalid model identifiers")
    names = []
    for key in sorted(MODEL_KEYS):
        entry = models[key]
        require(isinstance(entry,dict) and isinstance(entry.get("name"),str)
                and 0<len(entry["name"])<=160 and entry["name"].endswith(".safetensors")
                and type(entry.get("bytes")) is int and entry["bytes"]>0,
                "Invalid model declaration: "+key)
        names.append(entry["name"])
    size = job.get("size")
    require(isinstance(size,list) and len(size)==2 and size[0]==size[1]
            and all(type(v) is int and 1040<=v<=1365 for v in size), "Invalid source dimensions")
    with Image.open(source) as image:
        require(image.format=="PNG" and image.mode=="RGB" and list(image.size)==size
                and not image.info.get("icc_profile"), "PNG metadata mismatch")
        image.verify()
    sidecar_sha = hashlib.sha256(raw).hexdigest()
    origin = ("Local FLUX.3 RGB; visual acceptance explicitly declared; generator provenance unverified; "
              f"sidecar_sha256={sidecar_sha}; seed={seed}; models={','.join(names)}; prompt={prompt}")
    require(len(origin)<=1024, "Provenance exceeds family manifest limit")
    return {"id":mid,"source":source,"sha256":digest,"sidecar":sidecar,
            "sidecar_sha256":sidecar_sha,"origin":origin}


def copy_incoming(job, destination):
    """Atomic no-clobber publication; an interrupted run leaves no partial canonical file."""
    safe_path(destination.parent,directory=True)
    if destination.exists() or destination.is_symlink():
        require(sha(destination,SOURCE_LIMIT)==job["sha256"], "Canonical incoming source differs")
        return
    with tempfile.TemporaryDirectory(dir=destination.parent) as temp:
        copy = Path(temp)/"source.png"
        with safe_path(job["source"],max_bytes=SOURCE_LIMIT).open("rb") as src, copy.open("xb") as dst:
            data = src.read(SOURCE_LIMIT+1)
            require(len(data)<=SOURCE_LIMIT, "Source too large")
            dst.write(data)
        require(sha(copy,SOURCE_LIMIT)==job["sha256"], "Source changed during copy")
        try:
            os.link(copy,destination)
        except FileExistsError:
            require(sha(destination,SOURCE_LIMIT)==job["sha256"], "Canonical incoming source differs")


def get_backend(family):
    return importlib.import_module("prepare_"+family+"_rgb")


def preserve_alternative_sidecar(job, incoming):
    target = incoming.parent/"provenance.json"
    if target.exists() or target.is_symlink():
        require(sha(target,65536)==job["sidecar_sha256"], "Alternative provenance differs")
        return
    with tempfile.TemporaryDirectory(dir=incoming.parent) as tmp:
        path=Path(tmp)/"provenance.json"
        path.write_bytes(safe_path(job["sidecar"],max_bytes=65536).read_bytes())
        require(sha(path,65536)==job["sidecar_sha256"], "Sidecar changed during copy")
        try:
            os.link(path,target)
        except FileExistsError:
            require(sha(target,65536)==job["sidecar_sha256"], "Alternative provenance differs")


def process_job(job, root, row, alternative=False):
    mid = job["id"]
    backend = get_backend(FAMILY_BY_ID[mid])
    require(not row["errors"], "Existing material has invalid audit entries")
    require(sha(job["source"],SOURCE_LIMIT)==job["sha256"]
            and sha(job["sidecar"],65536)==job["sidecar_sha256"], "Authoring files changed")
    incoming = root/"incoming"/(mid+"_original.png")
    if alternative:
        require(row["candidates"] and row["incoming"], "Alternative requires existing canonical source and staged candidate")
        require(sha(incoming,SOURCE_LIMIT)==row["incoming"]["sha256"], "Canonical incoming source changed")
        folder = safe_path(root/"incoming",directory=True)
        for component in ("alternatives",mid,job["sha256"]):
            folder = folder/component
            require(not folder.is_symlink(), "Symlink alternative directory")
            folder.mkdir(exist_ok=True)
            safe_path(folder,directory=True)
        incoming = folder/"original.png"
    if incoming.exists() or incoming.is_symlink():
        require(sha(incoming,SOURCE_LIMIT)==job["sha256"], "Canonical incoming source differs" if not alternative else "Alternative source differs")
    same = [c for c in row["candidates"] if c["source_sha256"]==job["sha256"] and not c["revision"].startswith("refinedrgb_")]
    if same:
        for candidate in same:
            require(candidate["origin_declared"]==job["origin"]
                    and candidate["rights_declared"]==RIGHTS, "Existing source has different provenance")
            folder = root/"candidates"/mid/candidate["revision"]
            backend.validate(folder)
        copy_incoming(job,incoming)
        if alternative:
            preserve_alternative_sidecar(job,incoming)
        return {"id":mid,"status":"already_staged","source_sha256":job["sha256"],
                "revision":same[0]["revision"]}
    require(alternative or not row["candidates"], "Different candidate already staged for this ID")
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp)/"candidate"
        backend.prepare(mid,job["source"],folder,job["origin"],RIGHTS)
        backend.validate(folder)
        require(sha(job["sidecar"],65536)==job["sidecar_sha256"]
                and sha(folder/"original.png",SOURCE_LIMIT)==job["sha256"], "Authoring files changed")
        copy_incoming(job,incoming)
        if alternative:
            preserve_alternative_sidecar(job,incoming)
        dest = backend.stage(folder,root/"candidates")
    return {"id":mid,"status":"staged","source_sha256":job["sha256"],"revision":dest.name}


def owners_from_audit(report):
    owners = {}
    for row in report["materials"]:
        entries = list(row["candidates"])
        if row["incoming"]:
            entries.append(row["incoming"])
        for entry in entries:
            owners.setdefault(entry["sha256"] if "sha256" in entry else entry["source_sha256"],set()).add(row["id"])
    return owners


def import_batch(folder, accepted, root=ROOT, alternative=False):
    folder, root = Path(folder).absolute(), Path(root).absolute()
    accepted = list(accepted)
    require(accepted and len(accepted)==len(set(accepted))
            and all(mid in FAMILY_BY_ID for mid in accepted), "Explicit unique family IDs required")
    safe_path(folder,directory=True)
    safe_path(root,directory=True)
    before = audit(root)
    rows = {r["id"]:r for r in before["materials"]}
    owners = owners_from_audit(before)
    results, jobs = {}, {}
    for mid in accepted:
        try:
            job = read_job(folder,mid)
            jobs[mid] = job
            owners.setdefault(job["sha256"],set()).add(mid)
        except (ValueError,OSError) as exc:
            results[mid] = {"id":mid,"status":"error","error":str(exc)}
    for name in ("incoming","candidates"):
        (root/name).mkdir(exist_ok=True)
        safe_path(root/name,directory=True)
    for mid, job in jobs.items():
        try:
            require(owners[job["sha256"]]=={mid}, "Cross-ID duplicate source: "+
                    ", ".join(sorted(owners[job["sha256"]])))
            results[mid] = process_job(job,root,rows[mid],alternative=True) if alternative else process_job(job,root,rows[mid])
        except (ValueError,OSError,RuntimeError) as exc:
            results[mid] = {"id":mid,"status":"error","error":str(exc)}
    return {"qualification":"Explicit visual acceptance declared by caller; rights and origin unverified; candidate only",
            "audit_errors_before":before["error_count"],
            "results":[results[mid] for mid in accepted]}


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder",type=Path)
    parser.add_argument("--accept",nargs="+",required=True,choices=FAMILY_BY_ID)
    parser.add_argument("--root",type=Path,default=ROOT)
    parser.add_argument("--alternative",action="store_true",help="Preserve canonical source; stage explicitly accepted distinct source as independent candidate")
    args = parser.parse_args()
    report = import_batch(args.folder,args.accept,args.root,args.alternative)
    print(json.dumps(report,indent=2,sort_keys=True))
    raise SystemExit(int(any(r["status"]=="error" for r in report["results"])))
