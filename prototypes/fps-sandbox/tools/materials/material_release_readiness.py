"""Read-only final18 readiness report. A technical pass is NOT release approval.

Pins the reviewed selection and evidence snapshot including Android and live training smoke tests. A changed
selection or new qualification evidence requires deliberate review of this
policy; this tool does not accept a generic approval boolean or promote assets.
"""
import argparse
import json
from pathlib import Path
import math
import re

from audit_family_rgb_batch import ROOT, audit, safe_path, sha, require, is_digest
import build_candidate_transfer as transfer

SELECTION_SHA = "02cb89d3c3cae9af9ca73ee4883cc8d090a1456faeab932c6b6cb5a02d5b7e53"
TRANSFER_SHA = "3ec27c124aec7f0095a6bc2fc99fbf14634750a74215027ddd3005c0de01826c"
EVIDENCE = {
    "native_metric_game": ("final18-native-metric-game-cross-platform.json","20239a2d53bd912d0ee772958395ad04889ae501a625d8df2365e8da38e7346a"),
    "native_game_linux": ("final18-native-game-linux-rtx3060.json","6d31fd58b46ce2ecb56ac99ac5cb41a8366b7f215275362a9de8b046b5ed14ee"),
    "native_runtime": ("final18-native-runtime-library-rtx3060.json","59d134d75938a90a375cd0ee3b2559548884f427735384e7d44c94240782f760"),
    "android_architecture": ("final18-android-architecture-mi10pro.json","fcf638cc000b92a35490d3310dd516d3c46787aeba5c25fb7c57346cfaba3c3c"),
    "android_soak": ("final18-android-soak-mi10pro.json","93477e7850a74a48fe61fe4487be38774ec9c6d8bde25e0c962bf50b7f73a3b2"),
    "training": ("final18-training-three-bots-rtx3060.json","3398286253f02b4e6d23ceb2df597806f76c607542ae3a3f448c6133fed0e96e"),
    "android": ("final18-android-mi10pro.json","c5ab110f27b639e5658232cb8bea3b6248405f87601fee25a8b1a8d2d9b13907"),
    "compressed_export": ("final18-compressed-export-rtx3060.json","1d12f1d4be7b551738acc26fc696160c8bb8fe028068f71b1897da38d158edfb"),
    "rights": ("final18-rights-review.json","4e3cb805e326634e44cc4f6ebff4a5b312ba6bf31307e8002cda0e01bb7db9f7"),
    "transfer": ("final18-local-transfer.json","8c8a0e75047b345095d9c60837654edebb5e3708b115029ff4cc9a08b70eb0b3"),
    "recipient": ("final18-recipient-rehearsal-rtx3060.json","11903d032cbbcc0d624f813abb8e74c78b662b0e7405b9733bef4d819668ab30"),
    "arena": ("final18-live-arena-rtx3060.json","fd61c686f8101486b4a1c5ce2fcc18b091d5d2b790732e7f27d1500be4bab6aa"),
}
MAX_JSON=2*1024*1024
MAPS={"albedo.png","normal.png","orm.png","depth.png"}
IDENTITY=("id","revision","manifest_sha256","source_sha256")


def pinned_json(path,digest):
    path=Path(path).absolute()
    raw=safe_path(path,max_bytes=MAX_JSON).read_bytes()
    import hashlib
    require(hashlib.sha256(raw).hexdigest()==digest,"Pinned evidence SHA mismatch")
    data=json.loads(raw)
    require(isinstance(data,dict),"Expected JSON object")
    return data


def evidence(directory,key):
    name,digest=EVIDENCE[key]
    return pinned_json(Path(directory)/name,digest)


def identities(rows):
    require(isinstance(rows,list) and len(rows)==18,"Expected 18 selected materials")
    result=[{k:row[k] for k in IDENTITY} for row in rows]
    require(len({r["id"] for r in result})==18,"Duplicate material ID")
    return result


def selection(review):
    data=pinned_json(review,SELECTION_SHA)
    transfer._selection(Path(review).absolute())
    require(data.get("desktop") is True and data.get("mobile") is True
            and data.get("expected_sidecar_count")==72,"Unexpected final18 import policy")
    return data


