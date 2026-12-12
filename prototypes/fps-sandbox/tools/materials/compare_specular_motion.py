#!/usr/bin/env python3
"""Matched raster residual diagnostic; 2x unfiltered reference is not ground truth."""
import argparse
import hashlib
import json
from pathlib import Path
import numpy as np
from PIL import Image
from audit_original_rgb_sources import EXPECTED

PASSES = (("baseline",1),("filtered",1),("control",1),("baseline",2))


def downsample(rgb):
    if rgb.ndim != 3 or rgb.shape[2] != 3 or rgb.shape[0]%2 or rgb.shape[1]%2:
        raise ValueError("Expected even RGB dimensions")
    x=rgb.astype(np.float32)/255
    linear=np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4)
    h,w=linear.shape[:2]
    avg=linear.reshape(h//2,2,w//2,2,3).mean(axis=(1,3))
    return np.where(avg<=.0031308,avg*12.92,1.055*avg**(1/2.4)-.055)*255


def rms(x):
    return float(np.sqrt(np.mean(np.square(x,dtype=np.float64))))


def analyze(folder, allow_fixture=False):
    folder=Path(folder)
    source=folder/"results.json"
    r=json.loads(source.read_text())
    if not r["complete"] or r["renderer"]!="forward_plus" or "rtx" not in r["adapter"].lower() or r["material"] not in ("brick_red","cobble_stone"):
        raise ValueError("Invalid run")
    if r["fixture"] and not allow_fixture:
        raise ValueError("Fixture results require opt-in")
    if not r["fixture"] and (r["stress"] or r["source_sha256"]!=EXPECTED[r["material"]]):
        raise ValueError("Unexpected original source")
    if r["frames"]!=24 or r["pixel_step"]!=.25 or r["low_resolution"]!=[640,360] or r["view_height_m"]!=1.8:
        raise ValueError("Wrong trajectory")
    cases={}
    for c in r["captures"]:
        key=(c["pass"],c["scale"],c["index"])
        name=f"{key[0]}_{key[1]}x_{key[2]:03d}.png"
        if key in cases or c["file"]!=name or (key[0],key[1]) not in PASSES or not 0<=key[2]<24:
            raise ValueError("Unexpected capture")
        path=folder/name
        if not path.is_file() or path.is_symlink() or hashlib.sha256(path.read_bytes()).hexdigest()!=c["sha256"]:
            raise ValueError("Capture integrity failure")
        cases[key]=c
    if set(cases)!={(p,s,i) for p,s in PASSES for i in range(24)}:
        raise ValueError("Incomplete matrix")
    def load(p,s,i):
        c=cases[p,s,i]
        with Image.open(folder/c["file"]) as im:
            if im.size!=(640*s,360*s):
                raise ValueError("Wrong capture size")
            return np.asarray(im.convert("RGB"),dtype=np.float32)
    rows=[]
    previous=None
    for i in range(24):
        if len({cases[p,s,i]["camera"] for p,s in PASSES})!=1:
            raise ValueError("Pose mismatch")
        a,b,c,h=(load(p,s,i) for p,s in PASSES)
        ref=downsample(h)
        # Exclude margins uniformly, including any resampling boundary.
        crop=np.s_[16:-16,16:-16,:]
        a,b,c,ref=(x[crop] for x in (a,b,c,ref))
        ra,rb=a-ref,b-ref
        row={"index":i,"control_max":float(np.max(np.abs(a-c))),
             "filter_mean_abs":float(np.abs(a-b).mean()),
             "baseline_reference_rmse":rms(ra),"filtered_reference_rmse":rms(rb)}
        if previous is not None:
            row["baseline_residual_step_rmse"]=rms(ra-previous[0])
            row["filtered_residual_step_rmse"]=rms(rb-previous[1])
        previous=(ra,rb)
        rows.append(row)
    result={"qualification":"native planar subpixel pan; display-linear 2x unfiltered downsample is a proxy, not a physical reference or optical-flow compensated flicker score",
            "source_report_sha256":hashlib.sha256(source.read_bytes()).hexdigest(),
            "material":r["material"],"fixture":r["fixture"],"stress":r["stress"],"adapter":r["adapter"],
            "control_exact":all(x["control_max"]==0 for x in rows),"rows":rows}
    for key in ("baseline_reference_rmse","filtered_reference_rmse","baseline_residual_step_rmse","filtered_residual_step_rmse","filter_mean_abs"):
        result[key+"_mean"]=float(np.mean([x[key] for x in rows if key in x]))
    return result


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("folder",type=Path);p.add_argument("output",type=Path)
    p.add_argument("--allow-fixture",action="store_true")
    a=p.parse_args()
    result=analyze(a.folder,a.allow_fixture)
    with a.output.open("x") as f:
        json.dump(result,f,indent=2,sort_keys=True);f.write("\n")
    raise SystemExit(int(not result["control_exact"]))
