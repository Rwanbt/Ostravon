"""Independent tight-coil source prototype, on the exported 42-knot 4C master.
Root/first edge, every edge length, source IDs, per-knot radii and body remain
unchanged. This is an offline hypothesis test, not a production author tool.
The macro axis combines the local root normal and low-frequency guide drift;
individual tangent integration avoids copies of a parent's curl phase.
Run in Blender's Python (NumPy is bundled). No render or external assets here.
"""
import argparse
import json
from pathlib import Path
import shutil
import struct
import sys
import time
import numpy as np

N_KNOTS = 42
RECORD = np.dtype([('id','<u4'),('count','<u4'),('width','<f4'),('tone','<f4'),('pins','<u4'),('points','<f4',(N_KNOTS,3)),('radii','<f4',(N_KNOTS,))])


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def random01(ids, salt):
    x = (ids.astype(np.uint64)*747796405 + 2891336453 + salt*277803737) & 0xffffffff
    x = ((x ^ (x >> 16))*2246822519) & 0xffffffff
    return (x ^ (x >> 13)).astype(np.float64)/2**32


def generate(p, ids, tilt=0.32):
    edges=np.linalg.norm(np.diff(p,axis=1),axis=2)
    normal=unit(p[:,1]-p[:,0])
    # Over several loops, the parent's macro direction is the projected drift,
    # not its phase-dependent local tangents. Use the actual root normal for lift.
    drift=p[:,12:36].mean(axis=1)-p[:,0]
    lateral=drift-(drift*normal).sum(axis=1,keepdims=True)*normal
    ref=np.zeros_like(normal); ref[:,0]=1
    ref=np.where((np.abs(normal[:,0])>0.8)[:,None],np.array([0.,0.,1.]),ref)
    fallback=unit(np.cross(normal,ref))
    lateral=np.where((np.linalg.norm(lateral,axis=1)>1e-5)[:,None],unit(lateral),fallback)
    side=unit(np.cross(normal,lateral))
    az=(random01(ids,1)-0.5)*1.5
    flow=lateral*np.cos(az)[:,None]+side*np.sin(az)[:,None]
    tilt_i=tilt*(0.6+0.8*random01(ids,2))
    phase=2*np.pi*random01(ids,3)
    period=0.018*(0.78+0.44*random01(ids,4))
    deviation=np.deg2rad(77+8*random01(ids,5))
    wobble=2*np.pi*random01(ids,6)
    q=np.empty_like(p); q[:,:2]=p[:,:2]
    arc=edges[:,0].copy()
    axis=normal.copy(); basis=lateral.copy()
    for i in range(1,N_KNOTS-1):
        # Smoothly introduce the guide's macro sweep while retaining outward lift.
        t=arc/edges.sum(axis=1)
        bend=tilt_i*np.clip(t*3,0,1)
        desired=unit(normal+flow*bend[:,None]+side*(0.12*np.sin(2*np.pi*t+wobble)*t)[:,None])
        # Parallel transport via projection; no world-axis frame flips.
        basis=unit(basis-(basis*desired).sum(axis=1,keepdims=True)*desired)
        axis=desired; other=unit(np.cross(axis,basis))
        theta=phase+2*np.pi*arc/period+0.22*np.sin(2*np.pi*t+wobble)
        ramp=np.clip((arc-edges[:,0])/(period*0.40),0,1)
        ramp=ramp*ramp*(3-2*ramp)
        angle=deviation*ramp*(1-0.04*np.sin(2*np.pi*t+wobble))
        tangent=axis*np.cos(angle)[:,None]+(basis*np.cos(theta)[:,None]+other*np.sin(theta)[:,None])*np.sin(angle)[:,None]
        # Conservative root tangent-plane constraint. Not full body collision.
        height=((q[:,i]-p[:,0])*normal).sum(axis=1)
        dot=(tangent*normal).sum(axis=1)
        lower=np.clip((0.0002-height)/edges[:,i],-1,1)
        corrected=unit(tangent-dot[:,None]*normal)*np.sqrt(np.maximum(0,1-lower**2))[:,None]+normal*lower[:,None]
        tangent=unit(np.where((dot<lower)[:,None],corrected,tangent))
        q[:,i+1]=q[:,i]+tangent*edges[:,i,None]
        arc+=edges[:,i]
    return q, normal