def _check_file(path,digest,size=None,cap=64*1024*1024):
    path=safe_path(Path(path).absolute(),max_bytes=cap)
    require(is_digest(digest) and (size is None or path.stat().st_size==size)
            and sha(path,cap)==digest,"Artifact hash or size mismatch: "+path.name)


def source_check(root,review,data):
    r=audit(root)
    require(r["planned"]==18 and r["staged_ids"]==18 and r["error_count"]==0
            and not r["duplicate_sources_across_ids"],"Source inventory audit failed")
    _,manifest=transfer.inventory(root,review)
    require(manifest["selected"]==identities(data["materials"]),"Source selection mismatch")
    return {"selected":18,"audited_candidates":r["candidate_count"],
            "closure":len(manifest["closure"]),"source_identity_verified":True}


def compressed_check(review,data,ev):
    base=Path(review).absolute().parent
    require(ev["selection"]==data,"Evidence selection mismatch")
    expected=set()
    maps={}
    for row in data["materials"]:
        require(set(row["maps"])==MAPS,"Wrong runtime maps")
        for key,m in row["maps"].items():
            require(m["path"]==f'textures/{row["id"]}/{key}',"Wrong runtime path")
            _check_file(base/m["path"],m["sha256"])
            expected.update(m["expected_import_files"])
            maps[(row["id"],key)]=m["sha256"]
    imports=ev["imports"]
    require(len(imports)==len(expected)==126 and {r["path"] for r in imports}==expected,
            "Incomplete CTEX inventory")
    for row in imports:
        name=row["path"]
        require(re.fullmatch(r"res://[.]godot/imported/[a-zA-Z0-9_.-]+[.]ctex",name),
                "Unsafe import path")
        _check_file(base/name.removeprefix("res://"),row["sha256"],row["bytes"])
    require(sum(r["path"].endswith(".astc.ctex") for r in imports)==36
            and sum(r["path"].endswith(".etc2.ctex") for r in imports)==18,
            "Mobile-format imports incomplete")
    runs=ev["runs"]
    require(len(runs)==4 and {(r["mode"],r["tag"]) for r in runs}==
            {("compressed","_a"),("compressed","_b"),("raw","_a"),("raw","_b")},
            "Incomplete mixed benchmark")
    for r in runs:
        require(r["completed"] is True and r["manifest_sha256"]==SELECTION_SHA
                and r["renderer"]=="forward_plus" and "RTX 3060" in r["adapter"]
                and r["resolution"]==[1920,1080] and r["samples"]==180
                and r["material_count"]==18 and r["architecture"] is True,
                "Invalid mixed benchmark identity")
        require(len(r["texture_payload"])==72 and
                {(x["id"],x["map"]):x["sha256"] for x in r["texture_payload"]}==maps,
                "Benchmark texture mismatch")
        for metric in ("frame_ms","gpu_ms","cpu_ms"):
            s=r["summary"][metric]
            values=[s[k] for k in ("p50","p95","p99","max")]
            require(s["valid"]==180 and all(type(x) in (float,int) and math.isfinite(x) and x>=0
                    for x in values) and values==sorted(values),"Invalid timing samples")
        tag=r["mode"]+r["tag"]
        _check_file(base/f"mixed_{tag}_report.json",r["source_report_sha256"],cap=MAX_JSON)
        require(len(r["capture_hashes"])==3 and set(r["capture_hashes"])==set(r["captures"]),
                "Missing benchmark captures")
        for path,digest in r["capture_hashes"].items():
            require(re.fullmatch(r"res://mixed_[a-z_]+_pose_[0-9]{3}[.]png",path),"Unsafe capture path")
            _check_file(base/path.removeprefix("res://"),digest)
    ex=ev["export"]
    rt=ex["runtime"]
    require(rt["selection_sha256"]==SELECTION_SHA and rt["textures"]==72
            and rt["raw_png_absent"] is True and ex["source_pngs_absent"] is True
            and rt["renderer"]=="forward_plus" and "RTX 3060" in rt["adapter"],
            "Invalid local Linux pack evidence")
    _check_file(base/"local-review.pck",ex["pack_sha256"],ex["pack_bytes"],cap=transfer.MAX_TOTAL)
    return {"desktop_imports":72,"mobile_format_imports":54,"mixed_runs":4,
            "linux_pack_textures":72,"gpu":"RTX 3060","scope":"isolated review only"}


