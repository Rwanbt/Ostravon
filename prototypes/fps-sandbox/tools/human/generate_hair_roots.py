"""Export deterministic follicles attached to the canonical HM08 body surface.

Run inside Blender against the generated human_foundation.blend, not a raw MPFB
authoring file. Godot coordinates are (x, z, -y). Position deltas are quantized
at 50 micrometres, normal deltas at 1e-4; all morphs keep their original names.
"""

import argparse
import hashlib
import json
import struct
import sys
import zlib
from pathlib import Path

import bpy
import numpy as np


SEED = 21763
COUNTS = (2200, 1000, 360)
NAMES = ("scalp", "beard", "moustache")


def xyz(values):
    result = np.asarray(values, dtype=np.float32)[:, [0, 2, 1]].copy()
    result[:, 2] *= -1
    return result


def normalize(values):
    return values / np.maximum(np.linalg.norm(values, axis=-1, keepdims=True), 1e-8)


def positions(key):
    buf = np.empty(len(key.data)*3, dtype=np.float32)
    key.data.foreach_get("co", buf)
    return xyz(buf.reshape(-1, 3))


def scalp_values(p, n):
    x,y,z = p.T
    front = np.clip((z-0.045)/0.09,0,1)
    line = 1.503+0.078*front**1.5
    valid = (y > line-0.018) & (np.abs(x)<0.077) & ((y>1.565)|(z<0.064))
    valid &= n[:,1]>-0.65
    temple_x = np.clip((np.abs(x)-0.027)/(0.066-0.027),0,1)
    temple_z = np.clip((z-0.075)/(0.14-0.075),0,1)
    temple = temple_x**2*(3-2*temple_x)*temple_z**2*(3-2*temple_z)
    return valid, y-line, temple


def face_regions(p,n,uv):
    x,y,z = p.T
    u,v = uv.T
    face = (z>0.065) & (u>0.77) & (u<0.995) & (v>0.32) & (v<0.65) & (n[:,2]>0.05)
    beard = face & (y>1.425) & (y<1.543) & (
        ((u>0.923)&(y<1.48)) | ((np.abs(x)>0.027)&(y<1.513)) |
        ((np.abs(x)>0.048)&(y<1.543)))
    beard &= np.abs(x)<0.073
    moustache = face & (u>0.890) & (u<0.909) & (y>1.489) & (y<1.51) & (np.abs(x)<0.036) & (z>0.116)
    return beard,moustache


def scalp_atlas(mesh, base, normals, tri, tri_uv, path):
    """Rasterize scalp coverage on the original UVs, not an assumed image."""
    size = 1024
    atlas = np.zeros((size,size,4), dtype=np.uint8)
    facial = np.zeros_like(atlas)
    for vertices, uv in zip(tri,tri_uv):
        q = base[vertices]
        if q[:,1].max()<1.405:
            continue
        pix = uv.copy()
        pix[:,1] = 1-pix[:,1]
        pix *= size
        low = np.maximum(0,np.floor(pix.min(axis=0)).astype(int))
        high = np.minimum(size-1,np.ceil(pix.max(axis=0)).astype(int))
        if np.any(high<low):
            continue
        xs,ys = np.meshgrid(np.arange(low[0],high[0]+1),np.arange(low[1],high[1]+1))
        points = np.column_stack((xs.ravel()+0.5,ys.ravel()+0.5))
        matrix = np.stack((pix[1]-pix[0],pix[2]-pix[0]),axis=1)
        if abs(np.linalg.det(matrix))<1e-8:
            continue
        bc = (points-pix[0]) @ np.linalg.inv(matrix).T
        weights = np.column_stack((1-bc.sum(axis=1),bc))
        inside = (weights>=-0.0001).all(axis=1)
        if not inside.any():
            continue
        weights = weights[inside]
        points3 = weights@q
        normal3 = normalize(weights@normals[vertices])
        xx_all,yy_all = xs.ravel()[inside],ys.ravel()[inside]
        beard,moustache = face_regions(points3,normal3,weights@uv)
        mask = beard|moustache
        fx,fy = xx_all[mask],yy_all[mask]
        facial[fy,fx,0] = np.rint(np.clip(np.abs(points3[mask,0])/0.08,0,1)*255).astype(np.uint8)
        facial[fy,fx,1] = np.rint(np.clip((points3[mask,1]-1.405)/0.16,0,1)*255).astype(np.uint8)
        facial[fy,fx,2] = beard[mask].astype(np.uint8)*255
        facial[fy,fx,3] = moustache[mask].astype(np.uint8)*255
        valid, margin, temple = scalp_values(points3, normal3)
        xx,yy = xx_all[valid],yy_all[valid]
        atlas[yy,xx,0] = np.rint(np.clip((margin[valid]+0.02)/0.16,0,1)*255).astype(np.uint8)
        atlas[yy,xx,1] = np.rint(temple[valid]*255).astype(np.uint8)
        atlas[yy,xx,2] = 255
        atlas[yy,xx,3] = np.rint(np.clip(np.abs((weights@q)[valid,0])/0.08,0,1)*255).astype(np.uint8)
    def chunk(name,data):
        return struct.pack(">I",len(data))+name+data+struct.pack(">I",zlib.crc32(name+data)&0xffffffff)
    for data,target in ((atlas,path),(facial,path.with_name("facial_coverage.png"))):
        png = b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">2I5B",size,size,8,6,0,0,0))
        png += chunk(b"IDAT",zlib.compress(b"".join(b"\0"+row.tobytes() for row in data),9))+chunk(b"IEND",b"")
        target.write_bytes(png)
    print("Scalp atlas pixels",int(np.count_nonzero(atlas[:,:,2])))
    print("Facial atlas pixels",int(np.count_nonzero(facial[:,:,2]|facial[:,:,3])))


