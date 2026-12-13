"""Sample deterministic original/candidate strands against posed body triangles.
Nearest-face signed distance is a local contact diagnostic, not a watertight
inside/outside proof. Samples every knot and edge midpoint excluding root.
Run inside Blender with --input, --candidate, --output and optional --count.
"""
import argparse
import json
from pathlib import Path
import struct
import sys
import time
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0,str(Path(__file__).resolve().parent))
from groom_coil_regeneration_experiment import RECORD, random01


def main():
    p=argparse.ArgumentParser();p.add_argument('--input',required=True,type=Path);p.add_argument('--candidate',required=True,type=Path);p.add_argument('--output',required=True,type=Path);p.add_argument('--count',type=int,default=4096);a=p.parse_args(sys.argv[sys.argv.index('--')+1:])
    raw=(a.input/'body.bin').read_bytes(); n,m=struct.unpack_from('<II',raw)
    verts=np.frombuffer(raw,'<f4',count=3*n,offset=8).reshape(-1,3)
    faces=np.frombuffer(raw,'<i4',count=m,offset=8+12*n).reshape(-1,3)[:,[0,2,1]]
    tree=BVHTree.FromPolygons(verts.tolist(),faces.tolist(),all_triangles=True)
    old=np.frombuffer((a.input/'curves.bin').read_bytes(),dtype=RECORD,offset=8);new=np.frombuffer((a.candidate/'curves.bin').read_bytes(),dtype=RECORD,offset=8)
    if len(old)!=len(new) or not np.array_equal(old['id'],new['id']) or not 1<=a.count<=len(old): raise ValueError('Mismatched sources/count')
    chosen=np.argsort(random01(old['id'],113))[:a.count]; report={}; at=time.monotonic()
    for name,data in [('original',old),('candidate',new)]:
        n_bad=0;bad_points=0;deepest=0.;signed=[]
        for row in data[chosen]['points']:
            samples=np.concatenate((row[1:],(row[1:]+row[:-1])*0.5))
            bad=False
            for xyz in samples:
                point=Vector(xyz);loc,normal,index,distance=tree.find_nearest(point)
                if loc is None: raise ValueError('No nearest face')
                d=(point-loc).dot(normal);signed.append(d)
                if d < -0.0001: bad=True;bad_points+=1;deepest=min(deepest,d)
            n_bad+=int(bad)
        report[name]={'sampled_strands':a.count,'sampled_points':len(signed),'strands_below_minus_0_1mm':n_bad,'points_below_minus_0_1mm':bad_points,'deepest_m':deepest,'p01_signed_m':float(np.percentile(signed,1))}
    report['elapsed_s']=time.monotonic()-at;report['limits']='Nearest face normal sign, 4096 deterministic fibres by ID hash by default; knot and midpoint tests only, not continuous collision or whole-body inside/outside.'
    a.output.write_text(json.dumps(report,indent=2)); print(json.dumps(report))

if __name__=='__main__': main()