def transfer_check(quarantine,archive,ev,data):
    require(ev["manifest_sha256"]==TRANSFER_SHA and ev["rights"]==transfer.RIGHTS,
            "Transfer evidence identity mismatch")
    _check_file(archive,ev["archive_sha256"],ev["archive_bytes"],
                cap=transfer.MAX_TOTAL+transfer.MAX_JSON+1024*1024)
    q=Path(quarantine).absolute()
    m=pinned_json(q/transfer.MANIFEST,TRANSFER_SHA)
    _,actual=transfer.inventory(q/"source",q/transfer.REVIEW)
    require(actual==m and m["selected"]==identities(data["materials"])
            and m["rights"]==transfer.RIGHTS and m["quarantine_only"] is True,
            "Quarantine identity mismatch")
    expected=set(m["files"])|{transfer.MANIFEST}
    allowed_dirs={p.as_posix() for name in expected for p in transfer._path(name).parents
                  if p.as_posix()!="."}
    pending=[q]
    seen=set()
    count=0
    while pending:
        for path in pending.pop().iterdir():
            count+=1
            require(count<=transfer.MAX_ENTRIES*8 and not path.is_symlink(),
                    "Unsafe quarantine entry")
            name=path.relative_to(q).as_posix()
            if path.is_dir():
                require(name in allowed_dirs,"Unexpected quarantine directory")
                pending.append(path)
            else:
                require(name in expected,"Unexpected quarantine file")
                safe_path(path)
                seen.add(name)
    require(seen==expected and len(m["closure"])==ev["closure"]
            and len(m["files"])==ev["files"] and len(m["selected"])==ev["selected"],
            "Incomplete quarantine")
    return {"selected":18,"closure":ev["closure"],"files":ev["files"],
            "archive_sha256":ev["archive_sha256"],"transfer_manifest_sha256":TRANSFER_SHA,
            "scope":"verified local archive and quarantine; no actual second-device transfer"}


def rights_check(data,ev):
    require(ev["selection_sha256"]==SELECTION_SHA
            and identities(ev["materials"])==identities(data["materials"]),
            "Rights review selection mismatch")
    require(ev["release_status"]=="blocked_pending_owner_review"
            and all(r["release_status"]=="pending_owner_review" for r in ev["materials"]),
            "Unexpected rights decision; new explicit review required")
    require(isinstance(ev["owner_review_required"],list) and ev["owner_review_required"],
            "Rights review requirements missing")
    return {"release_status":ev["release_status"],"pending_materials":18,
            "owner_review_required":ev["owner_review_required"]}


def recipient_check(data,ev):
    require(ev["transfer_manifest_sha256"]==TRANSFER_SHA
            and ev["selected"]==identities(data["materials"]),"Recipient selection mismatch")
    rt=ev["runtime"]
    require(rt["completed"] is True and rt["manifest_sha256"]==ev["selection_sha256"]
            and rt["renderer"]=="forward_plus" and "RTX 3060" in rt["adapter"]
            and len(ev["imports"])==72 and len(rt["textures"])==72,
            "Recipient rehearsal incomplete")
    expected={(r["id"],k):r["revision"] for r in data["materials"] for k in MAPS}
    require({(r["id"],r["map"]):r["revision"] for r in rt["textures"]}==expected,
            "Recipient texture selection mismatch")
    return {"textures":72,"scope":"local rehearsal on RTX 3060; not second-device evidence"}


def arena_check(ev):
    runs=ev["runs"]
    require(len(runs)==2 and all(r["completed"] is True and "RTX 3060" in r["adapter"]
            and r["material_review"]["manifest_sha256"]==SELECTION_SHA
            and len(r["captures"])==3 and all(route["reached"] is True for route in r["routes"])
            for r in runs),"Incomplete live arena evidence")
    require({r["material_review"]["enabled"] for r in runs}=={True,False},
            "Missing baseline or candidate run")
    return {"runs":2,"scope":"live solo Arena Lab, optional material review; not full game integration"}