def roots(body, rng, output):
    mesh = body.data
    mesh.calc_loop_triangles()
    base = positions(mesh.shape_keys.key_blocks[0])
    tri = np.asarray([t.vertices[:] for t in mesh.loop_triangles], dtype=np.int32)
    uv = np.asarray([l.uv[:] for l in mesh.uv_layers.active.data], dtype=np.float32)
    tri_uv = uv[np.asarray([t.loops[:] for t in mesh.loop_triangles])]
    normals = xyz([v.normal[:] for v in mesh.vertices])
    scalp_atlas(mesh,base,normals,tri,tri_uv,output/"scalp_coverage.png")
    q = base[tri]
    area = np.linalg.norm(np.cross(q[:,1]-q[:,0], q[:,2]-q[:,0]), axis=1)*0.5
    # Sample actual triangles proportional to area, then classify by anatomy.
    area[np.min(q[:,:,1],axis=1)<1.405] = 0
    ids = rng.choice(len(tri), size=180000, p=area/area.sum())
    r = rng.random((len(ids),2))
    a = np.sqrt(r[:,0])
    weights = np.stack((1-a, a*(1-r[:,1]), a*r[:,1]),axis=1).astype(np.float32)
    verts = tri[ids]
    p = (base[verts]*weights[:,:,None]).sum(axis=1)
    n = normalize((normals[verts]*weights[:,:,None]).sum(axis=1))
    uv_sample = (tri_uv[ids]*weights[:,:,None]).sum(axis=1)
    x,y,z = p.T
    u,v = uv_sample.T
    scalp, margin, _ = scalp_values(p,n)
    # Restrict facial hair to the external face UV island and avoid lips/nostrils.
    beard,moustache = face_regions(p,n,uv_sample)
    chosen = []
    for label, count, mask in zip(NAMES, COUNTS, (scalp,beard,moustache)):
        candidates = np.flatnonzero(mask)
        if len(candidates)<count:
            raise RuntimeError(f"{label}: only {len(candidates)} candidate roots")
        selected = rng.choice(candidates, size=count, replace=False)
        chosen.extend(selected.tolist())
        print(label, "candidate roots",len(candidates),"selected",count)
    chosen = np.asarray(chosen)
    return base, verts[chosen], weights[chosen], p[chosen], n[chosen], margin[chosen]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--foundation-manifest", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    args.output.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(args.foundation_manifest.read_text())
    body = bpy.data.objects["HumanBody"]
    keys = body.data.shape_keys.key_blocks
    if [k.name for k in list(keys)[1:]] != manifest["morph_names"]:
        raise RuntimeError("Canonical morph order mismatch")
    rng = np.random.default_rng(SEED)
    base, tri, weights, p, n, margin = roots(body,rng,args.output)
    root_count = len(p)
    random_values = rng.random((root_count,3), dtype=np.float32)
    table = np.column_stack((p,n,margin,random_values)).astype("<f4")
    payload = bytearray(table.tobytes())
    base_tri = base[tri]
    base_normal = normalize(np.cross(base_tri[:,1]-base_tri[:,0],base_tri[:,2]-base_tri[:,0]))
    errors = []
    chunks = []
    for key in list(keys)[1:]:
        target_tri = positions(key)[tri]
        dp = ((target_tri-base_tri)*weights[:,:,None]).sum(axis=1)
        tn = normalize(np.cross(target_tri[:,1]-target_tri[:,0],target_tri[:,2]-target_tri[:,0]))
        dn = tn-base_normal
        data = np.column_stack((dp*20000,dn*10000))
        if np.max(np.abs(data))>32767:
            raise RuntimeError(f"Quantization overflow: {key.name}")
        encoded = np.rint(data).astype("<i2")
        chunks.append(zlib.compress(encoded.tobytes(),9))
        errors.append(float(np.max(np.abs(dp-encoded[:,:3]/20000))))
    # Header: magic, counts, stride, morph count, base bytes, then one compressed
    # delta block per morph. Blocks are decompressed only for active controls.
    header = struct.pack("<4s6I", b"OHR1", *COUNTS, 10, len(chunks), len(payload))
    blob = header+payload+b"".join(struct.pack("<I",len(c))+c for c in chunks)
    path = args.output/"hair_roots.bin"
    path.write_bytes(blob)
    meta = {"schema":1,"seed":SEED,"counts":dict(zip(NAMES,COUNTS)),
            "morph_names":manifest["morph_names"],
            "foundation_glb_sha256":manifest["glb_sha256"],
            "binary_sha256":hashlib.sha256(blob).hexdigest(),
            "scalp_coverage_sha256":hashlib.sha256((args.output/"scalp_coverage.png").read_bytes()).hexdigest(),
            "facial_coverage_sha256":hashlib.sha256((args.output/"facial_coverage.png").read_bytes()).hexdigest(),
            "root_position_quantization_max_error_m":max(errors),
            "size_bytes":len(blob),
            "limitations":"Linear blended positions; triangle normal deltas approximate combined normals."}
    (args.output/"hair_roots.json").write_text(json.dumps(meta,indent=2)+"\n")
    print("Hair roots:",root_count,"morph blocks:",len(chunks),"bytes:",len(blob),
          "quantization max error",max(errors))


if __name__ == "__main__":
    main()
