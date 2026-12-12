"""Bounded offline source-shape A/B on the OGR1 master 4C fixture.
This is not a production grooming operator. It preserves roots, first segments,
IDs, radii, and total centerline lengths; it rejects large/degenerate changes.
No author data is changed. No claim of scalp collision or physical simulation.
"""
import argparse
import json
from pathlib import Path
import shutil
import struct
import sys
import time
import numpy as np


def smooth_center(p):
    # Symmetric one-period low pass (7 knots on the canonical 4C fixture).
    # Edge replication intentionally keeps the estimate bounded at endpoints.
    a=np.pad(p,((0,0),(3,3),(0,0)),mode='edge')
    return sum(a[:,i:i+p.shape[1],:] for i in range(7))/7.0


def phase_candidate(p, ids, strength):
    center=smooth_center(p)
    tangent=np.gradient(center,axis=1)
    norms=np.linalg.norm(tangent,axis=2,keepdims=True)
    axis=tangent/np.maximum(norms,1e-10)
    # Per-fibre phase independent of parent's guide identity; no global RNG.
    hash32=(ids.astype(np.uint64)*747796405+2891336453)&0xffffffff
    hash32=((hash32^(hash32>>16))*2246822519)&0xffffffff
    phase=(hash32.astype(np.float64)/2**32-0.5)*2*np.pi*strength
    ramp=np.clip((np.arange(p.shape[1])-1)/5,0,1)
    angle=phase[:,None,None]*(ramp*ramp*(3-2*ramp))[None,:,None]
    r=p-center
    axial=np.sum(r*axis,axis=2,keepdims=True)*axis
    radial=r-axial
    q=center+axial+np.cos(angle)*radial+np.sin(angle)*np.cross(axis,radial)
    q[:,:2]=p[:,:2]
    edges=np.linalg.norm(np.diff(p,axis=1),axis=2)
    new=np.linalg.norm(np.diff(q,axis=1),axis=2)
    # Restore total length exactly about the first fixed segment.
    factor=edges[:,1:].sum(axis=1)/np.maximum(new[:,1:].sum(axis=1),1e-12)
    q[:,2:]=p[:,1:2]+(q[:,2:]-p[:,1:2])*factor[:,None,None]
    new=np.linalg.norm(np.diff(q,axis=1),axis=2)
    ratio=new/np.maximum(edges,1e-12)
    displacement=np.linalg.norm(q-p,axis=2).max(axis=1)
    valid=(np.isfinite(q).all(axis=(1,2)) & (displacement<=0.006) & (ratio.min(axis=1)>=0.35) & (ratio.max(axis=1)<=2.0) & (np.abs(new.sum(axis=1)-edges.sum(axis=1))<=2e-6) & (norms[:,2:,0].min(axis=1)>1e-7))
    return np.where(valid[:,None,None],q,p),valid


def main():
    p=argparse.ArgumentParser(); p.add_argument('--input',required=True,type=Path);p.add_argument('--output',required=True,type=Path);p.add_argument('--strength',type=float,default=1.0);a=p.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else None)
    if not 0<=a.strength<=1 or a.input.resolve()==a.output.resolve() or a.output.exists(): raise ValueError('Invalid output/strength')
    meta=json.loads((a.input/'oracle.json').read_text());raw=bytearray((a.input/'curves.bin').read_bytes())
    if meta['profile']!=9 or raw[:4]!=b'OGR1' or len(raw)!=meta['bytes']: raise ValueError('Only unpinned 4C fixture accepted')
    n,=struct.unpack_from('<I',raw,4)
    if not 1<=n<=98304 or n!=meta['sources'] or meta['points']!=42*n: raise ValueError('Expected 42 knots per strand')
    offset=8; ids=[]; offsets=[]; points=np.empty((n,42,3),dtype=np.float32)
    for i in range(n):
        id_,count,w,t,pins=struct.unpack_from('<IIffI',raw,offset); offset+=20
        if count!=42 or pins or not 0<=id_<98304 or (i and id_<=ids[-1]): raise ValueError('Invalid source or attached fixture')
        offsets.append(offset); ids.append(id_); points[i]=np.frombuffer(raw,dtype='<f4',count=126,offset=offset).reshape(42,3); offset+=42*16
    if offset!=len(raw) or not np.isfinite(points).all(): raise ValueError('Invalid payload')
    start=time.monotonic(); ids=np.array(ids,dtype=np.int32); accepted=0; length_before=length_after=0.; max_error=max_displacement=0.; ratio_min=1.; ratio_max=1.; displacements=[]
    for i in range(0,n,2048):
        q0=points[i:i+2048].astype(np.float64); q,valid=phase_candidate(q0,ids[i:i+2048],a.strength); q=q.astype(np.float32)
        before=np.linalg.norm(np.diff(q0,axis=1),axis=2); after=np.linalg.norm(np.diff(q.astype(np.float64),axis=1),axis=2)
        length_before+=float(before.sum());length_after+=float(after.sum());max_error=max(max_error,float(np.abs(after.sum(axis=1)-before.sum(axis=1)).max()))
        delta=np.linalg.norm(q.astype(np.float64)-q0,axis=2).max(axis=1);displacements.extend(delta.tolist());max_displacement=max(max_displacement,float(delta.max()));accepted+=int(valid.sum());ratio_min=min(ratio_min,float((after/before).min()));ratio_max=max(ratio_max,float((after/before).max()))
        if not np.array_equal(q[:,:2],q0[:,:2].astype(np.float32)): raise ValueError('Root segment changed')
        for k,row in enumerate(q): raw[offsets[i+k]:offsets[i+k]+42*12]=row.astype('<f4',copy=False).tobytes()
    if max_error>2.5e-6 or max_displacement>0.006001 or ratio_min<0.349 or ratio_max>2.001: raise ValueError('Geometry gates failed')
    a.output.mkdir(parents=True)
    for f in ['body.bin','skin.png']:
        if (a.input/f).exists(): shutil.copy2(a.input/f,a.output/f)
    (a.output/'curves.bin').write_bytes(raw);meta['source_length_m']=length_after; meta['limits']+=' Experimental phase diversity: exact roots/first edges, total lengths and bounded displacement; not collision-qualified.'
    (a.output/'oracle.json').write_text(json.dumps(meta,indent=2))
    result={'sources':n,'accepted':accepted,'strength':a.strength,'source_length_m':length_before,'candidate_length_m':length_after,'max_length_error_m':max_error,'max_displacement_m':max_displacement,'p95_displacement_m':float(np.percentile(displacements,95)),'min_edge_ratio':ratio_min,'max_edge_ratio':ratio_max,'elapsed_s':time.monotonic()-start}
    (a.output/'phase-review.json').write_text(json.dumps(result,indent=2)); print(json.dumps(result))

if __name__=='__main__': main()
