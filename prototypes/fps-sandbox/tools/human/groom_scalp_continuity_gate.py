"""Projected native scalp continuity non-regression, not artistic certification.

Exact decoded bare anatomy masks must match. Blue = strict exposed scalp,
green = majority hair, all other pixels = mixed/unknown. Non-hair includes
mixed so black/ambiguous pixels cannot improve coverage. Central part is
reported independently; transverse metrics exclude the central corridor.
No photo registration, 3D density, collision or dynamic guarantees.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
from statistics import median
from PIL import Image

REQUIRED=("front","left","right","back","top")
OPTIONAL=("part-55","part-89")
PP_TOL=2.0
PIXEL_FLOOR=2
MIN_REGION=16
CENTER_HALF=.045
REAR_RANGE=(.10,.72)

def dominant(rgb,c,threshold,difference):
    return rgb[c]>threshold and all(rgb[c]>rgb[j]+difference for j in range(3) if j!=c)

def read_rgb(path):
    with Image.open(path) as im:
        rgb=im.convert("RGB")
        return rgb.size,rgb.tobytes()

def load_view(folder,view):
    size,mask=read_rgb(folder/f"{view}-mask.png")
    other,geom=read_rgb(folder/f"{view}-geometry.png")
    if size!=other:raise ValueError(f"{view}: mask/geometry size mismatch")
    w,h=size
    points=[]
    for i in range(0,len(mask),3):
        if dominant(mask[i:i+3],2,140,60):
            rgb=geom[i:i+3]
            hair=dominant(rgb,1,100,30)
            skin=dominant(rgb,2,100,30)
            points.append((i//3%w,i//3//w,hair,skin))
    if not points:raise ValueError(f"{view}: empty bare scalp mask")
    box=[min(p[0] for p in points),min(p[1] for p in points),
         max(p[0] for p in points),max(p[1] for p in points)]
    return dict(size=size,mask_sha256=hashlib.sha256(mask).hexdigest(),
                box=box,points=points)

def longest_run(xs):
    best=run=0
    prev=None
    for x in sorted(xs):
        run=run+1 if prev is not None and x==prev+1 else 1
        best=max(best,run)
        prev=x
    return best

def summary(points):
    n=len(points)
    skin=sum(p[3] for p in points)
    hair=sum(p[2] for p in points)
    return dict(pixels=n,strict_skin_pixels=skin,nonhair_pixels=n-hair,
                mixed_pixels=n-hair-skin,hair_pixels=hair,
                strict_skin_pp=100*skin/n if n else None,
                nonhair_pp=100*(n-hair)/n if n else None)

def analyze(data,view):
    x0,y0,x1,y1=data["box"]
    width=x1-x0+1;height=y1-y0+1
    cx=(x0+x1)/2
    regions={k:[] for k in ("whole","image_left","image_right","upper","lower",
        "upper_left","upper_right","lower_left","lower_right","central_corridor",
        "left_flank","right_flank","rear_left_flank","rear_right_flank")}
    rows={}
    overhead=view in ("top","part-55","part-89")
    for p in data["points"]:
        x,y,hair,skin=p
        u=(x-cx)/width;v=(y-y0+.5)/height
        side="left" if x<cx else "right"
        vertical="upper" if v<.5 else "lower"
        for k in ("whole","image_"+side,vertical,vertical+"_"+side):
            regions[k].append(p)
        if abs(u)<=CENTER_HALF:
            regions["central_corridor"].append(p)
        else:
            regions[side+"_flank"].append(p)
            if overhead and REAR_RANGE[0]<=v<REAR_RANGE[1]:
                regions["rear_"+side+"_flank"].append(p)
                rows.setdefault(y,{"left":[],"right":[]})[side].append(p)
    result={"regions":{k:summary(v) for k,v in regions.items()}}
    if overhead:
        # Fixed bare-mask denominator per row. Do not bridge the center
        # corridor, black holes in the mask, or gaps in pixel adjacency.
        # Both flanks separately and combined; a transverse defect cannot be
        # hidden by improving the center part or the opposite flank.
        stats={}
        for side in ("left","right","bilateral"):
            rr=[]
            for y,flanks in sorted(rows.items()):
                groups=[flanks[side]] if side!="bilateral" else list(flanks.values())
                n=sum(len(g) for g in groups)
                if n<8:continue
                r={"y":y,"pixels":n}
                for label,pred in (("skin",lambda p:p[3]),("nonhair",lambda p:not p[2])):
                    r[label+"_pp"]=100*sum(pred(p) for g in groups for p in g)/n
                    r[label+"_run_px"]=max(longest_run([p[0] for p in g if pred(p)]) for g in groups)
                rr.append(r)
            metrics={"rows_measured":len(rr),"rows":rr}
            for label in ("skin","nonhair"):
                runs=[r[label+"_run_px"] for r in rr]
                pp=[r[label+"_pp"] for r in rr]
                windows=[sum(r[label+"_pp"] for r in rr[i:i+5])/5
                         for i in range(len(rr)-4) if rr[i+4]["y"]-rr[i]["y"]==4]
                metrics.update({label+"_max_run_px":max(runs,default=0),
                    label+"_rows_ge_10pp":sum(v>=10 for v in pp),
                    label+"_worst_5row_mean_pp":max(windows,default=max(pp,default=0))})
            stats[side]=metrics
        result["transverse_rear"]=stats
    return result

def compare(baseline,candidate):
    baseline=Path(baseline);candidate=Path(candidate)
    report=dict(schema="groom_scalp_continuity_gate_v1",baseline=str(baseline),candidate=str(candidate),
        policy=dict(region_loss_pp=PP_TOL,small_region_pixel_floor=PIXEL_FLOOR,min_subregion_pixels=MIN_REGION,
        central_half_width_fraction=CENTER_HALF,rear_y_fraction=REAR_RANGE,
        region_limit="strict blue and all non-majority-green counts <= baseline + max(2 pixels, ceil(2% of fixed region))",
        transverse_limit="each flank and bilateral: max contiguous run <= baseline + max(2px, ceil(2% scalp width)); rows >=10pp <= baseline + max(2, ceil(2% measured rows)); worst five-row mean <= baseline + 2pp",
        note="Provisional non-regression only; central corridor separately gated, no tradeoff with flanks. Overhead rear means upper projected scalp band, not calibrated anatomy."),
        views={},checks=[],skipped=[])
    def check(view,metric,actual,limit):
        report["checks"].append(dict(view=view,metric=metric,actual=actual,limit=limit,relation="<=",pass_=actual<=limit+1e-9))
    views=list(REQUIRED)
    for v in OPTIONAL:
        present=[(p/f"{v}-{kind}.png").is_file() for p in (baseline,candidate) for kind in ("mask","geometry")]
        if all(present):views.append(v)
        elif any(present):raise ValueError(f"{v}: incomplete optional comparison pair")
        else:report["skipped"].append(dict(view=v,reason="both optional pairs absent"))
    for v in views:
        a,b=load_view(baseline,v),load_view(candidate,v)
        if a["size"]!=b["size"] or a["mask_sha256"]!=b["mask_sha256"]:
            raise ValueError(f"{v}: mask registration mismatch")
        am,bm=analyze(a,v),analyze(b,v)
        report["views"][v]=dict(size=a["size"],mask_sha256=a["mask_sha256"],scalp_box=a["box"],baseline=am,candidate=bm)
        for k,x in am["regions"].items():
            y=bm["regions"][k]
            n=x["pixels"]
            if n!=y["pixels"]:raise ValueError(f"{v}/{k}: denominator mismatch")
            if n<MIN_REGION and k!="whole":
                report["skipped"].append(dict(view=v,region=k,pixels=n,reason="too few fixed scalp pixels"))
                continue
            allowance=max(PIXEL_FLOOR,math.ceil(n*PP_TOL/100))
            for metric in ("strict_skin_pixels","nonhair_pixels"):
                check(v,f"region.{k}.{metric}",y[metric],min(n,x[metric]+allowance))
        for side,x in am.get("transverse_rear",{}).items():
            y=bm["transverse_rear"][side]
            n=x["rows_measured"]
            if n!=y["rows_measured"]:raise ValueError(f"{v}/{side}: row denominator mismatch")
            if n<5:
                report["skipped"].append(dict(view=v,region="transverse_"+side,reason="too few rows"))
                continue
            width=a["box"][2]-a["box"][0]+1
            for label in ("skin","nonhair"):
                for suffix,tol in (("max_run_px",max(2,math.ceil(width*.02))),
                                   ("rows_ge_10pp",max(2,math.ceil(n*.02))),
                                   ("worst_5row_mean_pp",PP_TOL)):
                    key=label+"_"+suffix
                    check(v,f"transverse.{side}.{key}",y[key],x[key]+tol)
    for c in report["checks"]:c["pass"]=c.pop("pass_")
    report["failed_checks"]=[c for c in report["checks"] if not c["pass"]]
    report["pass"]=not report["failed_checks"]
    report["status"]="pass" if report["pass"] else "fail"
    return report

def main(argv=None):
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--baseline",required=True,type=Path)
    p.add_argument("--candidate",required=True,type=Path)
    p.add_argument("--output",required=True,type=Path)
    a=p.parse_args(argv)
    try:
        r=compare(a.baseline,a.candidate)
        code=0 if r["pass"] else 1
    except (ValueError,OSError) as exc:
        r=dict(schema="groom_scalp_continuity_gate_v1",status="invalid",error=str(exc))
        r["pass"]=False;code=2
    a.output.write_text(json.dumps(r,indent=2,allow_nan=False)+"\n",encoding="utf-8")
    print("Scalp continuity gate:",r["status"])
    for c in r.get("failed_checks",[]):
        print(f"{c['view']} {c['metric']}: {c['actual']:.3f} > {c['limit']:.3f}")
    if "error" in r:print(r["error"])
    return code

if __name__=="__main__":
    raise SystemExit(main())
