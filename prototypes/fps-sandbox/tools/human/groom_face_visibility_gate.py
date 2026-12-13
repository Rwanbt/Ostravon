"""Provisional face-exposure and leading-gap gates for registered native groom renders.

Use the same probe anatomy/camera and its *bare* red-face/blue-scalp mask.
The normalized bounding-box regions below are fixed pixel proxies, not landmark
segmentation or photographic registration. Gate strict visible red, not simply
absence of green: ambiguous/black pixels do not count as exposed face.
Exit 0 = pass, 1 = valid comparison fails a gate, 2 = invalid inputs.
"""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image

VIEWS = ("front", "left", "right")
EXPOSURE_TOLERANCE_PP = 2.0
GAP_KEYS = ("gap_runs", "gap_pixels", "max_gap_px", "detached_rows")
# Inclusive lower, exclusive upper bounds in normalized bare-face bbox.
# Profile u is oriented rear -> anterior. v increases down the image.
FRONT_ROIS = {
    "eye_nose_image_left": (.20, .50, .32, .80),
    "eye_nose_image_right": (.50, .80, .32, .80),
    "cheek_image_left": (0., .35, .50, .90),
    "cheek_image_right": (.65, 1., .50, .90),
}
PROFILE_ROIS = {
    "eye_nose": (.45, 1., .32, .80),
    "cheek": (0., .65, .50, .90),
}

def dominant(rgb, channel, threshold, difference):
    return rgb[channel] > threshold and all(rgb[channel] > rgb[i] + difference
                                            for i in range(3) if i != channel)

def rgb_file(path):
    with Image.open(path) as im:
        rgb = im.convert("RGB")
        return rgb.size, rgb.tobytes()