def android_check(data,ev):
    rt=ev["runtime"]
    require(rt["completed"] is True and rt["os"]=="Android"
            and rt["model"]=="Mi 10 Pro" and "Adreno" in rt["adapter"]
            and rt["renderer"]=="mobile" and rt["selection_sha256"]==SELECTION_SHA
            and rt["frames_drawn"]==120 and rt["raw_png_absent"] is True
            and ev["signature_verified"] is True and is_digest(ev["apk_sha256"])
            and is_digest(ev["runtime_report_sha256"]),"Invalid Android smoke evidence")
    expected={(r["id"],k):r["runtime_size"][0] for r in data["materials"] for k in MAPS}
    rows=rt["textures"]
    require(len(rows)==72 and {(r["id"],r["map"]) for r in rows}==set(expected),
            "Android texture selection mismatch")
    for r in rows:
        require(r["mip_levels"]==(12 if expected[(r["id"],r["map"])]==2048 else 11)
                and type(r["bytes"]) is int and r["bytes"]>0,
                "Invalid Android mip payload")
    require(sum(r["bytes"] for r in rows)==rt["payload_bytes"],"Invalid Android total payload")
    return {"textures":72,"device":rt["model"],"renderer":rt["renderer"],
            "scope":"physical Android local APK load/draw smoke only; not full mobile qualification"}


def android_soak_check(ev):
    rt=ev["runtime"]
    require(rt["completed"] is True and rt["selection_sha256"]==SELECTION_SHA
            and rt["model"]=="Mi 10 Pro" and rt["renderer"]=="mobile"
            and rt["wall_seconds"]>=60 and rt["target_fps"]==60
            and ev["signature_verified"] is True and is_digest(ev["apk_sha256"])
            and is_digest(ev["runtime_sha256"]),"Invalid Android animated gallery evidence")
    bins=rt["bins"]
    require(len(bins)==6 and sum(b["frames"] for b in bins)==rt["frames"]
            and all(b["frames"]>0 and 0<b["p50_ms"]<=b["p95_ms"]<=b["p99_ms"]<=b["max_ms"] for b in bins),
            "Invalid Android frame samples")
    samples=ev["host_samples"]
    require(len(samples)>=8 and all(s["thermal_status"]==0 and 0<s["battery_c"]<42 for s in samples),
            "Missing or abnormal host thermal samples")
    return {"seconds":rt["wall_seconds"],"frames":rt["frames"],
            "scope":"physical Android animated gallery, not sustained gameplay or iOS qualification"}


def android_architecture_check(data,ev):
    rt=ev["runtime"]
    require(rt["completed"] is True and rt["selection_sha256"]==SELECTION_SHA
            and rt["model"]=="Mi 10 Pro" and rt["renderer"]=="mobile"
            and 30<=rt["wall_seconds"]<31 and rt["texture_count"]==72
            and ev["signature_verified"] is True and is_digest(ev["apk_sha256"])
            and is_digest(ev["runtime_sha256"]),"Invalid Android architecture evidence")
    expected={(r["id"],k) for r in data["materials"] for k in MAPS}
    require(len(rt["textures"])==72 and {(r["id"],r["map"]) for r in rt["textures"]}==expected
            and set(rt["geometry_counts"])=={r["id"] for r in data["materials"]}
            and sum(rt["geometry_counts"].values())==47,"Incorrect architecture selection")
    require(len(rt["bins"])==6 and sum(b["frames"] for b in rt["bins"])==rt["frame_statistics"]["frames"]
            and len(rt["captures"])==2 and all(c["saved"] and is_digest(c["sha256"]) for c in rt["captures"]),
            "Incomplete Android architecture captures or intervals")
    require(all(b["frames"]>0 and 0<b["p50_ms"]<=b["p95_ms"]<=b["p99_ms"]<=b["max_ms"] for b in rt["bins"]),
            "Invalid architecture timing samples")
    return {"objects":47,"textures":72,"seconds":rt["wall_seconds"],
            "scope":"physical Android moving camera, static geometry, not gameplay"}


