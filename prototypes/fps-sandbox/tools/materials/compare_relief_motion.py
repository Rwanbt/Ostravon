#!/usr/bin/env python3
"""Compare matched render poses and engine timings; not a realism score."""
import argparse
import hashlib
import json
from pathlib import Path
import math
import numpy as np
from PIL import Image

CAPS = (72, 300000, 1000000)
IDS = ("cobble_stone", "brick_red")
TIMINGS = ("gpu_ms", "cpu_ms", "frame_ms", "policy_ms")


def quantiles(values):
    a = np.sort(np.asarray(values, dtype=np.float64))
    if not len(a) or not np.isfinite(a).all():
        raise ValueError("Empty or invalid metric")
    return {f"p{p}": float(a[math.ceil(p/100*len(a))-1]) for p in (50,95,99)} | {"max":float(a[-1])}


def paired_pixels(a, b):
    if a.shape != b.shape or a.ndim != 3 or a.shape[-1] != 3:
        raise ValueError("Mismatched RGB raster")
    diff = np.abs(a.astype(np.int16)-b.astype(np.int16))
    return {"mean_abs_rgb_8bit":float(diff.mean()),
            "p95_abs_channel_8bit":int(np.searchsorted(np.cumsum(np.bincount(diff.ravel(),minlength=256)),math.ceil(.95*diff.size))),
            "fraction_pixels_any_channel_gt8":float((diff.max(axis=2)>8).mean()),
            "fraction_pixels_any_channel_gt24":float((diff.max(axis=2)>24).mean())}


