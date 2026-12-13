#!/usr/bin/env python3
"""Compare imported base mip pixels, not renderer filtering or photorealism."""
import argparse
import json
from pathlib import Path
import numpy as np
from PIL import Image
from audit_material_detail import luminance, stats
from build_originals import ASSETS, sha


def unit_normal(x):
    # RGTC stores XY only. Reconstruct positive Z before measuring angles.
    xy=x[...,:2].astype(np.float64)/127.5-1
    z=np.sqrt(np.maximum(0,1-np.sum(xy*xy,axis=-1)))
    n=np.concatenate((xy,z[...,None]),axis=-1)
    return n/np.maximum(np.linalg.norm(n,axis=-1,keepdims=True),1e-8)


def compare(original, imported, kind):
    if original.shape!=imported.shape:
        raise ValueError("Readback dimensions differ")
    d=imported.astype(np.float32)-original.astype(np.float32)
    result={"mean_abs_channel_error_8bit":np.mean(np.abs(d),axis=(0,1)).tolist(),
            "rmse_channel_8bit":np.sqrt(np.mean(d*d,axis=(0,1))).tolist()}
    if kind=="albedo":
        a,b=luminance(original),luminance(imported)
        result["linear_luma_rmse"]=float(np.sqrt(np.mean((a-b)**2)))
        result["source_detail"]=stats(a);result["imported_detail"]=stats(b)
    if kind=="normal":
        angle=np.degrees(np.arccos(np.clip(np.sum(unit_normal(original)*unit_normal(imported),axis=-1),-1,1)))
        # The blue component is not stored by RGTC and must not be reported
        # as a compression error.
        result["mean_abs_xy_error_8bit"]=result.pop("mean_abs_channel_error_8bit")[:2]
        result["rmse_xy_8bit"]=result.pop("rmse_channel_8bit")[:2]
        result["normal_angle_deg"]={"mean":float(angle.mean()),"p95":float(np.percentile(angle,95)),"max":float(angle.max())}
        result["normal_convention"]="positive Z reconstructed from XY for both; RGB error not meaningful for RGTC B"
    return result


def run(folder,output):
    folder=Path(folder);output=Path(output)
    if output.exists():raise ValueError("Output must be new")
    r=json.loads((folder/"readback.json").read_text())
    for key,entry in r["maps"].items():
        if entry["status"]!="ok":continue
        material,kind=key.rsplit("_",1)
        if material not in ("brick_red","cobble_stone","plaster_aged") or kind not in ("albedo","normal","orm"):
            raise ValueError("Unknown probe map")
        source=ASSETS/"library"/material/(kind+".png")
        captured=folder/(key+".png")
        with Image.open(source) as a,Image.open(captured) as b:
            entry["comparison"]=compare(np.asarray(a.convert("RGB")),np.asarray(b.convert("RGB")),kind)
        entry["source_sha256"]=sha(source);entry["readback_sha256"]=sha(captured)
    r["qualification"]="diagnostic_only"
    r["warning"]="Imported base mip readback only, software Vulkan; not proof of actual screen sharpness, realism or RTX performance."
    output.write_text(json.dumps(r,indent=2,sort_keys=True)+"\n")
    return r


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("folder",type=Path);p.add_argument("output",type=Path)
    a=p.parse_args();r=run(a.folder,a.output)
    for k,v in r["maps"].items():
        if v["status"]!="ok":print(k,v["status"]);continue
        c=v["comparison"]
        print(k,"RMSE",np.round(c.get("rmse_channel_8bit",c.get("rmse_xy_8bit")),3),"angle p95",c.get("normal_angle_deg",{}).get("p95"))
