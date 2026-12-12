"""Render exact OGR1 centerlines using native Blender hair curves and Cycles.
Run inside Blender: blender -b --factory-startup --python this.py --
  --input /absolute/oracle --output /absolute/captures --views Front Left
Source geometry/cameras are matched, materials and light transport independent.
"""
import argparse
import json
import math
from pathlib import Path
import struct
import sys
import time
import bpy
import numpy as np
from mathutils import Matrix, Vector


def args():
    p = argparse.ArgumentParser()
    p.add_argument('--input', type=Path, required=True)
    p.add_argument('--output', type=Path, required=True)
    p.add_argument('--views', nargs='+', default=['Front', 'Left'])
    p.add_argument('--samples', type=int, default=24)
    p.add_argument('--device', choices=['OPTIX', 'CUDA', 'CPU'], default='OPTIX')
    return p.parse_args(sys.argv[sys.argv.index('--')+1:])


def convert(points):
    # Godot Y-up -> Blender Z-up (proper rotation, no mirroring).
    return np.ascontiguousarray(points[..., [0, 2, 1]] * np.array([1,-1,1], dtype=np.float32))


def transform(value):
    def cv(a): return Vector((a[0], -a[2], a[1]))
    x,y,z = [cv(value[k]) for k in ('x','y','z')]
    m = Matrix((x,y,z)).transposed().to_4x4()
    m.translation = cv(value['origin'])
    return m


def read_curves(path, meta):
    raw = memoryview(path.read_bytes())
    if len(raw) != meta['bytes'] or len(raw)>140_000_000 or raw[:4]!=b'OGR1':
        raise ValueError('Invalid OGR1 length/magic')
    n, = struct.unpack_from('<I', raw, 4)
    total = int(meta['points'])
    if n!=meta['sources'] or not 1<=n<=98304 or not 2*n<=total<=64*n:
        raise ValueError('Invalid source counts')
    positions = np.empty((total,3), dtype=np.float32)
    radii = np.empty(total, dtype=np.float32)
    ids = np.empty(n, dtype=np.int32)
    widths = np.empty(n, dtype=np.float32)
    tones = np.empty(n, dtype=np.float32)
    counts = []
    pins = {}
    cursor, offset, length = 0, 8, 0.0
    for i in range(n):
        id_, count, width, tone, pin_count = struct.unpack_from('<IIffI', raw, offset)
        offset += 20
        if not 2<=count<=64 or pin_count>8 or not 0<=id_<98304 or (i and id_<=ids[i-1]) or cursor+count>total or not math.isfinite(width) or not 0<width<=2 or not math.isfinite(tone) or not 0<=tone<=1:
            raise ValueError('Invalid strand header')
        if pin_count:
            pins[str(id_)]=list(struct.unpack_from('<'+'f'*pin_count, raw, offset))
        offset += 4*pin_count
        p = np.frombuffer(raw, dtype='<f4', count=3*count, offset=offset).reshape(count,3)
        offset += count*12
        r = np.frombuffer(raw, dtype='<f4', count=count, offset=offset)
        offset += count*4
        if not np.isfinite(p).all() or not np.isfinite(r).all() or not (r>0).all():
            raise ValueError('Nonfinite source/radius')
        length += float(np.linalg.norm(np.diff(p.astype(np.float64),axis=0),axis=1).sum())
        positions[cursor:cursor+count]=p
        radii[cursor:cursor+count]=r
        ids[i],widths[i],tones[i]=id_,width,tone
        counts.append(count)
        cursor+=count
    if cursor!=total or offset!=len(raw) or abs(length-meta['source_length_m'])>max(1e-4,length*1e-5):
        raise ValueError(f'Source accounting mismatch {cursor=} {offset=} {length=}')
    return convert(positions), radii, ids, widths, tones, counts, pins, length


def srgb(c):
    return c/12.92 if c<=0.04045 else ((c+0.055)/1.055)**2.4


