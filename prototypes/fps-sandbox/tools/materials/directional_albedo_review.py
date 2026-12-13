"""Isolated CPU review of residual directional albedo modulation (not a staging recipe).

Band-limited periodic decomposition separates frequencies below 32 cycles/tile
from the actual weave carrier (observed near 60–130 cycles/tile). Correct
brightness and slowly varying weave contrast independently, without replacing,
resampling or phase-shifting the weave. Only albedo bytes may change.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import shutil
import tempfile

import numpy as np
from PIL import Image

from prepare_generated_plaster import linear, srgb, quantize
from prepare_native_4k import seam_metrics_bounded
from refine_rgb_perceptual import LUMA, _seam_ok

PROJECT = Path(__file__).resolve().parents[2]
ROOT = PROJECT / "assets/materials/source/candidates"
TARGETS = {
    "carbon_composite": ("refinedrgb_9c4421a887be", "9c4421a887be16a7d23fd91014300adb2434874092b3e872a4143fecf9d88adb"),
    "fabric_technical": ("refinedrgb_e91dd70d8359", "e91dd70d83599e1fb1837638e9c7b160e512c3bb1d7be39d8aca6e395e5537e6"),
}
FILES = {"albedo.png", "normal.png", "orm.png", "height16.png", "depth.png", "original.png"}
EPS = 1e-12


def sha(data):
    return hashlib.sha256(data).hexdigest()


def lowpass(a, start, stop):
    """Raised-cosine spectral window, exact zero above stop cycles/tile."""
    h, w = a.shape
    f = np.hypot(np.fft.fftfreq(h)[:, None]*h, np.fft.rfftfreq(w)[None, :]*w)
    t = np.clip((f-start)/(stop-start), 0., 1.)
    transfer = .5 + .5*np.cos(np.pi*t)
    return np.fft.irfft2(np.fft.rfft2(a)*transfer, s=(h,w), axes=(0,1))


def components(lum):
    broad = lowpass(lum, 6, 12)
    base = lowpass(lum, 20, 32)
    fine = lum - base
    envelope = np.sqrt(np.maximum(lowpass(fine*fine, 6, 16), EPS))
    return broad, base-broad, fine, envelope


def _project(raw, rgb, chroma, bound):
    """Zero-mean additive correction within per-pixel gamut and amplitude."""
    lo, hi = np.full(raw.shape, -bound), np.full(raw.shape, bound)
    for c, scale in enumerate(chroma):
        if scale > EPS:
            lo = np.maximum(lo, -rgb[:,:,c]/scale)
            hi = np.minimum(hi, (1-rgb[:,:,c])/scale)
    left, right = float(np.min(raw-hi)), float(np.max(raw-lo))
    for _ in range(32):
        m = (left+right)*.5
        if np.clip(raw-m, lo, hi).mean() > 0:
            left = m
        else:
            right = m
    return np.clip(raw-(left+right)*.5, lo, hi)


def _ratio(x,y):
    return float(x/y) if y > EPS else None


def measure(before, after):
    a,b = [linear(x.astype(np.float64)/255.) for x in (before,after)]
    la,lb = a@LUMA,b@LUMA
    ba,ma,fa,ea = components(la)
    bb,mb,fb,eb = components(lb)
    sa,sb = float(fa.std()),float(fb.std())
    return {
        "broad_std_before":float(ba.std()),"broad_std_after":float(bb.std()),
        "medium_std_before":float(ma.std()),"medium_std_after":float(mb.std()),
        "envelope_cv_before":float(ea.std()/ea.mean()),"envelope_cv_after":float(eb.std()/eb.mean()),
        "fine_rms_ratio":_ratio(sb,sa),
        "fine_correlation":_ratio(np.mean(fa*fb),sa*sb),
        "mean_linear_rgb_before":a.mean((0,1)).tolist(),"mean_linear_rgb_after":b.mean((0,1)).tolist(),
        "max_mean_linear_rgb_drift":float(np.max(np.abs(a.mean((0,1))-b.mean((0,1))))),
        "max_luma_delta":float(np.max(np.abs(la-lb))),
        "seams_before":seam_metrics_bounded(before),"seams_after":seam_metrics_bounded(after),
    }


def refine(albedo):
    """Return bounded candidate and parameters; reject rather than silently flatten.

    Input is immutable square uint8 RGB; 128–2048 allowed for CPU unit tests.
    The review CLI separately pins real 1K sources and hashes.
    """
    if not isinstance(albedo,np.ndarray) or albedo.dtype!=np.uint8 or albedo.ndim!=3 or albedo.shape[2]!=3 or albedo.shape[0]!=albedo.shape[1] or not 128<=albedo.shape[0]<=2048:
        raise ValueError("Expected bounded square RGB8 albedo")
    if not _seam_ok(seam_metrics_bounded(albedo)):
        raise ValueError("Parent seam gate failed")
    rgb=linear(albedo.astype(np.float64)/255.)
    lum=rgb@LUMA
    mean=float(lum.mean())
    broad,medium,fine,envelope=components(lum)
    if mean<EPS or fine.std()<EPS:
        raise ValueError("No measurable directional carrier")
    chroma=rgb.mean((0,1))/mean
    bound=min(.04,.55*mean)
    # Slow contrast equalization targets amplitude modulation of weave, not
    # its carrier. Limit gain to +/- 15% and avoid amplifying dark regions.
    gain=np.clip(envelope.mean()/envelope-1.,-.15,.15)
    for strength in (1.,.75,.5,.25):
        raw=strength*(-.85*(broad-broad.mean())-.75*medium+.75*gain*fine)
        delta=_project(raw,rgb,chroma,bound)
        out=quantize(srgb(rgb+delta[:,:,None]*chroma))
        m=measure(albedo,out)
        if (_seam_ok(m["seams_after"]) and not np.array_equal(albedo,out)
                and m["fine_correlation"] is not None and m["fine_correlation"]>=.98
                and .90<=m["fine_rms_ratio"]<=1.10
                and m["max_mean_linear_rgb_drift"]<=.0005
                and m["max_luma_delta"]<=bound+.005
                and m["broad_std_after"]<=.95*m["broad_std_before"]
                and m["medium_std_after"]<=.95*m["medium_std_before"]
                and m["envelope_cv_after"]<=1.01*m["envelope_cv_before"]):
            return out, {"strength":strength,"broad_strength":.85,"medium_strength":.75,
                         "envelope_strength":.75,"envelope_gain_cap":.15,
                         "luma_delta_bound":bound,"metrics":m}
    raise ValueError("No nontrivial correction passed fine/mean/broad/seam gates")


def _read(path, cap=64*1024*1024):
    if path.is_symlink() or not path.is_file() or path.stat().st_size>cap:
        raise ValueError("Unsafe or oversized input: "+str(path))
    data=path.read_bytes()
    if not data or len(data)>cap:
        raise ValueError("Invalid input bytes")
    return data


def prepare(output):
    """Write a fresh .godot review directory, no loader contract or staging."""
    output=Path(output).absolute()
    godot=PROJECT/".godot"
    if godot.is_symlink() or output.parent!=godot or output.exists() or output.is_symlink() or not output.name.startswith("directional_albedo_review_"):
        raise ValueError("Expected fresh direct .godot/directional_albedo_review_* path")
    reports=[]
    with tempfile.TemporaryDirectory(dir=godot,prefix=".directional_review_tmp_") as tmp:
        target=Path(tmp)/"review"
        target.mkdir()
        for mid,(rev,manifest_sha) in TARGETS.items():
            parent=ROOT/mid/rev
            if parent.is_symlink():
                raise ValueError("Symlink candidate")
            raw_manifest=_read(parent/"manifest.json",262144)
            if sha(raw_manifest)!=manifest_sha:
                raise ValueError("Pinned parent manifest mismatch: "+mid)
            manifest=json.loads(raw_manifest)
            if manifest.get("id")!=mid or manifest.get("contract")!="family-refined-rgb-v1" or set(manifest["files"])!=FILES:
                raise ValueError("Unexpected parent contract")
            original={k:_read(parent/k) for k in sorted(FILES)}
            if any(sha(v)!=manifest["files"][k] for k,v in original.items()) or sha(original["original.png"])!=manifest["source_sha256"]:
                raise ValueError("Parent file hash mismatch")
            with Image.open(io.BytesIO(original["albedo.png"])) as im:
                if im.mode!="RGB" or im.size!=(1024,1024):
                    raise ValueError("Expected real 1K RGB")
                out,details=refine(np.asarray(im))
            folder=target/mid
            folder.mkdir()
            for k,v in original.items():
                if k!="albedo.png":
                    (folder/k).write_bytes(v)
            Image.fromarray(out).save(folder/"albedo.png")
            hashes={k:sha(_read(folder/k)) for k in sorted(FILES)}
            if any(hashes[k]!=manifest["files"][k] for k in FILES-{"albedo.png"}):
                raise ValueError("Geometry or original changed")
            # Verify all uint8 runtime map seams, not just corrected albedo.
            seams={}
            for k in ("albedo.png","normal.png","orm.png","depth.png"):
                with Image.open(folder/k) as im:
                    seams[k]=seam_metrics_bounded(np.asarray(im))
                if not _seam_ok(seams[k]):
                    raise ValueError("Review seam gate failed: "+k)
            if _read(parent/"manifest.json",262144)!=raw_manifest or any(sha(_read(parent/k))!=manifest["files"][k] for k in FILES):
                raise ValueError("Parent changed during review")
            report={"id":mid,"parent_revision":rev,"parent_manifest_sha256":manifest_sha,
                    "source_sha256":manifest["source_sha256"],"files":hashes,"parent_files":manifest["files"],
                    "review_only":True,"seams":seams,"other_maps_byte_identical":True,**details}
            (folder/"review.json").write_text(json.dumps(report,indent=2,sort_keys=True,allow_nan=False)+"\n")
            reports.append(report)
        (target/"review.json").write_text(json.dumps({"completed":True,"materials":reports},indent=2,sort_keys=True,allow_nan=False)+"\n")
        if output.exists() or output.is_symlink():
            raise ValueError("Output appeared")
        target.rename(output)
    return reports


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output",type=Path)
    args=parser.parse_args()
    try:
        reports=prepare(args.output)
        for r in reports:
            print(r["id"],json.dumps(r["metrics"],allow_nan=False))
    except (ValueError,OSError) as exc:
        parser.exit(1,str(exc)+"\n")


if __name__=="__main__":
    main()