def native_runtime_check(data,ev):
    m=ev["manifest"];rt=ev["runtime"]
    require(m["contract"]=="runtime-material-library-v1" and m["selection_sha256"]==SELECTION_SHA
            and m["target"]=="desktop" and identities(m["materials"])==identities(data["materials"]),
            "Native library selection mismatch")
    selected={r["id"]:r for r in data["materials"]}
    for row in m["materials"]:
        require(row["material_path"]=="res://assets/materials/runtime_candidates/"+row["id"]+"/material.tres"
                and is_digest(row["material_sha256"]) and set(row["maps"])==MAPS,"Invalid native material resource")
        for k,r in row["maps"].items():
            require(r["sha256"]==selected[row["id"]]["maps"][k]["sha256"],"Native map identity mismatch")
    expected={(r["id"],k) for r in data["materials"] for k in MAPS}
    require(rt["completed"] is True and rt["materials"]==18 and len(rt["textures"])==72
            and {(r["id"],r["map"]) for r in rt["textures"]}==expected
            and rt["raw_png_absent"] is True and rt["selection_sha256"]==SELECTION_SHA
            and rt["renderer"]=="forward_plus" and "RTX 3060" in rt["adapter"]
            and sum(r["bytes"] for r in rt["textures"])==rt["payload_bytes"]
            and is_digest(ev["pack_sha256"]) and is_digest(ev["manifest_sha256"]),"Invalid native library export")
    scalar=ev["scalar_render_control"]
    require(scalar["scalar_storage"]=={"metallic":False,"roughness":False}
            and scalar["scalar_toggle_identical"] is True and scalar["positive_tint_control_changed"] is True
            and len(scalar["image_hashes"])==4 and len(set(scalar["image_hashes"][:3]))==1
            and scalar["image_hashes"][3]!=scalar["image_hashes"][0],"Invalid ORM scalar control")
    return {"materials":18,"textures":72,"scope":"exported desktop native resources, not production promotion"}


def native_game_linux_check(data,ev):
    rt=ev["runtime"]; review=rt["material_review"]
    require(rt["completed"] is True and rt["restored"] is True
            and rt["weapon_configs"]==3 and rt["movement_ticks"]==303
            and rt["physics_hz"]==60 and rt["os"]=="Linux"
            and rt["renderer"]=="forward_plus" and "RTX 3060" in rt["adapter"]
            and review["enabled"] is True and review["mapped_surface_count"]==34
            and review["preserved_surface_count"]==22 and review["material_count"]==6
            and review["selection_sha256"]==SELECTION_SHA
            and is_digest(review["manifest_sha256"]) and is_digest(ev["pack_sha256"])
            and is_digest(ev["runtime_sha256"]),"Invalid native game export evidence")
    ids={"asphalt_road","concrete_rough","concrete_smooth","steel_plate","wood_oak","aluminum_painted"}
    selected={r["id"]:r for r in data["materials"]}
    require(len(review["textures"])==24 and {(r["id"],r["map"]) for r in review["textures"]}=={(i,k) for i in ids for k in MAPS}
            and all(r["source_sha256"]==selected[r["id"]]["maps"][r["map"]]["sha256"] for r in review["textures"]),
            "Native game map selection mismatch")
    require(len(rt["routes"])==3 and all(r["reached"] for r in rt["routes"])
            and len(rt["captures"])==3 and all(is_digest(c["sha256"]) for c in rt["captures"]),
            "Incomplete native game route or captures")
    return {"surfaces":34,"materials":6,"ticks":303,"scope":"exported Linux local arena; not full production gameplay"}


