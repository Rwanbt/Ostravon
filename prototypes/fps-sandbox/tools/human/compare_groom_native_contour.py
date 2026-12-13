"""Registered native RGB geometry/mask comparison, not photo registration.
Requires exact decoded body mask equality per view; reports hair pixel metrics.
No GPU rendering or repository mutations.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
from statistics import median
from PIL import Image

def percentile(values, q):
    if not values:
        return None
    v=sorted(values)
    i=(len(v)-1)*q
    a=int(i)
    return v[a]+(v[min(a+1,len(v)-1)]-v[a])*(i-a)

def dominant(rgb,c,threshold,difference):
    return rgb[c]>threshold and all(rgb[c]>rgb[j]+difference for j in range(3) if j!=c)

def runs(xs):
    if not xs: return []
    out=[]
    start=prev=xs[0]
    for x in xs[1:]:
        if x!=prev+1:
            out.append((start,prev))
            start=x
        prev=x
    out.append((start,prev))
    return out

def read_view(folder,view):
    mask=Image.open(folder/f'{view}-mask.png').convert('RGB')
    geom=Image.open(folder/f'{view}-geometry.png').convert('RGB')
    if mask.size!=geom.size: raise ValueError(f'{folder}/{view}: inconsistent image size')
    w,h=mask.size
    face=[]; scalp=[]
    for y in range(h):
        for x in range(w):
            rgb=mask.getpixel((x,y))
            if dominant(rgb,0,140,60): face.append((x,y))
            if dominant(rgb,2,140,60): scalp.append((x,y))
    if not face or not scalp: raise ValueError(f'{folder}/{view}: missing anatomy markers')
    hair=[[] for _ in range(h)]
    p=geom.load()
    for y in range(h):
        hair[y]=[x for x in range(w) if dominant(p[x,y],1,100,30)]
    return dict(size=mask.size,mask_sha256=hashlib.sha256(mask.tobytes()).hexdigest(),
                face_box=[min(x for x,y in face),min(y for x,y in face),max(x for x,y in face),max(y for x,y in face)],
                face_center_x=sum(x for x,y in face)/len(face),
                scalp_center_x=(min(x for x,y in scalp)+max(x for x,y in scalp))/2,
                hair=hair)

def front_rows(view,start,end):
    center=view['size'][0]//2
    result={}
    for y in range(start,end+1):
        row={}
        for name,sign in [('image_left',-1),('image_right',1)]:
            xs=sorted(abs(x-center) for x in view['hair'][y] if (x-center)*sign>0)
            if len(xs)<2:
                row[name]=None
                continue
            p05=percentile(xs,.05); p95=percentile(xs,.95)
            row[name]={'count':len(xs),'inner_px':xs[0],'outer_px':xs[-1],
                       'p05':p05,'p95':p95,'p90_width_px':p95-p05,
                       'span_px':xs[-1]-xs[0]+1,'fill':len(xs)/(xs[-1]-xs[0]+1)}
        result[str(y)]=row
    return result

def profile_rows(view,start,end,strip=32):
    sign=1 if view['face_center_x']>view['scalp_center_x'] else -1
    if abs(view['face_center_x']-view['scalp_center_x'])<1:
        raise ValueError('Ambiguous anterior direction')
    result={}
    for y in range(start,end+1):
        # q=sign*x grows anteriorly, independent of image orientation.
        xs=sorted(sign*x for x in view['hair'][y])
        if len(xs)<10:
            result[str(y)]=None
            continue
        lead=xs[-1]
        # Fixed leading window, unlike width-scaled metric, measures same px depth.
        # Only count enclosed gaps with actual hair on BOTH ends, not exposed face.
        gaps=[(a,b,b-a-1) for a,b in zip(xs,xs[1:]) if b-a>2 and a>=lead-strip]
        quarter=max(2,round((xs[-1]-xs[0])*.25))
        quarter_gaps=[(a,b,b-a-1) for a,b in zip(xs,xs[1:]) if b-a>2 and a>=lead-quarter]
        result[str(y)]={'leading_q':lead,'robust_p95_q':percentile(xs,.95),
                        'leading_x':sign*lead,'strip_gaps':len(gaps),
                        'strip_gap_pixels':sum(g[2] for g in gaps),'strip_max_gap_px':max([g[2] for g in gaps],default=0),
                        'quarter_gaps':len(quarter_gaps),'quarter_gap_pixels':sum(g[2] for g in quarter_gaps),
                        'quarter_max_gap_px':max([g[2] for g in quarter_gaps],default=0),
                        'strip_intervals_q':gaps}
    return sign,result

def summarize_profile(rows,start,end,smooth=5,span=10):
    valid={int(y):r for y,r in rows.items() if r is not None and start<=int(y)<=end}
    yset=set(valid)
    raw=[(y,valid[y+1]['leading_q']-valid[y]['leading_q']) for y in sorted(yset) if y+1 in yset]
    # Median 5 suppresses single-pixel wisps; centered 10px secant measures
    # actual resolved contour slope (px/px), not angle in 3D.
    med={}
    radius=smooth//2
    for y in sorted(yset):
        yy=range(y-radius,y+radius+1)
        if all(j in yset for j in yy):
            med[y]=median(valid[j]['leading_q'] for j in yy)
    slopes=[(y,(med[y+span//2]-med[y-span//2])/span) for y in sorted(med)
            if y+span//2 in med and y-span//2 in med and all(j in med for j in range(y-span//2,y+span//2+1))]
    jump=[(a[0],abs(b[1]-a[1])) for a,b in zip(slopes,slopes[1:]) if b[0]==a[0]+1]
    slope_max=max(slopes,key=lambda p:abs(p[1]),default=(None,None))
    raw_max=max(raw,key=lambda p:abs(p[1]),default=(None,None))
    return {'rows_expected':end-start+1,'rows_measured':len(valid),
            'missing_rows':end-start+1-len(valid),
            'max_abs_raw_slope_px_per_px':abs(raw_max[1]) if raw_max[1] is not None else None,
            'raw_slope_start_y':raw_max[0],
            'max_abs_smoothed_slope_px_per_px':abs(slope_max[1]) if slope_max[1] is not None else None,
            'smoothed_slope_center_y':slope_max[0],
            'signed_slope_at_max':slope_max[1],
            'p95_abs_smoothed_slope':percentile([abs(s) for y,s in slopes],.95),
            'max_adjacent_slope_change':max([s for y,s in jump],default=None),
            'strip_detached_rows':sum(r['strip_gaps']>0 for r in valid.values()),
            'strip_gap_count_row_runs':sum(r['strip_gaps'] for r in valid.values()),
            'strip_gap_pixels':sum(r['strip_gap_pixels'] for r in valid.values()),
            'strip_max_gap_px':max([r['strip_max_gap_px'] for r in valid.values()],default=0),
            'quarter_detached_rows':sum(r['quarter_gaps']>0 for r in valid.values()),
            'quarter_gap_count_row_runs':sum(r['quarter_gaps'] for r in valid.values()),
            'quarter_gap_pixels':sum(r['quarter_gap_pixels'] for r in valid.values()),
            'quarter_max_gap_px':max([r['quarter_max_gap_px'] for r in valid.values()],default=0)}

def summarize_front(rows,start,end):
    result={}
    for side in ['image_left','image_right']:
        rr=[(int(y),r[side]) for y,r in rows.items() if start<=int(y)<=end and r[side] is not None]
        if not rr:
            result[side]=None
            continue
        lo=min(rr,key=lambda v:v[1]['p90_width_px'])
        hi=max(rr,key=lambda v:v[1]['p90_width_px'])
        result[side]={'n':len(rr),'min_width_px':lo[1]['p90_width_px'],'min_y':lo[0],
                      'max_width_px':hi[1]['p90_width_px'],'max_y':hi[0],
                      'median_width_px':median(r['p90_width_px'] for y,r in rr),
                      'median_fill':median(r['fill'] for y,r in rr)}
    return result

def compare(baseline,candidate,start,end,jaw,strip):
    out={'definition':'Registered native geometry only; identical decoded anatomy mask hash required. Green pixels represent visible hair; profile gap count is per-row enclosed >=2px runs, not unique connected components. Raw slope uses adjacent row leading pixel, smoothed slope median5 + centered 10px secant. Fixed rows are camera-pixel windows, not anatomical metric registration.',
         'baseline':str(baseline),'candidate':str(candidate),
         'windows':{'upper':[start,jaw-1],'jaw_to_clavicle':[jaw,end],'all':[start,end]},'leading_strip_px':strip,'views':{}}
    for v in ['front','left','right']:
        a=read_view(baseline,v); b=read_view(candidate,v)
        if a['size']!=b['size'] or a['mask_sha256']!=b['mask_sha256']:
            raise ValueError(f'{v}: mask registration mismatch')
        if not 0<=start<jaw<=end<a['size'][1]: raise ValueError('Invalid row window')
        item={'mask_sha256':a['mask_sha256'],'size':a['size'],'face_box':a['face_box']}
        for name,data in [('baseline',a),('candidate',b)]:
            if v=='front':
                rows=front_rows(data,start,end)
                summary={k:summarize_front(rows,*window) for k,window in out['windows'].items()}
                item[name]={'summary':summary,'rows':rows}
            else:
                sign,rows=profile_rows(data,start,end,strip)
                summary={k:summarize_profile(rows,*window) for k,window in out['windows'].items()}
                item[name]={'leading_sign':sign,'summary':summary,'rows':rows}
        out['views'][v]=item
    return out

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--baseline',required=True,type=Path)
    p.add_argument('--candidate',required=True,type=Path)
    p.add_argument('--output',required=True,type=Path)
    p.add_argument('--start',type=int,default=180)
    p.add_argument('--jaw',type=int,default=320)
    p.add_argument('--end',type=int,default=520)
    p.add_argument('--strip',type=int,default=32)
    a=p.parse_args()
    if a.strip<2: p.error('strip must be >=2')
    result=compare(a.baseline,a.candidate,a.start,a.end,a.jaw,a.strip)
    a.output.write_text(json.dumps(result,indent=2)+'\n')
    for v,item in result['views'].items():
        print(v,'mask',item['mask_sha256'][:12],'face box',item['face_box'])
        for name in ['baseline','candidate']:
            print(name,item[name]['summary'])
if __name__=='__main__': main()