def body_mesh(root, meta):
    raw = memoryview((root/'body.bin').read_bytes())
    n, m = struct.unpack_from('<II',raw)
    if n!=meta['body_vertices'] or m!=3*meta['body_triangles'] or len(raw)!=8+20*n+4*m or m%3:
        raise ValueError('Invalid body snapshot')
    xyz = np.frombuffer(raw, dtype='<f4',count=3*n,offset=8).reshape(n,3)
    indices = np.frombuffer(raw,dtype='<i4',count=m,offset=8+12*n).reshape(-1,3)
    uvs=np.frombuffer(raw,dtype='<f4',count=2*n,offset=8+12*n+4*m).reshape(-1,2)
    if not np.isfinite(xyz).all() or not np.isfinite(uvs).all() or indices.min()<0 or indices.max()>=n:
        raise ValueError('Invalid body topology')
    mesh=bpy.data.meshes.new('Exact posed body')
    # Godot clockwise front faces -> Blender counterclockwise.
    mesh.from_pydata(convert(xyz).tolist(),[],indices[:,[0,2,1]].tolist())
    mesh.update()
    mesh.polygons.foreach_set('use_smooth',np.ones(len(mesh.polygons),dtype=bool))
    loop_ids=np.empty(len(mesh.loops),dtype=np.int32)
    mesh.loops.foreach_get('vertex_index',loop_ids)
    uv=uvs[loop_ids].copy()
    uv[:,1]=1-uv[:,1]
    mesh.uv_layers.new(name='Source UV').data.foreach_set('uv',uv.ravel())
    obj=bpy.data.objects.new('Exact posed body',mesh)
    bpy.context.collection.objects.link(obj)
    mat=bpy.data.materials.new('Independent skin approximation'); mat.use_nodes=True
    bsdf=mat.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Roughness'].default_value=0.57
    bsdf.inputs['Base Color'].default_value=tuple(srgb(c) for c in meta['skin_tone'][:3])+(1,)
    if meta.get('skin_texture'):
        tex=mat.node_tree.nodes.new('ShaderNodeTexImage')
        tex.image=bpy.data.images.load(str(root/meta['skin_texture']))
        mat.node_tree.links.new(tex.outputs['Color'],bsdf.inputs['Base Color'])
    mesh.materials.append(mat)
    return obj