def native_metric_game_check(data,ev):
    runs=ev["runs"]
    require(len(runs)==2 and {r["runtime"]["os"] for r in runs}=={"Linux","Android"},
            "Missing physical desktop/mobile export pair")
    require(ev["android_signature_verified"] is True and ev["diagnosis"]["errno"]=="EDQUOT"
            and ev["diagnosis"]["failed_write_count"]>0 and is_digest(ev["diagnosis"]["trace_sha256"]),
            "Missing Android export diagnosis or signature")
    for run in runs:
        rt=run["runtime"]; review=rt["material_review"]
        require(review["metric_directional_surfaces"]==14 and review["projection_overrides"]==[]
                and is_digest(run["artifact_sha256"]) and is_digest(run["report_sha256"])
                and is_digest(run["runtime_log_sha256"]),"Incomplete metric surface evidence")
        # Reuse the exact selection, movement and map identity checks from the Linux gate.
        # For Android, check its physical device/renderer separately; do not mislabel it.
        if rt["os"]=="Linux":
            native_game_linux_check(data,{"runtime":rt,"pack_sha256":run["artifact_sha256"],
                                         "runtime_sha256":run["report_sha256"]})
        else:
            require(rt["model"]=="Mi 10 Pro" and "Adreno" in rt["adapter"] and rt["renderer"]=="mobile"
                    and rt["completed"] is True and rt["restored"] is True and rt["weapon_configs"]==3
                    and rt["movement_ticks"]==303 and rt["physics_hz"]==60
                    and review["enabled"] is True and review["mapped_surface_count"]==34
                    and review["preserved_surface_count"]==22 and review["material_count"]==6
                    and review["selection_sha256"]==SELECTION_SHA and is_digest(review["manifest_sha256"]),
                    "Invalid physical Android native game export")
            ids={"asphalt_road","concrete_rough","concrete_smooth","steel_plate","wood_oak","aluminum_painted"}
            selected={r["id"]:r for r in data["materials"]}
            require(len(review["textures"])==24 and {(r["id"],r["map"]) for r in review["textures"]}=={(i,k) for i in ids for k in MAPS}
                    and all(r["source_sha256"]==selected[r["id"]]["maps"][r["map"]]["sha256"] for r in review["textures"]),
                    "Android game map selection mismatch")
            require(len(rt["routes"])==3 and all(r["reached"] for r in rt["routes"])
                    and len(rt["captures"])==3 and all(is_digest(c["sha256"]) for c in rt["captures"]),
                    "Incomplete Android game route or captures")
    require(runs[0]["runtime"]["routes"]==runs[1]["runtime"]["routes"]
            and ev["tests"]["metric_box"]==119 and ev["tests"]["input_prompts"]==6,
            "Incomplete cross-platform route or regressions")
    require(len(ev["android_host_samples"])>=4 and all(s["thermal_status"]==0 and 0<s["battery_c"]<42 for s in ev["android_host_samples"]),
            "Missing or abnormal Android thermal observations")
    return {"platforms":["Linux RTX3060","Android Mi 10 Pro"],"metric_surfaces":14,"ticks":303,
            "scope":"exported local scripted movement, not full production or touch controls"}


def training_check(ev):
    runs=ev["runs"]
    require(len(runs)==2 and {r["mode"] for r in runs}=={"baseline","candidate"},
            "Missing training pair")
    for r in runs:
        require(r["completed"] is True and r["scenario_ticks"]==720
                and r["active_bots"]==3 and r["player_shots"]>0 and r["bot_shots"]>0
                and "RTX 3060" in r["adapter"] and r["renderer"]=="forward_plus"
                and r["material_review"]["enabled"]==(r["mode"]=="candidate")
                and len(r["captures"])==2 and is_digest(r["report_sha256"])
                and is_digest(r["frame_csv_sha256"]),"Invalid live training evidence")
        require(r["mode"]!="candidate" or r["material_review"]["manifest_sha256"]==SELECTION_SHA,
                "Training material selection mismatch")
    return {"runs":2,"bots_per_run":3,"scope":"live combat smoke; nonidentical outcomes/focus; exit cleanup warning under investigation"}