def load_view(folder, view):
    size, mask = rgb_file(folder / f"{view}-mask.png")
    other_size, geom = rgb_file(folder / f"{view}-geometry.png")
    if size != other_size:
        raise ValueError(f"{folder}/{view}: mask/geometry size mismatch")
    w, h = size
    face, scalp = [], []
    for i in range(0, len(mask), 3):
        rgb = mask[i:i+3]
        if dominant(rgb, 0, 140, 60):
            face.append(i//3)
        elif dominant(rgb, 2, 140, 60):
            scalp.append(i//3)
    if not face or not scalp:
        raise ValueError(f"{folder}/{view}: missing bare face/scalp markers")
    fx = [i%w for i in face]
    fy = [i//w for i in face]
    box = [min(fx), min(fy), max(fx), max(fy)]
    if box[2]-box[0]+1 < 16 or box[3]-box[1]+1 < 16:
        raise ValueError(f"{folder}/{view}: face marker too small")
    scalp_x = [i%w for i in scalp]
    face_center = sum(fx)/len(fx)
    scalp_center = (min(scalp_x)+max(scalp_x))/2
    sign = 1 if face_center > scalp_center else -1
    if view != "front" and abs(face_center-scalp_center) < 1:
        raise ValueError(f"{folder}/{view}: ambiguous profile direction")
    return {"size": size, "mask_sha256": hashlib.sha256(mask).hexdigest(),
            "face_box": box, "face": face, "sign": sign, "geom": geom}

def face_regions(data, view):
    w, _ = data["size"]
    x0,y0,x1,y1 = data["face_box"]
    width,height = x1-x0+1,y1-y0+1
    definitions = FRONT_ROIS if view == "front" else PROFILE_ROIS
    counts = {name:[0,0,0] for name in ("whole_face", *definitions)}
    for i in data["face"]:
        x,y = i%w,i//w
        u,v = (x-x0+.5)/width,(y-y0+.5)/height
        if view != "front" and data["sign"] < 0:
            u = 1-u
        rgb = data["geom"][3*i:3*i+3]
        exposed = dominant(rgb,0,100,30)
        covered = dominant(rgb,1,100,30)
        names = ["whole_face"]
        names.extend(name for name,(u0,u1,v0,v1) in definitions.items()
                     if u0<=u<u1 and v0<=v<v1)
        for name in names:
            c=counts[name]
            c[0]+=1
            c[1]+=int(exposed)
            c[2]+=int(covered)
    result={}
    for name,(n,e,c) in counts.items():
        if n<16:
            raise ValueError(f"{view}/{name}: insufficient face ROI pixels")
        result[name]={"pixels":n,"exposed_pixels":e,"hair_pixels":c,
                      "mixed_pixels":n-e-c,"exposure_pp":100*e/n,
                      "hair_pp":100*c/n,"mixed_pp":100*(n-e-c)/n}
    return result

def leading_gaps(data):
    w,h=data["size"]
    x0,y0,x1,y1=data["face_box"]
    face_h=y1-y0+1
    start=y0+round(.24*face_h)
    jaw=y1+1
    end=y1+round(1.04*face_h)
    strip=max(2,round(.35*(x1-x0+1)))
    if not 0<=start<jaw<=end<h:
        raise ValueError("profile camera crops required below-jaw window")
    geom=data["geom"]
    sign=data["sign"]
    output={}
    for name,lo,hi in (("upper",start,jaw-1),("below_jaw",jaw,end)):
        result={"rows":[lo,hi],"strip_px":strip,"missing_rows":0,
                "gap_runs":0,"gap_pixels":0,"max_gap_px":0,"detached_rows":0}
        for y in range(lo,hi+1):
            xs=sorted(sign*x for x in range(w)
                      if dominant(geom[3*(y*w+x):3*(y*w+x)+3],1,100,30))
            if len(xs)<10:
                result["missing_rows"]+=1
                continue
            lead=xs[-1]
            gaps=[b-a-1 for a,b in zip(xs,xs[1:]) if b-a>2 and a>=lead-strip]
            result["gap_runs"]+=len(gaps)
            result["gap_pixels"]+=sum(gaps)
            result["max_gap_px"]=max(result["max_gap_px"],max(gaps,default=0))
            result["detached_rows"]+=bool(gaps)
        output[name]=result
    return output

def compare(front_reference, profile_reference, candidate):
    paths={"v19_front_reference":Path(front_reference),
           "v23_7_profile_reference":Path(profile_reference),
           "candidate":Path(candidate)}
    report={"schema":"groom_face_visibility_gate_v1",
            "registration":"Exact decoded bare anatomy RGB mask equality per view; capture provenance must supply same camera. Not photo registration.",
            "policy":{"exposure_tolerance_pp":EXPOSURE_TOLERANCE_PP,
                      "exposure":"Every ROI independently: strict red exposed fraction >= respective reference - 2pp. Mixed is not exposed.",
                      "front_reference":"V19","profile_reference":"V23.7",
                      "gap_limits":"Each profile window separately: gap runs, pixels, max run and detached rows <= V23.7; zero missing hair rows. No exposure/gap tradeoff.",
                      "front_rois":FRONT_ROIS,"profile_rois":PROFILE_ROIS,
                      "roi_coordinates":"Normalized bare-face bbox, v down, profile u rear-to-anterior. Overlap intentional; each denominator fixed."},
            "inputs":{k:str(v) for k,v in paths.items()},"views":{},"checks":[]}
    def check(view,metric,actual,limit,relation):
        ok=(actual+1e-9>=limit) if relation==">=" else (actual<=limit)
        report["checks"].append({"view":view,"metric":metric,"actual":actual,
                                 "limit":limit,"relation":relation,"pass":ok})
    for view in VIEWS:
        data={name:load_view(path,view) for name,path in paths.items()}
        base=data["v19_front_reference"]
        for name,d in data.items():
            if d["size"]!=base["size"] or d["mask_sha256"]!=base["mask_sha256"]:
                raise ValueError(f"{view}: mask registration mismatch ({name})")
        measures={name:face_regions(d,view) for name,d in data.items()}
        ref="v19_front_reference" if view=="front" else "v23_7_profile_reference"
        item={"mask_sha256":base["mask_sha256"],"size":base["size"],
              "face_box":base["face_box"],"exposure_reference":ref,"face":measures}
        for region,m in measures["candidate"].items():
            reference=measures[ref][region]
            if m["pixels"]!=reference["pixels"]:
                raise ValueError(f"{view}/{region}: ROI denominator mismatch")
            check(view,f"exposure.{region}_pp",m["exposure_pp"],
                  max(0.,reference["exposure_pp"]-EXPOSURE_TOLERANCE_PP),">=")
        if view!="front":
            gaps={name:leading_gaps(d) for name,d in data.items()}
            item["leading_gaps"]=gaps
            for window,m in gaps["candidate"].items():
                reference=gaps[ref][window]
                if reference["missing_rows"]:
                    raise ValueError(f"{view}/{window}: reference missing hair rows")
                for key in GAP_KEYS:
                    check(view,f"gap.{window}.{key}",m[key],reference[key],"<=")
                check(view,f"gap.{window}.missing_rows",m["missing_rows"],0,"<=")
        report["views"][view]=item
    report["pass"]=all(c["pass"] for c in report["checks"])
    report["failed_checks"]=[c for c in report["checks"] if not c["pass"]]
    report["status"]="pass" if report["pass"] else "fail"
    return report

def main(argv=None):
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--front-reference",type=Path,required=True,help="V19 native directory")
    p.add_argument("--profile-reference",type=Path,required=True,help="V23.7 native directory")
    p.add_argument("--candidate",type=Path,required=True)
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args(argv)
    try:
        report=compare(a.front_reference,a.profile_reference,a.candidate)
        code=0 if report["pass"] else 1
    except (ValueError,OSError) as exc:
        report={"schema":"groom_face_visibility_gate_v1","status":"invalid","pass":False,"error":str(exc)}
        code=2
    a.output.write_text(json.dumps(report,indent=2,allow_nan=False)+"\n",encoding="utf-8")
    print(f"Face visibility gate: {report['status']}")
    for c in report.get("failed_checks",[]):
        print(f"{c['view']} {c['metric']}: {c['actual']:.3f} {c['relation']} {c['limit']:.3f} FAILED")
    if "error" in report:
        print(report["error"])
    return code

if __name__=="__main__":
    raise SystemExit(main())
