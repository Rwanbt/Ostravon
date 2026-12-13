"""Matched fitted-root neighbor/section distortion diagnostic (not a gate).

Distances are Euclidean scalp chord neighbors, then x/z section distances
at the last descending crossing. Layered styles can legitimately separate
neighbors; no inference of physical coverage, local curvature or acceptance.
"""
import argparse
from collections import Counter
import json
import math
from pathlib import Path
import re

MAX_ROOTS=4096
MAX_LEVELS=128

def require(ok,msg):
    if not ok: raise ValueError(msg)

def number(v):
    return type(v) in (int,float) and abs(v)<=1e9 and math.isfinite(v)

def vector(v,n):
    return isinstance(v,list) and len(v)==n and all(number(x) for x in v)

def validate(d):
    require(isinstance(d,dict),"dataset must be an object")
    require(isinstance(d.get("generator_sha256"),str) and re.fullmatch(r"[0-9a-f]{64}",d["generator_sha256"]),"invalid generator SHA")
    for k in ("center_m","half_m"):
        require(vector(d.get(k),3),f"invalid {k}")
    require(all(x>0 for x in d["half_m"]),"invalid half extents")
    require(number(d.get("scalp_min_y_m")),"invalid scalp minimum")
    require(isinstance(d.get("morph"),dict) and all(isinstance(k,str) and number(v) for k,v in d["morph"].items()),"invalid morph")
    roots=d.get("roots")
    require(isinstance(roots,list) and 1<=len(roots)<=MAX_ROOTS and type(d.get("root_count")) is int and d["root_count"]==len(roots),"invalid root count")
    rmap={}
    for r in roots:
        require(isinstance(r,dict) and type(r.get("id")) is int and 0<=r["id"]<len(roots),"invalid root id")
        require(r["id"] not in rmap,"duplicate root id")
        require(vector(r.get("pos_mm"),3) and vector(r.get("q"),3) and all(abs(x)<=1.00001 for x in r["q"]),"invalid root coordinates")
        rmap[r["id"]]=r
    levels=d.get("levels_mm")
    require(isinstance(levels,list) and 1<=len(levels)<=MAX_LEVELS and all(number(x) for x in levels),"invalid section levels")
    require(all(a>b for a,b in zip(levels,levels[1:])),"levels must be strictly descending")
    sections=d.get("sections")
    require(isinstance(sections,list) and len(sections)==len(levels),"section count mismatch")
    smap={}
    for level,s in zip(levels,sections):
        require(isinstance(s,dict) and number(s.get("height_mm")) and s["height_mm"]==level,"section height mismatch")
        rows=s.get("rows")
        require(isinstance(rows,list) and len(rows)<=len(roots),"invalid rows")
        out={}
        for r in rows:
            require(isinstance(r,dict) and type(r.get("id")) is int and r["id"] in rmap,"unknown section root")
            require(r["id"] not in out,"duplicate section root")
            require(number(r.get("x_mm")) and number(r.get("z_mm")),"invalid crossing coordinates")
            require(type(r.get("descending_crossings")) is int and r["descending_crossings"]>=1,"invalid crossing count")
            require(type(r.get("front_visible")) is bool,"invalid visibility flag")
            for k in ("body_front_z_mm","body_side_x_mm"):
                require(k in r and (r[k] is None or number(r[k])),f"invalid {k}")
            out[r["id"]]=r
        smap[level]=out
    return rmap,smap

def pct(values,q):
    if not values:return None
    s=sorted(values);i=q*(len(s)-1);k=int(i)
    return s[k]+(i-k)*(s[min(k+1,len(s)-1)]-s[k])

def zone(q):
    x,y,z=q
    if z>=.10:return "anterior"
    if z<-.55:return "rear"
    return "temple_transition" if abs(x)>=.60 else "medial_transition"

def stats(rows,threshold,extremes):
    a=[r["baseline_mm"] for r in rows];b=[r["candidate_mm"] for r in rows];d=[r["increase_mm"] for r in rows]
    return dict(pairs=len(rows),baseline_p50_mm=pct(a,.5),baseline_p95_mm=pct(a,.95),
                candidate_p50_mm=pct(b,.5),candidate_p95_mm=pct(b,.95),
                increase_p95_mm=pct(d,.95),increase_p99_mm=pct(d,.99),max_increase_mm=max(d,default=None),
                increases_over_threshold=sum(x>threshold for x in d),
                new_separations_over_threshold=sum(x<=threshold<y for x,y in zip(a,b)),
                largest_increases=sorted(rows,key=lambda r:(-r["increase_mm"],r["ids"]))[:extremes])

def occupancy(a,b,cell):
    def bins(rows):
        return Counter((math.floor(r["x_mm"]/cell),math.floor(r["z_mm"]/cell)) for r in rows.values())
    x,y=bins(a),bins(b)
    def serialize(c):return [[i,j,n] for (i,j),n in sorted(c.items())]
    return dict(baseline_roots=len(a),candidate_roots=len(b),matched_roots=len(a.keys()&b.keys()),
                lost_ids=sorted(a.keys()-b.keys()),gained_ids=sorted(b.keys()-a.keys()),
                baseline_multiple_crossings=sum(r["descending_crossings"]>1 for r in a.values()),
                candidate_multiple_crossings=sum(r["descending_crossings"]>1 for r in b.values()),
                baseline_front_visible=sum(r["front_visible"] for r in a.values()),
                candidate_front_visible=sum(r["front_visible"] for r in b.values()),
                baseline_occupied_cells=len(x),candidate_occupied_cells=len(y),
                shared_cells=len(x.keys()&y.keys()),lost_cells=sorted(x.keys()-y.keys()),gained_cells=sorted(y.keys()-x.keys()),
                baseline_cells=serialize(x),candidate_cells=serialize(y))

