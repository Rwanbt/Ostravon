"""Review-only plain mineral RGB -> bounded PBR maps. No promotion or GPU.

The supplied RGB is a generated swatch, not a measured reflectance/height scan.
Use contiguous overscan blending in linear light and a physically scaled,
band-limited micro-height estimate. Never turn broad pigment into relief.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tempfile

import numpy as np
from PIL import Image, __version__ as PIL_VERSION

from audit_family_rgb_batch import require, safe_path, sha
from prepare_generated_plaster import linear, srgb, overlap_axis, quantize, seam_metrics
from original_pbr import normal_from_height
from prepare_native_4k import seam_metrics_bounded

PROJECT = Path(__file__).resolve().parents[2]
SIZE = 1024
SOURCE_SIZE = 1152
CONTRACT = "realism-rgb-review-v1"
# tile metres, full height range metres, fine/coarse Gaussian sigma metres,
# roughness base and bounded variation. Actual height excursion <=44% of range.
SPECS = {
    "clay_plain": (0.4, .0008, .00035, .0025, .82, .045),
    "concrete_fine": (1.2, .0012, .0008, .0045, .87, .04),
    "concrete_cast": (1.2, .0016, .0008, .0055, .84, .045),
    "mortar_lime": (0.4, .0009, .00035, .0025, .90, .035),
}
LUMA = np.array([.2126,.7152,.0722],dtype=np.float32)


def periodic_albedo(rgb,size=SIZE):
    require(rgb.dtype==np.uint8 and rgb.shape==(size+128,size+128,3),
            "Expected RGB8 swatch with 128px overscan")
    a=linear(rgb.astype(np.float32)/255)
    # Leave broad pigment in albedo. Only feather the contiguous overlapping
    # neighbourhood in linear light; no mirror tiling or false uniformity.
    return overlap_axis(overlap_axis(a,size,1),size,0)


def bandpass(lum,tile,fine,coarse):
    """Circular difference of Gaussian lowpasses, in physical metre units.

    DC and slow pigment are strongly suppressed; high-frequency pixel noise
    is also attenuated. No synthetic noise, random pores or painted cracks.
    """
    require(lum.ndim==2 and lum.shape[0]==lum.shape[1],"Expected square luminance")
    n=lum.shape[0]
    fy=np.fft.fftfreq(n,d=tile/n)[:,None]
    fx=np.fft.rfftfreq(n,d=tile/n)[None,:]
    r2=fx*fx+fy*fy
    window=np.exp(-2*np.pi**2*fine*fine*r2)-np.exp(-2*np.pi**2*coarse*coarse*r2)
    window[0,0]=0
    return np.fft.irfft2(np.fft.rfft2(lum)*window,s=lum.shape,axes=(0,1)).astype(np.float32)


def build_maps(mid,rgb):
    require(mid in SPECS,"Unknown review material")
    tile,relief,fine,coarse,rough_base,rough_variation=SPECS[mid]
    a=periodic_albedo(rgb)
    lum=a @ LUMA
    signal=bandpass(lum,tile,fine,coarse)
    # Fixed floor avoids amplifying weak/noisy sources into strong relief.
    scale=max(float(np.percentile(np.abs(signal),95)),.018)
    normalized=np.tanh(signal/scale)
    delta=.22*normalized
    # Bound actual slopes (central differences matching normal derivation).
    dx=(np.roll(delta,-1,1)-np.roll(delta,1,1))*relief/(2*tile/SIZE)
    dy=(np.roll(delta,-1,0)-np.roll(delta,1,0))*relief/(2*tile/SIZE)
    slopes=np.hypot(dx,dy)
    gain=min(1.,.32/max(float(np.percentile(slopes,99)),1e-8),
             .75/max(float(slopes.max()),1e-8))
    h16=quantize(.5+delta*gain,16)
    h=h16.astype(np.float32)/65535
    normal=normal_from_height(h,[tile,tile],relief)
    # Dielectric mineral. Conservative AO near unity; do not bake broad
    # shadows or assign metal to dark pigment. Variation follows fine detail.
    rough=np.clip(rough_base+rough_variation*np.abs(normalized),.75,.97)
    ao=1-.025*np.maximum(-normalized,0)
    maps={"albedo.png":quantize(srgb(a)),
          "normal.png":quantize(normal*.5+.5),
          "orm.png":quantize(np.stack((ao,rough,np.zeros_like(ao)),axis=-1)),
          "depth.png":quantize(1-h),"height16.png":h16}
    metrics={"micro_band_sigma_m":[fine,coarse],"signal_p95_linear":float(np.percentile(np.abs(signal),95)),
             "height_gain":gain,"height_peak_to_peak_m":float(np.ptp(h)*relief),
             "height_rms_m":float(np.std(h)*relief),
             "slope_p99":float(np.percentile(np.hypot(normal[...,0],normal[...,1])/normal[...,2],99)),
             "slope_max":float(np.max(np.hypot(normal[...,0],normal[...,1])/normal[...,2]))}
    require(metrics["height_peak_to_peak_m"]<=.441*relief and
            metrics["slope_p99"]<=.321 and metrics["slope_max"]<=.751,
            "Metric relief bound exceeded")
    return maps,metrics


def seam_gate(maps):
    metrics={}
    for name,value in maps.items():
        metrics[name]=(seam_metrics_bounded(value) if value.dtype==np.uint8
                       else seam_metrics(value.astype(np.float32)/65535))
    def ok(axis,edge,ratio):
        return axis[ratio]<=1.5 if axis[ratio] is not None else axis[edge]==0
    passed=all(ok(m,"edge_p95","ratio") and ok(m,"gradient_edge_p95","gradient_ratio")
               for axes in metrics.values() for m in axes.values())
    return metrics,passed


def source_data(source,mid):
    path=safe_path(source/(mid+".png"),max_bytes=16*1024*1024)
    provenance=safe_path(source/(mid+".json"),max_bytes=128*1024)
    raw=provenance.read_bytes()
    info=json.loads(raw)
    digest=sha(path)
    require(isinstance(info,dict) and info.get("id")==mid and
            info.get("size")==[SOURCE_SIZE,SOURCE_SIZE] and
            info.get("source_sha256")==digest and info.get("prompt_variant")=="realism" and
            info.get("review_status")=="unreviewed" and
            isinstance(info.get("origin"),str) and bool(info["origin"].strip()),
            "Source provenance mismatch")
    with Image.open(path) as im:
        require(im.format=="PNG" and im.mode=="RGB" and im.size==(SOURCE_SIZE,SOURCE_SIZE)
                and not im.info.get("icc_profile"),"Expected untagged RGB8 1152 PNG")
        rgb=np.array(im)
    require(float(rgb.std())>=2.,"Degenerate source")
    return path,raw,digest,rgb


def prepare(source,output,ids=tuple(SPECS),*,project=PROJECT):
    project=Path(project).absolute()
    source=Path(source).absolute()
    output=Path(output).absolute()
    safe_path(source,directory=True)
    godot=project/".godot"
    safe_path(godot,directory=True)
    require(output.parent==godot and output.name.startswith("realism-rgb-review-")
            and not output.exists() and not output.is_symlink(),
            "Use fresh .godot/realism-rgb-review-* output")
    require(ids and len(ids)<=len(SPECS) and len(set(ids))==len(ids)
            and all(mid in SPECS for mid in ids),"Invalid explicit review IDs")
    # Validate all inputs before creating any output.
    inputs={mid:source_data(source,mid) for mid in ids}
    reports=[]
    # Reserve the exact output path exclusively; failure removes only our
    # directory, never source or existing review. Root manifest written last.
    output.mkdir()
    try:
        for mid in sorted(ids):
            path,raw,digest,rgb=inputs[mid]
            maps,details=build_maps(mid,rgb)
            seams,passed=seam_gate(maps)
            require(passed,"Seam gate failed: "+mid+" "+json.dumps(seams,sort_keys=True))
            target=output/mid
            target.mkdir()
            shutil.copyfile(path,target/"original.png")
            require(sha(target/"original.png")==digest and sha(path)==digest,
                    "Source changed during copy")
            (target/"provenance.json").write_bytes(raw)
            provenance_sha=hashlib.sha256(raw).hexdigest()
            require(sha(source/(mid+".json"))==provenance_sha,"Provenance changed")
            for name,value in maps.items():
                Image.fromarray(value).save(target/name)
            tile,relief,*_=SPECS[mid]
            report={"schema_version":1,"contract":CONTRACT,"id":mid,
                    "status":"review_only","pattern":"organic","source_sha256":digest,
                    "provenance_sha256":provenance_sha,"source_size":[SOURCE_SIZE]*2,
                    "runtime_size":[SIZE]*2,"tile_meters":[tile,tile],"relief_m":relief,
                    "micro_height":details,"seam_metrics":seams,"provisional_seam_gate":True,
                    "rights":"Unverified; source provenance preserved; no publication or promotion",
                    "qualification":"Generated RGB; inferred micro-height and conservative dielectric ORM, not measured PBR",
                    "recipe_sha256":sha(Path(__file__)),
                    "tool_versions":{"numpy":np.__version__,"pillow":PIL_VERSION},
                    "files":{p.name:sha(p) for p in sorted(target.iterdir())}}
            (target/"manifest.json").write_text(json.dumps(report,indent=2,sort_keys=True,allow_nan=False)+"\n")
            reports.append({"id":mid,"manifest_sha256":sha(target/"manifest.json"),
                            "source_sha256":digest,"provenance_sha256":provenance_sha,
                            "tile_meters":[tile,tile],"relief_m":relief})
        root={"schema_version":1,"contract":CONTRACT,"completed":True,"review_only":True,
              "promotion_ready":False,"materials":reports}
        (output/"review_manifest.json").write_text(json.dumps(root,indent=2,sort_keys=True)+"\n")
        return root
    except Exception:
        shutil.rmtree(output)
        raise


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",type=Path,required=True)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--ids",nargs="+",choices=tuple(SPECS),default=list(SPECS))
    args=parser.parse_args()
    try:
        print(json.dumps(prepare(args.source,args.out,args.ids),indent=2,sort_keys=True))
    except (ValueError,OSError,TypeError,KeyError) as exc:
        parser.exit(1,str(exc)+"\n")


if __name__=="__main__":
    main()
