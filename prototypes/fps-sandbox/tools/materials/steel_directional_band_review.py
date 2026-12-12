"""CPU-only steel periodic-band review; never stages or promotes materials.

Axis profiles quantify spatially coherent bands, not a physical BRDF.
Remove only low-frequency axis means (1–12 cycles/tile, tapered above 8).
Normals and derived geometry remain byte-identical.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import tempfile

import numpy as np
from PIL import Image

from audit_family_rgb_batch import safe_path, inspect_candidate
from directional_albedo_review import lowpass, _project
from prepare_generated_plaster import linear, srgb, quantize
from prepare_native_4k import seam_metrics_bounded
from refine_rgb_perceptual import LUMA, _seam_ok

PROJECT = Path(__file__).resolve().parents[2]
REVISION = "refinedrgb_330a544fec26"
MANIFEST_SHA = "330a544fec2648b936087ad820e0f4ddf9b545351e3d9b07ae73e8eb05a7e6ca"
PARENT = PROJECT / "assets/materials/source/candidates/steel_plate" / REVISION
FILES = {"albedo.png","normal.png","orm.png","depth.png","height16.png","original.png"}
MAPS = ("albedo.png","normal.png","orm.png")
MODES = ("albedo","roughness","combined")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def axis_band(a):
    """Zero-mean separable periodic broad profile; U=columns, V=rows."""
    profiles = []
    for axis in (0,1):
        p = a.mean(axis=axis)
        p -= p.mean()
        f = np.arange(len(p)//2+1)
        taper = .5+.5*np.cos(np.pi*np.clip((f-8)/4,0,1))
        profiles.append(np.fft.irfft(np.fft.rfft(p)*taper,n=len(p)))
    return profiles


def _ratio(a,b):
    return float(a/b) if b>1e-12 else None


def _scalar(a):
    u,v = axis_band(a)
    fine = a-lowpass(a,12,24)
    peaks = {}
    for label,axis in (("u",0),("v",1)):
        p = a.mean(axis=axis)
        amp = np.abs(np.fft.rfft(p-p.mean()))/len(p)
        peaks[label] = [{"cycles_per_tile":int(i),"half_amplitude":float(amp[i]),
                         "period_m":.5/int(i)} for i in np.argsort(amp[1:64])[-5:][::-1]+1]
    return {"mean":float(a.mean()),"std":float(a.std()),"broad_u_std":float(u.std()),
            "broad_v_std":float(v.std()),"fine_std":float(fine.std()),
            "fine_gradient_u_rms":float(np.sqrt(np.mean((fine-np.roll(fine,1,1))**2))),
            "fine_gradient_v_rms":float(np.sqrt(np.mean((fine-np.roll(fine,1,0))**2))),
            "axis_peaks":peaks}


def _validate(maps):
    if set(maps)!=set(MAPS):
        raise ValueError("Expected three RGB maps")
    a=maps["albedo.png"]
    if not isinstance(a,np.ndarray) or a.ndim!=3 or not 128<=a.shape[0]<=2048 or a.shape[0]!=a.shape[1]:
        raise ValueError("Expected bounded square image")
    for k in MAPS:
        if not isinstance(maps[k],np.ndarray) or maps[k].shape!=(a.shape[0],a.shape[0],3) or maps[k].dtype!=np.uint8:
            raise ValueError("Invalid RGB8 map "+k)


def diagnose(maps):
    _validate(maps)
    lum=linear(maps["albedo.png"].astype(np.float64)/255)@LUMA
    rough=maps["orm.png"][:,:,1].astype(np.float64)/255
    normal=maps["normal.png"].astype(np.float64)/127.5-1
    return {"albedo":_scalar(lum),"roughness":_scalar(rough),
            "normal_x":_scalar(normal[:,:,0]),"normal_y":_scalar(normal[:,:,1]),
            "normal_z":_scalar(normal[:,:,2]),
            "normal_xy_energy":_scalar(np.sum(normal[:,:,:2]**2,axis=2)),
            "seams":{k:seam_metrics_bounded(maps[k]) for k in MAPS},
            "ramp":{"tile_m":.5,"local_face_m":[8.65,2.9],"u_repeats":17.3,"v_repeats":5.8,
                    "qualification":"Metric top face; not a screen-space measurement."}}


def _fine_gate(a,b):
    fa,fb = [x-lowpass(x,12,24) for x in (a,b)]
    sa,sb = float(fa.std()),float(fb.std())
    ratio=_ratio(sb,sa)
    corr=_ratio(np.mean(fa*fb),sa*sb)
    if ratio is None or corr is None or not .95<=ratio<=1.05 or corr<.98:
        return False
    for axis in (0,1):
        ga,gb=[np.sqrt(np.mean((x-np.roll(x,1,axis))**2)) for x in (fa,fb)]
        if ga>1e-12 and not .95<=gb/ga<=1.05:
            return False
    return True


def _broad_gate(a,b):
    aa,bb=axis_band(a),axis_band(b)
    return all(y.std()<=x.std()*1.02+1e-6 for x,y in zip(aa,bb)) and sum(y.std()**2 for y in bb)<.90*sum(x.std()**2 for x in aa)


def refine(maps,mode="combined"):
    """Independent copy, bounded correction; reject when a requested gate fails."""
    _validate(maps)
    if mode not in MODES or any(not _seam_ok(seam_metrics_bounded(maps[k])) for k in MAPS):
        raise ValueError("Invalid mode or parent seam gate")
    out={k:v.copy() for k,v in maps.items()}
    details={}
    if mode in ("albedo","combined"):
        rgb=linear(maps["albedo.png"].astype(np.float64)/255)
        a=rgb@LUMA
        if a.mean()<=1e-12:
            raise ValueError("No albedo signal")
        u,v=axis_band(a)
        chroma=rgb.mean((0,1))/a.mean()
        for strength in (.8,.6,.4,.2):
            delta=_project(-strength*(u[None,:]+v[:,None]),rgb,chroma,.025)
            candidate=quantize(srgb(rgb+delta[:,:,None]*chroma))
            crgb=linear(candidate.astype(np.float64)/255)
            b=crgb@LUMA
            if (_fine_gate(a,b) and _broad_gate(a,b) and _seam_ok(seam_metrics_bounded(candidate))
                    and np.max(np.abs(crgb.mean((0,1))-rgb.mean((0,1))))<=.0005
                    and np.max(np.abs(b-a))<=.029):
                out["albedo.png"]=candidate
                details["albedo"]={"strength":strength,"max_linear_luma_delta":float(np.max(np.abs(b-a)))}
                break
        else:
            raise ValueError("No bounded albedo correction passed gates")
    if mode in ("roughness","combined"):
        parent=maps["orm.png"]
        a=parent[:,:,1].astype(np.float64)/255
        u,v=axis_band(a)
        for strength in (.8,.6,.4,.2):
            candidate=parent.copy()
            delta=np.clip(-strength*(u[None,:]+v[:,None]),-.025,.025)
            candidate[:,:,1]=quantize(np.clip(a+delta,64/255,115/255))
            b=candidate[:,:,1].astype(np.float64)/255
            if (_fine_gate(a,b) and _broad_gate(a,b) and _seam_ok(seam_metrics_bounded(candidate))
                    and abs(b.mean()-a.mean())<=.0005 and np.max(np.abs(b-a))<=.029):
                out["orm.png"]=candidate
                details["roughness"]={"strength":strength,"max_delta":float(np.max(np.abs(b-a)))}
                break
        else:
            raise ValueError("No bounded roughness correction passed gates")
    return out,details


def load_parent():
    record=inspect_candidate(PARENT,"equipment","steel_plate")
    raw=safe_path(PARENT/"manifest.json",max_bytes=262144).read_bytes()
    if sha(raw)!=MANIFEST_SHA or record["manifest_sha256"]!=MANIFEST_SHA:
        raise ValueError("Pinned parent mismatch")
    manifest=json.loads(raw)
    if set(manifest["files"])!=FILES or manifest["tile_meters"]!=[.5,.5] or manifest["pattern"]!="directional":
        raise ValueError("Parent contract mismatch")
    data={k:safe_path(PARENT/k).read_bytes() for k in FILES}
    if any(sha(v)!=manifest["files"][k] for k,v in data.items()):
        raise ValueError("Parent bytes mismatch")
    maps={}
    for k in MAPS:
        with Image.open(io.BytesIO(data[k])) as im:
            if im.mode!="RGB" or im.size!=(1024,1024):
                raise ValueError("Unexpected parent raster")
            maps[k]=np.array(im)
    return manifest,data,maps


def review(output=None,mode="combined"):
    manifest,data,maps=load_parent()
    report={"id":"steel_plate","parent_revision":REVISION,"parent_manifest_sha256":MANIFEST_SHA,
            "parent_files":manifest["files"],"source_sha256":manifest["source_sha256"],
            "qualification":"CPU artistic review only; not measured PBR or proof of screen-space band causality.",
            "before":diagnose(maps)}
    if output is None:
        return report
    output=Path(output).absolute()
    godot=PROJECT/".godot"
    safe_path(godot,directory=True)
    if output.parent!=godot or not output.name.startswith("steel_directional_band_review_") or output.exists() or output.is_symlink():
        raise ValueError("Expected fresh direct .godot/steel_directional_band_review_* directory")
    result,details=refine(maps,mode)
    report.update(mode=mode,correction=details,after=diagnose(result),review_only=True,
                  recipe_sha256=sha(Path(__file__).read_bytes()))
    with tempfile.TemporaryDirectory(dir=godot) as tmp:
        folder=Path(tmp)/"review";folder.mkdir()
        changed=[]
        for k in sorted(FILES):
            if k in result and not np.array_equal(result[k],maps[k]):
                Image.fromarray(result[k]).save(folder/k)
                changed.append(k)
            else:
                (folder/k).write_bytes(data[k])
        report["files"]={k:sha((folder/k).read_bytes()) for k in FILES}
        report["changed_maps"]=changed
        if sha(safe_path(PARENT/"manifest.json").read_bytes())!=MANIFEST_SHA or any(sha(safe_path(PARENT/k).read_bytes())!=manifest["files"][k] for k in FILES):
            raise ValueError("Parent changed during review")
        (folder/"review.json").write_text(json.dumps(report,indent=2,sort_keys=True,allow_nan=False)+"\n")
        if output.exists() or output.is_symlink():
            raise ValueError("Output appeared")
        folder.rename(output)
    return report


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--out",type=Path)
    p.add_argument("--mode",choices=MODES,default="combined")
    args=p.parse_args()
    try:
        print(json.dumps(review(args.out,args.mode),allow_nan=False))
    except (ValueError,OSError) as exc:
        p.exit(1,str(exc)+"\n")