def main():
    a=args(); a.input=a.input.resolve(); a.output=a.output.resolve()
    a.output.mkdir(parents=True,exist_ok=True)
    if not 1<=a.samples<=256: raise ValueError('Invalid sample count')
    meta=json.loads((a.input/'oracle.json').read_text())
    start=time.monotonic()
    pos,radii,ids,widths,tones,counts,pins,length=read_curves(a.input/'curves.bin',meta)
    bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
    body=body_mesh(a.input,meta)
    curves=bpy.data.hair_curves.new('Exact source strands')
    curves.add_curves(counts)
    curves.attributes['position'].data.foreach_set('vector',pos.ravel())
    curves.attributes.new('radius','FLOAT','POINT').data.foreach_set('value',radii)
    curves.attributes.new('source_id','INT','CURVE').data.foreach_set('value',ids)
    curves.attributes.new('source_width','FLOAT','CURVE').data.foreach_set('value',widths)
    curves.attributes.new('source_tone','FLOAT','CURVE').data.foreach_set('value',tones)
    # Native Curves default to polyline; preserve the exported knots rather than
    # smoothing/resampling them before rendering. Cycles uses round curves.
    if len(curves.curves)!=meta['sources'] or len(curves.points)!=meta['points']:
        raise ValueError('Blender source accounting mismatch')
    obj=bpy.data.objects.new('Exact source strands',curves); bpy.context.collection.objects.link(obj)
    mat=bpy.data.materials.new('Cycles principled hair'); mat.use_nodes=True
    nodes=mat.node_tree.nodes; nodes.clear()
    bsdf=nodes.new('ShaderNodeBsdfHairPrincipled'); bsdf.parametrization='COLOR'
    bsdf.inputs['Color'].default_value=tuple(srgb(c) for c in meta['hair_color'][:3])+(1,)
    bsdf.inputs['Roughness'].default_value=meta['roughness']
    bsdf.inputs['Radial Roughness'].default_value=0.4
    bsdf.inputs['Random Roughness'].default_value=0.0
    out=nodes.new('ShaderNodeOutputMaterial'); mat.node_tree.links.new(bsdf.outputs[0],out.inputs['Surface'])
    curves.materials.append(mat)
    scene=bpy.context.scene; scene.render.engine='CYCLES'
    scene.cycles.samples=a.samples; scene.cycles.use_denoising=True
    scene.cycles.max_bounces=8; scene.cycles.diffuse_bounces=3; scene.cycles.glossy_bounces=6
    scene.cycles.transparent_max_bounces=8
    scene.cycles_curves.shape='THICK'
    scene.cycles_curves.subdivisions=0
    device_names=[]
    if a.device!='CPU':
        prefs=bpy.context.preferences.addons['cycles'].preferences
        prefs.compute_device_type=a.device; prefs.refresh_devices()
        for dev in prefs.devices:
            dev.use=dev.type==a.device
            if dev.use: device_names.append(dev.name)
        if not device_names: raise RuntimeError('Requested GPU unavailable')
        scene.cycles.device='GPU'
    else:
        scene.cycles.device='CPU'; device_names=['CPU']
    scene.render.resolution_x,scene.render.resolution_y=map(int,meta['size'])
    scene.render.resolution_percentage=100; scene.render.image_settings.file_format='PNG'
    scene.view_settings.view_transform='AgX'
    scene.world=bpy.data.worlds.new('Independent ambient lighting'); scene.world.use_nodes=True
    wnodes=scene.world.node_tree.nodes; wnodes.clear(); links=scene.world.node_tree.links
    ambient=wnodes.new('ShaderNodeBackground'); ambient.inputs['Color'].default_value=tuple(srgb(x) for x in meta['ambient_color'][:3])+(1,)
    ambient.inputs['Strength'].default_value=meta['ambient_energy']
    bg=wnodes.new('ShaderNodeBackground'); bg.inputs['Color'].default_value=tuple(srgb(x) for x in meta['background_color'][:3])+(1,); bg.inputs['Strength'].default_value=1
    ray=wnodes.new('ShaderNodeLightPath'); mix=wnodes.new('ShaderNodeMixShader'); out=wnodes.new('ShaderNodeOutputWorld')
    links.new(ray.outputs['Is Camera Ray'],mix.inputs[0]); links.new(ambient.outputs[0],mix.inputs[1]); links.new(bg.outputs[0],mix.inputs[2]); links.new(mix.outputs[0],out.inputs[0])
    for i,info in enumerate(meta['lights']):
        data=bpy.data.lights.new(f'Source light {i}','SUN'); data.energy=info['energy']; data.color=tuple(info['color'][:3]); data.angle=math.radians(1)
        light=bpy.data.objects.new(data.name,data); bpy.context.collection.objects.link(light); light.matrix_world=transform(info['transform'])
    camera_data=bpy.data.cameras.new('Source camera'); camera=bpy.data.objects.new('Source camera',camera_data); bpy.context.collection.objects.link(camera); scene.camera=camera
    rows=[]
    print('ORACLE_READY',json.dumps({'sources':len(ids),'points':len(pos),'length_m':length,'device':device_names,'setup_s':time.monotonic()-start}),flush=True)
    for view in a.views:
        info=meta['cameras'][view]; camera.matrix_world=transform(info['transform'])
        camera_data.clip_start=info['near']; camera_data.clip_end=info['far']
        vertical=info['keep_aspect']==1
        camera_data.sensor_fit='VERTICAL' if vertical else 'HORIZONTAL'
        if info['projection']==1:
            camera_data.type='ORTHO'; camera_data.ortho_scale=info['ortho_size']
        elif info['projection']==0:
            camera_data.type='PERSP'; sensor=camera_data.sensor_height if vertical else camera_data.sensor_width
            camera_data.lens=sensor/(2*math.tan(math.radians(info['fov_deg'])/2))
        else: raise ValueError('Unsupported camera projection')
        scene.render.filepath=str(a.output/(view.lower()+'-cycles.png'))
        at=time.monotonic(); bpy.ops.render.render(write_still=True)
        rows.append({'view':view,'render_s':time.monotonic()-at,'file':scene.render.filepath})
    result={'sources':len(ids),'points':len(pos),'length_m':length,'device':device_names,'samples':a.samples,'body_vertices':len(body.data.vertices),'body_triangles':len(body.data.polygons),'pin_strands':len(pins),'views':rows,'limits':meta['limits'],'total_s':time.monotonic()-start}
    (a.output/'cycles-review.json').write_text(json.dumps(result,indent=2))
    print('ORACLE_RESULT',json.dumps(result),flush=True)


if __name__=='__main__': main()
