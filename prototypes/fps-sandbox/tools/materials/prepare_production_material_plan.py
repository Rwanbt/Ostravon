"""Read-only final18 production mapping proposal. No asset or catalogue writes.

A mapped ID is not a permission to replace it. The existing original/native
catalogue and procedural build contracts must be deliberately reconciled before
any candidate can become a production master.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re

from audit_family_rgb_batch import require, safe_path, sha, ROOT
import material_release_readiness as readiness
from prepare_game_runtime_review import library_inventory, RUNTIME_SHA
from prepare_runtime_material_library import PROJECT, LIBRARY, MAPS, material_text, settings
from stage_compressed_review import sidecar

DEST = "assets/materials/library"
CATALOG = "assets/materials/catalog.json"
MAX_JSON = 512*1024
ID = re.compile(r"[a-z][a-z0-9_]{0,63}")
KINDS = {"original","native","pending"}
PATTERNS = {"structured","organic","directional"}


def load_catalog(path):
    path=safe_path(Path(path).absolute(),max_bytes=MAX_JSON)
    raw=path.read_bytes()
    data=json.loads(raw)
    require(isinstance(data,dict) and data.get("schema_version")==2,
            "Expected production catalog schema 2")
    rows=data.get("materials")
    require(isinstance(rows,list) and 0<len(rows)<=256,"Invalid catalog count")
    result={}
    for row in rows:
        require(isinstance(row,dict),"Invalid catalog row")
        mid=row.get("id")
        require(isinstance(mid,str) and ID.fullmatch(mid) and mid not in result,
                "Invalid or duplicate catalog ID")
        require(row.get("visual_kind") in KINDS and row.get("pattern") in PATTERNS,
                "Invalid visual kind or pattern")
        tile=row.get("tile_meters")
        require(type(tile) in (float,int) and math.isfinite(tile) and .01<=tile<=100,
                "Invalid catalog metric scale")
        require(all(isinstance(row.get(k),str) and row[k] for k in ("label","family","surface")),
                "Missing logical catalog identity")
        kind=row["visual_kind"]
        require("source" not in row,"Legacy source field")
        if kind=="original":
            relief=row.get("relief_m")
            require(isinstance(row.get("recipe"),str) and ID.fullmatch(row["recipe"])
                    and type(relief) in (float,int) and math.isfinite(relief) and 0<relief<=.1
                    and "native" not in row,"Invalid original catalog row")
        elif kind=="native":
            require(row.get("native") in ("polymer","glass","emissive")
                    and not any(k in row for k in ("recipe","relief_m")),"Invalid native row")
        else:
            require(not any(k in row for k in ("native","recipe","relief_m")),"Invalid pending row")
        result[mid]=row
    return result,hashlib.sha256(raw).hexdigest()


def file_record(path):
    if not path.exists() and not path.is_symlink():
        return None
    path=safe_path(path,max_bytes=64*1024*1024)
    return {"bytes":path.stat().st_size,"sha256":sha(path)}


def bytes_record(data):
    return {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}


def production_material(row):
    # Rebase imported texture dependencies, not runtime pixel bytes.
    return material_text(row,settings(row)).replace("res://"+LIBRARY+"/","res://"+DEST+"/").encode()


def map_plan(project,runtime,rows,catalog):
    """Report hypothetical replacement/addition paths, hashes and byte counts.

    Sidecar estimates use canonical desktop+mobile settings. Existing UIDs
    and exact release import policy need separate approval and reimport.
    """
    project,runtime=Path(project).absolute(),Path(runtime).absolute()
    lib=project/DEST
    safe_path(lib,directory=True)
    require(len(rows)==18 and len({r["id"] for r in rows})==18,"Expected exact 18 IDs")
    existing_ids=set()
    for path in lib.iterdir():
        safe_path(path,directory=True)
        require(ID.fullmatch(path.name),"Unexpected production library folder")
        existing_ids.add(path.name)
    result=[]
    missing=[]
    conflicts=[]
    for row in sorted(rows,key=lambda r:r["id"]):
        mid=row["id"]
        require(ID.fullmatch(mid),"Unsafe selected ID")
        current=catalog.get(mid)
        kind=current["visual_kind"] if current else None
        folder=lib/mid
        if folder.exists() or folder.is_symlink():
            safe_path(folder,directory=True)
        if current is None:
            missing.append(mid)
            proposed="missing_catalog_id"
        elif kind=="pending":
            proposed="populate_pending"
        elif kind=="native":
            proposed="replace_native"
        else:
            proposed="replace_original"
        expected_old=kind in ("original","native")
        if (mid in existing_ids)!=expected_old:
            conflicts.append({"id":mid,"reason":"Catalog/library presence mismatch"})
        if current is not None and (current["pattern"]!=row["pattern"]
                or [current["tile_meters"]]*2!=row["tile_meters"]
                or (kind=="original" and current["relief_m"]!=row["relief_m"])):
            conflicts.append({"id":mid,"reason":"Catalog/candidate metric profile mismatch"})
        files=[]
        def add(name,new,source_path=None):
            old=file_record(folder/name)
            record={"destination":f"res://{DEST}/{mid}/{name}",
                    "current":old,"proposed":new,
                    "operation":"add" if old is None else ("identical" if old==new else "replace")}
            if source_path is not None:
                record["review_source"]=source_path
            files.append(record)
        add("material.tres",bytes_record(production_material(row)),row["material_path"])
        for key in MAPS:
            entry=row["maps"][key]
            src=runtime/entry["path"].removeprefix("res://")
            actual=file_record(src)
            require(actual is not None and actual["sha256"]==entry["sha256"],"Runtime map changed")
            add(key,actual,entry["path"])
            canonical,_=sidecar(f"{DEST}/{mid}/{key}",True)
            add(key+".import",bytes_record(canonical.encode()))
        if expected_old and files[0]["current"] is None:
            conflicts.append({"id":mid,"reason":"Production material.tres missing"})
        if kind=="original" and any(f["current"] is None for f in files):
            conflicts.append({"id":mid,"reason":"Original master resource set incomplete"})
        if folder.is_dir():
            extra=sorted(p.name for p in folder.iterdir()
                         if p.name not in {"material.tres",*MAPS,*(k+".import" for k in MAPS)})
            if extra:
                conflicts.append({"id":mid,"reason":"Unplanned files in destination folder","files":extra})
        if kind=="native" and any(f["current"] is not None for f in files[1:]):
            conflicts.append({"id":mid,"reason":"Native material has unexpected map files"})
        if kind=="pending" and any(f["current"] is not None for f in files):
            conflicts.append({"id":mid,"reason":"Pending catalog ID has destination collision"})
        old_bytes=sum(f["current"]["bytes"] for f in files if f["current"])
        new_bytes=sum(f["proposed"]["bytes"] for f in files)
        result.append({"id":mid,"revision":row["revision"],"manifest_sha256":row["manifest_sha256"],
                       "source_sha256":row["source_sha256"],"current_catalog":current,
                       "candidate_pattern":row["pattern"],"candidate_tile_meters":row["tile_meters"],
                       "candidate_relief_m":row["relief_m"],"review_resource":row["material_path"],
                       "proposed_action":proposed,"effective_action":"review_only",
                       "owner_decision_required":True,"catalog_recipe_migration_required":True,
                       "existing_bytes":old_bytes,"proposed_bytes":new_bytes,
                       "net_bytes":new_bytes-old_bytes,"files":files})
    selected={r["id"] for r in rows}
    return {"materials":result,"missing_catalog_ids":missing,"conflicts":conflicts,
            "unselected_catalog_ids":sorted(set(catalog)-selected),
            "unmapped_library_ids":sorted(existing_ids-set(catalog)),
            "existing_material_path_collisions":[r["id"] for r in result if r["files"][0]["current"]],
            "counts":{k:sum(r["proposed_action"]==k for r in result)
                      for k in ("replace_original","replace_native","populate_pending","missing_catalog_id")},
            "bytes":{"existing_selected":sum(r["existing_bytes"] for r in result),
                     "proposed_selected":sum(r["proposed_bytes"] for r in result),
                     "net_selected":sum(r["net_bytes"] for r in result)},
            "files":{"proposed":sum(len(r["files"]) for r in result),
                     "replace":sum(f["operation"]=="replace" for r in result for f in r["files"]),
                     "add":sum(f["operation"]=="add" for r in result for f in r["files"]),
                     "identical":sum(f["operation"]=="identical" for r in result for f in r["files"])}}


def plan(*,project,runtime,review,evidence_dir,root,quarantine,archive):
    project=Path(project).absolute()
    safe_path(project,directory=True)
    catalog,catalog_sha=load_catalog(project/CATALOG)
    data,_=library_inventory(Path(runtime).absolute())
    selected=readiness.selection(review)
    require(readiness.identities(data["materials"])==readiness.identities(selected["materials"]),
            "Runtime and final18 selection mismatch")
    mapping=map_plan(project,runtime,data["materials"],catalog)
    status=readiness.assess(review=review,evidence_dir=evidence_dir,root=root,
                            quarantine=quarantine,archive=archive)
    require(status["selection_sha256"]==readiness.SELECTION_SHA,
            "Readiness selection mismatch")
    gates=status["gates"]
    technical_all=all(g["status"]=="pass" for name,g in gates.items()
                      if name not in ("rights","physical_rtx4070","physical_mobile",
                                      "full_game_integration","owner_release_decision"))
    rights=gates.get("rights",{"status":"missing"})
    actions=[
        {"gate":"rights","action":"Resolve checkpoint identity/eligibility, output review/disclosures, third-party and contributor rights, and explicit asset distribution license. Record owner review for all 18.","current":rights},
        {"gate":"owner_release_decision","action":"Obtain explicit owner approval of selected revision, license and per-ID replacement/population; preserve review-only default until approved.","current":gates.get("owner_release_decision",{"status":"missing"})},
        {"gate":"physical_rtx4070","action":"Transfer verified selection locally and run native exported game route, material/texture identity and repeatable GPU/CPU frame tests on physical RTX4070.","current":gates.get("physical_rtx4070",{"status":"missing"})},
        {"gate":"physical_mobile","action":"Complete sustained mobile gameplay, touch controls and additional Android/iOS device qualification; preserve existing Mi 10 Pro smoke/soak as limited evidence.","current":gates.get("physical_mobile",{"status":"missing"})},
        {"gate":"full_game_integration","action":"Qualify real gameplay, streaming, multiplayer, UV/shadow correctness and complete game export budgets.","current":gates.get("full_game_integration",{"status":"missing"})},
        {"gate":"catalog_migration","action":"Design explicit candidate-backed recipe/provenance and reproducible master build contract; do not claim RGB candidates were generated by old procedural recipes. Preserve all logical IDs/surface/gameplay/acoustics; remove native field only if polymer replacement approved. Pending four need valid recipe/relief on original conversion.","current":{"status":"blocked"}},
        {"gate":"atomic_install_design","action":"Approve reversible backup/rollback of existing masters and catalogue, UID/sidecar migration and desktop/mobile reimports; validate production tests, pack resource exclusions and hashes before any promotion.","current":{"status":"blocked"}},
    ]
    return {"schema_version":1,"contract":"production-material-plan-v1",
            "selection_sha256":readiness.SELECTION_SHA,"runtime_manifest_sha256":RUNTIME_SHA,
            "catalog_sha256":catalog_sha,"catalog_count":len(catalog),
            "technical_review_pass":status["technical_review_pass"],
            "all_review_technical_gates_pass":technical_all,
            "promotion_ready":False,"publication_ready":False,"writes_performed":False,
            "qualification":"Read-only hypothetical destination mapping, not approval or a deployable recipe",
            "byte_scope":"Runtime PNGs + rebased TRES + canonical desktop/mobile import sidecars only; excludes catalogue migration, cache, backups, export and authoring originals. Sidecar UID changes may affect final bytes.",
            "mapping":mapping,"readiness_gates":gates,"next_actions":actions}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("project","runtime","review","evidence-dir","root","quarantine","archive"):
        parser.add_argument("--"+name,required=True,type=Path)
    args=parser.parse_args()
    try:
        report=plan(project=args.project,runtime=args.runtime,review=args.review,
                    evidence_dir=args.evidence_dir,root=args.root,quarantine=args.quarantine,
                    archive=args.archive)
        print(json.dumps(report,indent=2,sort_keys=True,allow_nan=False))
        return 0 if (report["all_review_technical_gates_pass"] and not report["mapping"]["conflicts"]
                     and not report["mapping"]["missing_catalog_ids"]
                     and not report["mapping"]["unmapped_library_ids"]) else 1
    except (ValueError,OSError,KeyError,TypeError) as exc:
        print(json.dumps({"contract":"production-material-plan-v1","promotion_ready":False,
                          "publication_ready":False,"error":str(exc)},sort_keys=True))
        return 1


if __name__=="__main__":
    raise SystemExit(main())
