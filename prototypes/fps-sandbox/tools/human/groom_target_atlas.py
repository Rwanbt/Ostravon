"""Authored native-camera contour targets. Not calibrated photo registration."""
import argparse, hashlib, json
from pathlib import Path
from statistics import median
from PIL import Image, ImageDraw, ImageFont

VIEWS=('front','left','right','back','top')
MASTER='ad2982b0d77c7fc65389e171925eabe7f7081e1d2946f18c75d2c6cb7c157323'
# Subjective goals in V25 model pixels, not measured reference-photo dimensions.
# y, landmark, front p05/p95, profile p98/p02, inner/outer/profile tolerances
ANCHORS=[
(135,'crown',5,52,63,-58,7,9,10),
(180,'forehead / part',46,84,89,-91,7,8,11),
(210,'eye level',62,93,79,-98,5,7,9),
(240,'temple',66,97,78,-99,5,8,9),
(270,'cheek / nose',67,101,84,-99,5,8,9),
(300,'lower cheek',59,101,92,-98,5,8,9),
(320,'jaw',48,102,95,-98,6,9,9),
(350,'upper neck',46,103,97,-98,7,10,9),
(380,'neck base',45,108,100,-101,7,10,10),
(410,'shoulder onset',44,116,104,-119,7,12,10),
(440,'clavicle',43,125,112,-127,7,12,11),
(480,'upper chest',42,134,124,-135,8,13,12),
(520,'chest sweep',41,137,137,-137,8,13,12),
(560,'lower chest',41,137,146,-137,9,13,12),
(600,'gravity release',42,136,151,-137,9,13,12),
(680,'free lower curtain',42,136,151,-136,10,14,13)]
# Independent experimental world-space distribution quantiles, NOT inverse
# projected photo or even a single strand. Must be collision qualified.
WORLD=[(80,52,82,69),(50,65,88,64),(20,66,90,68),(0,64,90,72),
(-40,57,93,77),(-70,54,96,81),(-100,51,100,84),(-120,53,106,87),
(-140,55,112,89),(-160,53,116,91),(-180,50,118,94),(-220,46,119,99),
(-260,44,119,111),(-320,44,119,114),(-380,44,118,114)]

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def dom(rgb,c,t,d):return rgb[c]>t and all(rgb[c]>rgb[i]+d for i in range(3) if i!=c)
def load(folder,v):
    with Image.open(folder/f'{v}-mask.png') as im:m=im.convert('RGB')
    with Image.open(folder/f'{v}-geometry.png') as im:g=im.convert('RGB')
    if m.size!=g.size:raise ValueError(f'{v}: size mismatch')
    w,h=m.size;face=[];scalp=[]
    for i,p in enumerate(m.get_flattened_data() if hasattr(m,'get_flattened_data') else m.getdata()):
        if dom(p,0,140,60):face.append((i%w,i//w))
        if dom(p,2,140,60):scalp.append((i%w,i//w))
    def box(a):return [min(x for x,y in a),min(y for x,y in a),max(x for x,y in a),max(y for x,y in a)]
    if not face or not scalp:raise ValueError(f'{v}: missing anatomy markers')
    f,s=box(face),box(scalp)
    return dict(mask=m,geom=g,size=list(m.size),mask_sha256=hashlib.sha256(m.tobytes()).hexdigest(),face_box=f,scalp_box=s,sign=1 if sum(x for x,y in face)/len(face)>(s[0]+s[2])/2 else -1)
def scale(d,v):
    f=d['face_box'];return (f[2]-f[0]+1)/(2 if v=='front' else 1)
def row(d,t):
    f=d['face_box'];return f[1]+t*(f[3]-f[1])
def pct(a,q):
    i=(len(a)-1)*q;b=int(i);return a[b]+(a[min(b+1,len(a)-1)]-a[b])*(i-b)
def author(ref,native,anatomy):
    m=json.loads((ref/'manifest.json').read_text())
    if m['status']!='user-approved' or m['sha256']!=MASTER or sha(ref/m['master'])!=MASTER:raise ValueError('approved master mismatch')
    s=next(s for s in m['styles'] if s['name']=='06-longs-lisses')
    if set(s['views'])!=set(VIEWS):raise ValueError('missing approved views')
    fitted=json.loads(anatomy.read_text());sections={s['height_mm']:s for s in fitted['sections']}
    a=dict(schema='authored_groom_target_atlas_v1',status='provisional_art_direction',
        source=dict(master_sha256=MASTER,style=s['name'],views={k:dict(path=str(ref/v),sha256=sha(ref/v)) for k,v in s['views'].items()},native_v25=str(native),fitted_anatomy_sha256=sha(anatomy)),
        coordinates=dict(height='t=(y-face_top)/(face_bottom-face_top); 0 top of bare red face, 1 chin; >1 below jaw',front_x='absolute lateral image-center distance / bare face half-width',profile_q='signed anterior displacement from image center / bare face width; mirrored by mask',measurement='median of seven row quantiles at anchor +/-3px; front p05/p95, profile p98 leading/p02 rear',world='independent mm distribution hypotheses, not inverse projection'),
        assumptions=['V3 front: continuous cheek-to-chest widening, exposed eyes and cheeks, no narrow vertical bank rail.',
        'V3 profiles: exposed nose/mouth, smooth anterior descent and no detached leading strips. V25 face and profile must still meet independent visibility gate.',
        'V3 back: broad continuous rounded curtain; do not steal rear roots to repair front.',
        'V3 top: coherent narrow center part, no crown inflation. Approved top is oblique, native top nearly overhead.',
        'Pose, clothing, lens, crop and hair length differ from photo; no calibrated photo dimension or correspondence.',
        'Broad soft tolerances are subjective. Widen medial and outer envelope below jaw only with actual clearance. No free-span attraction, no score-only optimization.',
        'Lower free curtain anchors beyond t=2.29 are visual continuity guides only, excluded from score because V3 crop does not establish lower length/width. Projected quantiles and 3D quantiles are separate hypotheses. Keep independent root/edge, contact, free-span, face and gap gates.'],
        views={},world_sections=[])
    for v in VIEWS:
        d=load(native,v);sc=scale(d,v);item={k:d[k] for k in ('size','mask_sha256','face_box','scalp_box','sign')};item['targets']=[]
        if v in ('front','left','right'):
            for y,label,xi,xo,lead,rear,it,ot,pt in ANCHORS:
                goals={'inner':(xi,it),'outer':(xo,ot)} if v=='front' else {'leading':(lead,pt),'rear':(rear,pt)}
                item['targets'].append(dict(t=(y-130)/188,landmark=label,score_enabled=y<=560,metrics={k:dict(goal=g/sc,tolerance=tol/sc) for k,(g,tol) in goals.items()}))
        else:
            item['qualitative_only']=True
            item['guardrail']='Preserve broad continuous rear curtain and rounded crown; no rear-density sacrifice.' if v=='back' else 'Preserve coherent center part and natural crown; no inflation.'
        a['views'][v]=item
    for h,xi,xo,zlead in WORLD:
        s=sections[h];body={x:(f,b) for x,f,b in s['x_front_back_mm']};checks={}
        for side,sign in [('negative_x',-1),('positive_x',1)]:
            checks[side]={}
            for k,x in [('inner',xi),('outer',xo)]:
                q=round(sign*x/2)*2
                checks[side][k]=dict(ray_x_mm=q,body_front_z_mm=body[q][0] if q in body else None,body_back_z_mm=body[q][1] if q in body else None)
        a['world_sections'].append(dict(height_mm=h,world_y_m=s['world_y_m'],body_ray_x_extent_mm=[min(body),max(body)],inner_x_p05_goal_mm=xi,outer_x_p95_goal_mm=xo,leading_z_p95_goal_mm=zlead,x_tolerance_mm=8 if h>=0 else 12,z_tolerance_mm=12,free_span_visual_only=h<=-320,body_ray_samples_at_targets=checks,note='First/last actual body-ray hit at 2mm grid; not contact clearance. Quantiles need coherent guide routing, not per-strand attraction.'))
    return a
def measurements(d,v,t):
    w,h=d['size'];c=(w-1)/2;sc=scale(d,v);yy=round(row(d,t));gp=d['geom'].load();out={}
    for y in range(max(0,yy-3),min(h,yy+4)):
        xs=[x for x in range(w) if dom(gp[x,y],1,100,30)]
        for side,sign in [('image_left',-1),('image_right',1)] if v=='front' else [('profile',d['sign'])]:
            a=sorted(sign*(x-c)/sc for x in xs if v!='front' or sign*(x-c)>0)
            if len(a)<(2 if v=='front' else 10):continue
            for k,q in [('inner',.05),('outer',.95)] if v=='front' else [('leading',.98),('rear',.02)]:out.setdefault((side,k),[]).append(pct(a,q))
    return {k:median(a) for k,a in out.items() if len(a)>=4}
def score(a,native):
    result=dict(schema='authored_groom_target_score_v1',status='diagnostic_only',native=str(native),warning='Not an acceptance gate; inspect face, gap, contact, free span and visuals separately.',views={})
    for v,item in a['views'].items():
        d=load(native,v)
        if d['mask_sha256']!=item['mask_sha256'] or d['size']!=item['size']:raise ValueError(f'{v}: mask registration mismatch')
        records=[]
        for anchor in item['targets']:
            if not anchor.get('score_enabled',True):continue
            values=measurements(d,v,anchor['t'])
            for side in ['image_left','image_right'] if v=='front' else ['profile']:
                for k,target in anchor['metrics'].items():
                    actual=values.get((side,k));g=target['goal'];tol=target['tolerance']
                    records.append(dict(t=anchor['t'],landmark=anchor['landmark'],side=side,metric=k,actual=actual,goal=g,tolerance=tol,actual_px=actual*scale(d,v) if actual is not None else None,goal_px=g*scale(d,v),outside_band_units=max(0,abs(actual-g)/tol-1) if actual is not None else None))
        valid=[r for r in records if r['actual'] is not None]
        result['views'][v]=dict(records=records,missing=len(records)-len(valid),in_band=sum(r['outside_band_units']==0 for r in valid),measured=len(valid),mean_outside_band_units=sum(r['outside_band_units'] for r in valid)/len(valid) if valid else None)
    return result
def overlay(a,native,output):
    font=ImageFont.truetype('DejaVuSans.ttf',15);title=ImageFont.truetype('DejaVuSans.ttf',21)
    for v,item in a['views'].items():
        d=load(native,v);w,h=d['size'];c=(w-1)/2;sc=scale(d,v);canvas=d['mask'].convert('RGBA')
        actual=Image.new('RGBA',(w,h));ap=actual.load();gp=d['geom'].load()
        for y in range(h):
            for x in range(w):
                if dom(gp[x,y],1,100,30):ap[x,y]=(80,225,95,66)
        canvas=Image.alpha_composite(canvas,actual);target=Image.new('RGBA',(w,h));dr=ImageDraw.Draw(target)
        for side,sign in [('left',-1),('right',1)] if v=='front' else [('profile',d['sign'])]:
            if not item['targets']:continue
            lines=[]
            for k in ['inner','outer'] if v=='front' else ['rear','leading']:
                points=[];low=[];high=[]
                for anchor in item['targets']:
                    t=anchor['metrics'][k];y=row(d,anchor['t']);points.append((c+sign*t['goal']*sc,y));low.append((c+sign*(t['goal']-t['tolerance'])*sc,y));high.append((c+sign*(t['goal']+t['tolerance'])*sc,y))
                dr.polygon(low+high[::-1],fill=(32,205,245,35));lines.append(points)
            if v=='front':dr.polygon(lines[0]+lines[1][::-1],fill=(26,179,217,27))
            for points in lines:
                dr.line(points,fill=(38,230,255,255),width=3)
                for x,y in points:dr.ellipse((x-2,y-2,x+2,y+2),fill=(255,207,96,255))
        canvas=Image.alpha_composite(canvas,target);dr=ImageDraw.Draw(canvas)
        dr.rectangle((0,0,w,92),fill=(21,27,34,255))
        dr.text((16,10),f'V26 authored target | {v.upper()} | not photo-registered',font=title,fill='white')
        dr.text((16,40),'Cyan = estimated goal / band; green tint = actual V25 hair; red = bare face',font=font,fill='#c9d5df')
        dr.text((16,62),item.get('guardrail','Gold dots = height anchors; contours only, not occupancy or acceptance.'),font=font,fill='#c9d5df')
        for anchor in item['targets']:
            y=round(row(d,anchor['t']));dr.line((12,y,150,y),fill=(135,160,174,255),width=1)
            dr.text((16,y-17),f"{anchor['t']:.2f} {anchor['landmark']}",font=font,fill='white')
        canvas.convert('RGB').save(output/f'{v}-target-overlay.png')
def main():
    p=argparse.ArgumentParser(description=__doc__);sub=p.add_subparsers(dest='action',required=True)
    q=sub.add_parser('author');q.add_argument('--references',type=Path,required=True);q.add_argument('--native',type=Path,required=True);q.add_argument('--anatomy',type=Path,required=True);q.add_argument('--output',type=Path,required=True)
    q=sub.add_parser('score');q.add_argument('--atlas',type=Path,required=True);q.add_argument('--native',type=Path,required=True);q.add_argument('--output',type=Path,required=True)
    a=p.parse_args()
    if a.action=='author':
        atlas=author(a.references,a.native,a.anatomy);(a.output/'target-atlas.json').write_text(json.dumps(atlas,indent=2)+'\n');overlay(atlas,a.native,a.output);result=score(atlas,a.native);out=a.output/'v25-score.json'
    else:
        atlas=json.loads(a.atlas.read_text());result=score(atlas,a.native);out=a.output
    out.write_text(json.dumps(result,indent=2)+'\n')
    for v,r in result['views'].items():print(v,'in band',r['in_band'],'/',r['measured'],'missing',r['missing'],'mean outside',r['mean_outside_band_units'])
if __name__=='__main__':main()