def main():
    parser=argparse.ArgumentParser(); parser.add_argument('--input',required=True,type=Path); parser.add_argument('--output',required=True,type=Path); parser.add_argument('--tilt',type=float,default=0.32)
    a=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else None)
    if not 0<=a.tilt<=0.8 or a.output.exists() or a.input.resolve()==a.output.resolve(): raise ValueError('Invalid tilt/output')
    meta=json.loads((a.input/'oracle.json').read_text()); raw=bytearray((a.input/'curves.bin').read_bytes())
    if raw[:4]!=b'OGR1' or meta['profile']!=9 or len(raw)!=meta['bytes']: raise ValueError('Expected OGR1 4C fixture')
    n,=struct.unpack_from('<I',raw,4)
    if not 1<=n<=98304 or n!=meta['sources'] or meta['points']!=N_KNOTS*n or len(raw)!=8+RECORD.itemsize*n: raise ValueError('Unexpected fixture topology')
    data=np.frombuffer(raw, dtype=RECORD,offset=8,count=n)
    if not np.all(data['count']==N_KNOTS) or np.any(data['pins']) or np.any(np.diff(data['id'].astype(np.int64))<=0) or data['id'][-1]>=98304: raise ValueError('Invalid source ID or pinned fixture')
    if not np.isfinite(data['points']).all() or not np.isfinite(data['radii']).all() or np.any(data['radii']<=0): raise ValueError('Invalid geometry')
    started=time.monotonic(); before_length=after_length=0.; max_error=max_edge_error=max_turn=0.; rejected=0; displacement=[]; heights=[]; old_heights=[]; plane_min=float('inf')
    for i in range(0,n,2048):
        batch=data[i:i+2048]; p=batch['points'].astype(np.float64)
        q, normal=generate(p,batch['id'],a.tilt); q=q.astype(np.float32)
        old=np.linalg.norm(np.diff(p,axis=1),axis=2); delta=np.diff(q.astype(np.float64),axis=1); new=np.linalg.norm(delta,axis=2)
        turns=np.degrees(np.arccos(np.clip((unit(delta[:,1:])*unit(delta[:,:-1])).sum(axis=2),-1,1)))
        h=((q.astype(np.float64)-p[:,:1])*normal[:,None]).sum(axis=2)
        error=np.abs(new.sum(axis=1)-old.sum(axis=1)); edge_error=np.abs(new-old).max(axis=1)
        valid=np.isfinite(q).all(axis=(1,2)) & (old.min(axis=1)>1e-6) & (error<2e-6) & (edge_error<5e-7) & (turns.max(axis=1)<110) & (h[:,1:].min(axis=1)>=-1e-6)
        rejected+=int((~valid).sum()); q=np.where(valid[:,None,None],q,p.astype(np.float32)); new=np.linalg.norm(np.diff(q.astype(np.float64),axis=1),axis=2)
        if not np.array_equal(q[:,:2],p[:,:2].astype(np.float32)): raise ValueError('Root constraint violated')
        before_length+=float(old.sum()); after_length+=float(new.sum()); max_error=max(max_error,float(np.abs(new.sum(axis=1)-old.sum(axis=1)).max())); max_edge_error=max(max_edge_error,float(np.abs(new-old).max()))
        if valid.any():
            max_turn=max(max_turn,float(turns[valid].max())); plane_min=min(plane_min,float(h[valid,1:].min()))
        displacement.extend(np.linalg.norm(q.astype(np.float64)-p,axis=2).max(axis=1).tolist()); heights.extend((((q.astype(np.float64)-p[:,:1])*normal[:,None]).sum(axis=2)).max(axis=1).tolist()); old_heights.extend((((p-p[:,:1])*normal[:,None]).sum(axis=2)).max(axis=1).tolist())
        batch['points']=q
    a.output.mkdir(parents=True)
    for f in ['body.bin','skin.png']:
        if (a.input/f).exists(): shutil.copy2(a.input/f,a.output/f)
    (a.output/'curves.bin').write_bytes(raw); meta['source_length_m']=after_length; meta['limits']+=' Independent coil regeneration experiment; roots/first edge and edge lengths retained, tangent-plane clearance only, not full mesh collision-qualified.'
    (a.output/'oracle.json').write_text(json.dumps(meta,indent=2))
    result={'sources':n,'accepted':n-rejected,'rejected':rejected,'tilt':a.tilt,'source_length_m':before_length,'candidate_length_m':after_length,'max_length_error_m':max_error,'max_edge_error_m':max_edge_error,'max_accepted_turn_deg':max_turn,'min_accepted_root_plane_height_m':plane_min if np.isfinite(plane_min) else None,'p95_displacement_m':float(np.percentile(displacement,95)),'p50_height_before_m':float(np.median(old_heights)),'p50_height_after_m':float(np.median(heights)),'elapsed_s':time.monotonic()-started}
    (a.output/'regeneration-review.json').write_text(json.dumps(result,indent=2)); print(json.dumps(result))

if __name__=='__main__': main()