def analyze(folder):
    folder=Path(folder)
    report=json.loads((folder/"results.json").read_text())
    if not report["complete"] or report["resolution"]!=[1920,1080] or report["render_scale"]!=1 or "rtx" not in report["adapter"].lower() or report["renderer"]!="forward_plus" or report.get("camera_physics_interpolation") is not False:
        raise ValueError("Incomplete or unexpected hardware run")
    samples,reps=report["samples"],report["repetitions"]
    if (samples,reps,report["warmup"]) not in ((60,1,30),(300,3,120)):
        raise ValueError("Unexpected sample contract")
    runs={}
    for run in report["runs"]:
        key=(run["id"],run["cap"],run["repetition"])
        if key in runs or key[0] not in IDS or key[1] not in CAPS or len(run["frames"])!=samples:
            raise ValueError("Invalid run matrix")
        if any(f["index"]!=i or not 72<=f["triangles"]<=key[1] for i,f in enumerate(run["frames"])):
            raise ValueError("Budget or trajectory invariant failed")
        runs[key]=run
    if set(runs)!={(m,c,r) for m in IDS for c in CAPS for r in range(1,reps+1)}:
        raise ValueError("Missing or unexpected runs")
    files={}
    for frame in report["captures"]:
        key=(frame["id"],frame["cap"],frame["index"])
        expected=f"{key[0]}_{key[1]}_{key[2]:03d}.png"
        if frame["file"]!=expected or key in files:
            raise ValueError("Invalid or duplicate capture path")
        path=folder/expected
        if not path.is_file() or path.is_symlink() or hashlib.sha256(path.read_bytes()).hexdigest()!=frame["sha256"]:
            raise ValueError("Capture hash mismatch")
        if key[0] not in IDS or key[1] not in CAPS or not 72<=frame["triangles"]<=key[1]:
            raise ValueError("Capture budget exceeded")
        files[key]=frame
    indices=range(0,samples,samples//12)
    if set(files)!={(m,c,i) for m in IDS for c in CAPS for i in indices}:
        raise ValueError("Missing matched poses")
    def load(frame):
        with Image.open(folder/frame["file"]) as im:
            if im.size!=(1920,1080):
                raise ValueError("Wrong render size")
            return np.asarray(im.convert("RGB"))
    result={"qualification":"hardware trajectory diagnostic; no absolute realism score or dense temporal validation",
            "source_sha256":hashlib.sha256((folder/"results.json").read_bytes()).hexdigest(),
            "adapter":report["adapter"],"resolution":report["resolution"],"samples":samples,"repetitions":reps,
            "warmup":report["warmup"],"revisions":report["revisions"],"materials":{}}
    for mid in IDS:
        summary={}
        for cap in CAPS:
            group=[runs[mid,cap,r] for r in range(1,reps+1)]
            frames=[f for run in group for f in run["frames"]]
            metrics={}
            for name in TIMINGS+("triangles","visible_draws","shadow_draws","engine_mib"):
                valid=[f[name] for f in frames if f[name] is not None and (name not in ("gpu_ms","cpu_ms") or f[name]>0)]
                metrics[name]={"valid":len(valid),**quantiles(valid)} if valid else {"valid":0}
            radius_steps=[abs(b["far_radius"]-a["far_radius"]) for run in group for a,b in zip(run["frames"],run["frames"][1:])]
            summary[str(cap)]={"timings":metrics,"largest_radius_step_m":max(radius_steps),"geometry_frame_fraction":sum(f["active_tiles"]>0 for f in frames)/len(frames),
                "radius_m":quantiles([f["far_radius"] for f in frames]),"per_run_gpu_p95":[r["summary"]["gpu_ms"]["p95"] for r in group]}
        for cap in CAPS[1:]:
            comparisons=[]
            for i in indices:
                base,case=files[mid,72,i],files[mid,cap,i]
                if any(files[mid,cap,i]["triangles"]!=runs[mid,cap,r]["frames"][i]["triangles"]
                       or abs(files[mid,cap,i]["far_radius"]-runs[mid,cap,r]["frames"][i]["far_radius"])>1e-6
                       for r in range(1,reps+1)):
                    raise ValueError("Capture policy differs from timing replay")
                if case["position"]!=base["position"]:
                    raise ValueError("Capture pose mismatch")
                a,b=load(base),load(case)
                # Center crop reported independently, not chosen after looking.
                comparison={"index":i,"active_tiles":case["active_tiles"],"triangles":case["triangles"],
                            "full":paired_pixels(a,b),"central":paired_pixels(a[270:810,480:1440],b[270:810,480:1440])}
                comparisons.append(comparison)
            summary[str(cap)]["matched_pose_differences"]=comparisons
            summary[str(cap)]["max_pose_full_mean_abs_rgb"]=max(x["full"]["mean_abs_rgb_8bit"] for x in comparisons)
            summary[str(cap)]["max_pose_full_fraction_gt8"]=max(x["full"]["fraction_pixels_any_channel_gt8"] for x in comparisons)
            summary[str(cap)]["max_pose_central_mean_abs_rgb"]=max(x["central"]["mean_abs_rgb_8bit"] for x in comparisons)
        result["materials"][mid]=summary
    return result


def analyze_crossing(folder):
    folder=Path(folder)
    source=folder/"results.json"
    r=json.loads(source.read_text())
    if r["resolution"]!=[640,360] or r["renderer"]!="forward_plus" or "rtx" not in r["adapter"].lower() or r["frames_per_case"]!=61:
        raise ValueError("Unexpected crossing contract")
    cases={}
    for c in r["cases"]:
        key=(c["id"],c["cap"])
        if key in cases or key[0] not in IDS or key[1] not in (72,300000) or len(c["frames"])!=61:
            raise ValueError("Invalid crossing case")
        for i,f in enumerate(c["frames"]):
            expected=f"{key[0]}_{key[1]}_{i:03d}.png"
            if f["index"]!=i or f["file"]!=expected or not 72<=f["triangles"]<=key[1]:
                raise ValueError("Invalid crossing frame")
            path=folder/expected
            if not path.is_file() or path.is_symlink() or hashlib.sha256(path.read_bytes()).hexdigest()!=f["sha256"]:
                raise ValueError("Crossing capture hash mismatch")
        cases[key]=c
    if set(cases)!={(m,c) for m in IDS for c in (72,300000)}:
        raise ValueError("Missing crossing case")
    result={"qualification":"dense fixed-pose crossing; screen-coordinate residual changes are not optical flow or absolute flicker metrics",
            "source_sha256":hashlib.sha256(source.read_bytes()).hexdigest(),"adapter":r["adapter"],"resolution":r["resolution"],
            "frames_per_case":61,"materials":{}}
    for mid in IDS:
        a,b=cases[mid,72],cases[mid,300000]
        if a["revision"]!=b["revision"]:
            raise ValueError("Mismatched crossing revisions")
        records=[]
        previous=None
        for fa,fb in zip(a["frames"],b["frames"]):
            with Image.open(folder/fa["file"]) as ia, Image.open(folder/fb["file"]) as ib:
                if ia.size!=(640,360) or ib.size!=ia.size:
                    raise ValueError("Wrong crossing render size")
                x,y=np.asarray(ia.convert("RGB")),np.asarray(ib.convert("RGB"))
                residual=y.astype(np.int16)-x.astype(np.int16)
                row={"index":fb["index"],"active_tiles":fb["active_tiles"],"triangles":fb["triangles"],"far_radius":fb["far_radius"],
                     "matched":paired_pixels(x,y)}
                if previous is not None:
                    change=np.abs(residual-previous)
                    row["residual_step_mean_abs_8bit"]=float(change.mean())
                    row["residual_step_fraction_pixels_gt8"]=float((change.max(axis=2)>8).mean())
                previous=residual
                records.append(row)
        if records[30]["active_tiles"]!=0 or records[30]["triangles"]!=72:
            raise ValueError("Exact four-way tie did not fall back to planes")
        result["materials"][mid]={"frames":records,"tie":records[30],
            "peak_matched_mean_abs_rgb":max(x["matched"]["mean_abs_rgb_8bit"] for x in records),
            "peak_residual_step_mean_abs_rgb":max(x["residual_step_mean_abs_8bit"] for x in records[1:]),
            "peak_residual_step_fraction_pixels_gt8":max(x["residual_step_fraction_pixels_gt8"] for x in records[1:]),
            "active_counts":sorted(set(x["active_tiles"] for x in records))}
    return result


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("folder",type=Path)
    p.add_argument("output",type=Path)
    p.add_argument("--crossing",action="store_true",help="Analyze the dense crossing diagnostic instead of timings")
    args=p.parse_args()
    result=analyze_crossing(args.folder) if args.crossing else analyze(args.folder)
    with args.output.open("x") as f:
        json.dump(result,f,indent=2,sort_keys=True)
        f.write("\n")