def assess(*,review,evidence_dir,root,quarantine,archive):
    gates={}
    def gate(name,fn,*,success="pass"):
        try:
            details=fn()
            gates[name]={"status":success,"details":details}
            return details
        except FileNotFoundError:
            gates[name]={"status":"missing","reason":"Required evidence or artifact absent"}
        except (ValueError,OSError,KeyError,TypeError,AttributeError,IndexError) as exc:
            gates[name]={"status":"invalid","reason":str(exc)}
        return None

    data=gate("exact_selection",lambda:selection(review))
    if data is not None:
        # Keep the report compact and deterministic, not a second selection manifest.
        gates["exact_selection"]["details"]={"materials":18,"sha256":SELECTION_SHA}
        gate("source_audit",lambda:source_check(root,review,data))
        gate("desktop_compression_and_pack",lambda:compressed_check(
            review,data,evidence(evidence_dir,"compressed_export")))
        gate("local_transfer",lambda:transfer_check(
            quarantine,archive,evidence(evidence_dir,"transfer"),data))
        gate("rights",lambda:rights_check(data,evidence(evidence_dir,"rights")),success="blocked")
        gate("recipient_rehearsal",lambda:recipient_check(data,evidence(evidence_dir,"recipient")))
    else:
        for name in ("source_audit","desktop_compression_and_pack","local_transfer",
                     "rights","recipient_rehearsal"):
            gates[name]={"status":"blocked","reason":"Exact final18 selection unavailable"}
    gate("arena_lab_review",lambda:arena_check(evidence(evidence_dir,"arena")))
    if data is not None:
        gate("physical_android_smoke",lambda:android_check(data,evidence(evidence_dir,"android")))
        gate("physical_android_architecture",lambda:android_architecture_check(data,evidence(evidence_dir,"android_architecture")))
        gate("native_runtime_library",lambda:native_runtime_check(data,evidence(evidence_dir,"native_runtime")))
        gate("native_game_linux",lambda:native_game_linux_check(data,evidence(evidence_dir,"native_game_linux")))
        gate("native_metric_game_cross_platform",lambda:native_metric_game_check(data,evidence(evidence_dir,"native_metric_game")))
    else:
        for name in ("physical_android_smoke","physical_android_architecture","native_runtime_library","native_game_linux","native_metric_game_cross_platform"):
            gates[name]={"status":"blocked","reason":"Exact final18 selection unavailable"}
    gate("arena_training_smoke",lambda:training_check(evidence(evidence_dir,"training")))
    gate("physical_android_gallery_60s",lambda:android_soak_check(evidence(evidence_dir,"android_soak")))
    # Current scope explicitly excludes these qualifications. Do not infer
    # device tests from import formats, or production integration from Lab tests.
    gates.update({
        "physical_rtx4070":{"status":"missing","reason":"No qualified physical RTX4070 evidence in reviewed snapshot"},
        "physical_mobile":{"status":"missing","reason":"Android gallery, architecture and exported native Arena Lab scripted route passed; sustained gameplay, touch controls, additional device and iOS remain unqualified"},
        "full_game_integration":{"status":"missing","reason":"Local Linux and Android Arena Lab exports passed scripted movement; production gameplay, streaming and multiplayer remain unqualified"},
        "owner_release_decision":{"status":"blocked","reason":"No explicit approved asset license and release decision in reviewed snapshot"},
    })
    technical=("exact_selection","source_audit","desktop_compression_and_pack","local_transfer",
               "recipient_rehearsal","arena_lab_review")
    passed=all(gates[k]["status"]=="pass" for k in technical)
    return {"schema_version":1,"contract":"material-release-readiness-v1",
            "selection_sha256":SELECTION_SHA,"technical_review_pass":passed,
            "promotion_ready":False,"publication_ready":False,
            "qualification":"Read-only pinned evidence review, not legal or artistic approval",
            "gates":gates}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("review","evidence-dir","root","quarantine","archive"):
        parser.add_argument("--"+name,required=True,type=Path)
    parser.add_argument("--report-only",action="store_true",
                        help="Return 0 for technical pass even while promotion is blocked")
    args=parser.parse_args()
    report=assess(review=args.review,evidence_dir=args.evidence_dir,root=args.root,
                  quarantine=args.quarantine,archive=args.archive)
    print(json.dumps(report,indent=2,sort_keys=True,allow_nan=False))
    if not report["technical_review_pass"]:
        return 1
    return 0 if args.report_only else 2


if __name__=="__main__":
    raise SystemExit(main())