def compare(a,b,*,neighbors=6,radius=15.,threshold=15.,cell=5.,extremes=12):
    require(type(neighbors) is int and 1<=neighbors<=64,"invalid neighbor count")
    require(type(extremes) is int and 1<=extremes<=100,"invalid extreme count")
    require(all(number(v) and v>=1e-6 for v in (radius,threshold,cell)),"invalid distance option")
    ar,aa=validate(a);br,bb=validate(b)
    for k in ("center_m","half_m","scalp_min_y_m","morph","levels_mm","root_count"):
        require(a[k]==b[k],f"Different fitted anatomy or section levels: {k}")
    require(ar==br,"Different fitted anatomy: roots")
    pairs=set()
    for i,r in sorted(ar.items()):
        nearest=sorted((math.dist(r["pos_mm"],s["pos_mm"]),j) for j,s in ar.items() if i!=j)
        for d,j in nearest[:neighbors]:
            if d<=radius:pairs.add(tuple(sorted((i,j))))
    same=sorted((i,j) for i,j in pairs if ar[i]["q"][0]*ar[j]["q"][0]>=0)
    report=dict(schema="groom_neighbor_continuity_v1",status="diagnostic_only",note=__doc__,
                baseline_sha256=a["generator_sha256"],candidate_sha256=b["generator_sha256"],
                fitted_roots=len(ar),root_pairs=len(pairs),same_side_pairs=len(same),
                excluded_cross_side_pairs=len(pairs)-len(same),
                parameters=dict(neighbors=neighbors,radius_mm=radius,separation_threshold_mm=threshold,occupancy_cell_mm=cell,extremes=extremes),
                definitions=dict(zones="Root midpoint q: anterior z>=.10; rear z<-.55; transition temple |x|>=.60, otherwise medial. Occupancy zones use individual root q.",occupancy="Fixed origin x/z floor grid of guide centerlines; not dense fiber coverage. Pair matches require both IDs in both versions."),
                sections=[])
    for h in a["levels_mm"]:
        x,y=aa[h],bb[h]
        rows=[];base_pairs=cand_pairs=0
        for i,j in same:
            has_a=i in x and j in x;has_b=i in y and j in y
            base_pairs+=has_a;cand_pairs+=has_b
            if not (has_a and has_b):continue
            u,v=ar[i],ar[j]
            d0=math.hypot(x[i]["x_mm"]-x[j]["x_mm"],x[i]["z_mm"]-x[j]["z_mm"])
            d1=math.hypot(y[i]["x_mm"]-y[j]["x_mm"],y[i]["z_mm"]-y[j]["z_mm"])
            q=[(a+b)/2 for a,b in zip(u["q"],v["q"])]
            rows.append(dict(ids=[i,j],baseline_mm=d0,candidate_mm=d1,increase_mm=d1-d0,root_mid_q=q,zone=zone(q)))
        s=dict(height_mm=h,baseline_available_pairs=base_pairs,candidate_available_pairs=cand_pairs,
               unmatched_baseline_pairs=base_pairs-len(rows),unmatched_candidate_pairs=cand_pairs-len(rows),
               occupancy=occupancy(x,y,cell),zones={})
        s.update(stats(rows,threshold,extremes))
        for z in ("anterior","temple_transition","medial_transition","rear"):
            s["zones"][z]=dict(pair_distances=stats([r for r in rows if r["zone"]==z],threshold,extremes),
                occupancy=occupancy({i:r for i,r in x.items() if zone(ar[i]["q"])==z},
                                    {i:r for i,r in y.items() if zone(ar[i]["q"])==z},cell))
        report["sections"].append(s)
    return report

def strict_json(path):
    def object_pairs(items):
        d={}
        for k,v in items:
            require(k not in d,"duplicate JSON key")
            d[k]=v
        return d
    def invalid_constant(v):raise ValueError(f"nonfinite JSON constant {v}")
    return json.loads(path.read_text(encoding="utf-8"),object_pairs_hook=object_pairs,parse_constant=invalid_constant)

def main(argv=None):
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("baseline","candidate","output"):p.add_argument("--"+k,type=Path,required=True)
    p.add_argument("--neighbors",type=int,default=6)
    p.add_argument("--radius-mm",type=float,default=15.)
    p.add_argument("--threshold-mm",type=float,default=15.)
    p.add_argument("--cell-mm",type=float,default=5.)
    p.add_argument("--extremes",type=int,default=12)
    a=p.parse_args(argv)
    try:
        r=compare(strict_json(a.baseline),strict_json(a.candidate),neighbors=a.neighbors,radius=a.radius_mm,threshold=a.threshold_mm,cell=a.cell_mm,extremes=a.extremes)
        code=0
    except (ValueError,OSError,OverflowError) as exc:
        r=dict(schema="groom_neighbor_continuity_v1",status="invalid",error=str(exc));code=2
    a.output.write_text(json.dumps(r,indent=2,allow_nan=False)+"\n",encoding="utf-8")
    if code:print(r["error"])
    else:
        for s in r["sections"]:
            print(s["height_mm"],s["pairs"],s["baseline_p95_mm"],s["candidate_p95_mm"],s["new_separations_over_threshold"])
    return code

if __name__=="__main__":
    raise SystemExit(main())
