"""Build lush, game-ready card conifers from the CC0 fir twig atlas (VS01).

The Poly Haven fir_tree_01 source has 0.5–4.2 M triangles per tree and loses its
needles under naive decimation. This script keeps a low-poly textured trunk and
layers drooping, folded fir-branch cards using a 2x2 RGBA atlas matted from the
same CC0 twig texture, producing dense silhouettes at ~1k triangles per tree.

Run with Blender 5.3:
    blender -b --python tools/environment/vs01/build_card_conifers.py

Prerequisite: make_fir_cards.py and make_bark_copies.py have populated
Assets-Ostravon/VS01/runtime/materials/{fir_cards,fir_tree_01_bark}.
"""
from __future__ import annotations

import hashlib
import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parents[3]
LIBRARY_ROOT = REPO_ROOT.parent.parent / "Assets-Ostravon" / "VS01"
RUNTIME = LIBRARY_ROOT / "runtime"
OUT = RUNTIME / "trees" / "conifers"
CARDS = RUNTIME / "materials" / "fir_cards" / "fir_cards_rgba.png"
BARK = RUNTIME / "materials" / "fir_tree_01_bark"
DEG = math.pi / 180.0
TAU = math.pi * 2.0

# Atlas cells: key -> (col, row, preferred width/length ratio)
CELLS = {
    "a": (0, 0, 0.78),
    "b": (1, 0, 0.98),
    "c": (0, 1, 0.92),
    "d": (1, 1, 0.82),
}
VARIANTS = {
    "fircard_a": {"height": 15.5, "radius": 0.36, "max_len": 3.2, "whorls": 28, "cards": 7, "seed": 71},
    "fircard_b": {"height": 12.2, "radius": 0.31, "max_len": 2.7, "whorls": 25, "cards": 7, "seed": 133},
    "fircard_c": {"height": 17.8, "radius": 0.40, "max_len": 3.45, "whorls": 30, "cards": 8, "seed": 209},
}


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def make_bark_material() -> bpy.types.Material:
    material = bpy.data.materials.new("M_VS01_FirBark")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["IOR"].default_value = 1.45
    for short, key, colorspace in [("diffuse", "Base Color", "sRGB"), ("arm", None, "Non-Color"),
                                   ("normal", None, "Non-Color")]:
        image = bpy.data.images.load(str(BARK / f"fir_tree_01_bark_{short}_1k.jpg"), check_existing=True)
        image.colorspace_settings.name = colorspace
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        if short == "diffuse":
            links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
        elif short == "arm":
            sep = nodes.new("ShaderNodeSeparateColor")
            links.new(node.outputs["Color"], sep.inputs["Color"])
            links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
            links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
        else:
            normal = nodes.new("ShaderNodeNormalMap")
            normal.inputs["Strength"].default_value = 0.8
            links.new(node.outputs["Color"], normal.inputs["Color"])
            links.new(normal.outputs["Normal"], bsdf.inputs["Normal"])
    return material


def make_needle_material() -> bpy.types.Material:
    material = bpy.data.materials.new("M_VS01_FirNeedles")
    material.use_nodes = True
    material.use_backface_culling = False
    nodes, links = material.node_tree.nodes, material.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.84
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["IOR"].default_value = 1.35
    image = bpy.data.images.load(str(CARDS), check_existing=True)
    image.colorspace_settings.name = "sRGB"
    node = nodes.new("ShaderNodeTexImage")
    node.image = image
    node.interpolation = "Linear"
    links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
    links.new(node.outputs["Alpha"], bsdf.inputs["Alpha"])
    for attr, value in [("blend_method", "CLIP"), ("alpha_threshold", 0.38), ("shadow_method", "CLIP")]:
        try:
            setattr(material, attr, value)
        except Exception:
            pass
    return material


def build_mesh(name: str, params: dict, lod: int, materials: list[bpy.types.Material]) -> bpy.types.Object:
    rng = random.Random(int(params["seed"]) + lod * 17)
    height = float(params["height"])
    base_radius = float(params["radius"])
    max_len = float(params["max_len"])
    whorl_count = int(params["whorls"]) if lod == 0 else max(10, int(params["whorls"] * 0.54))
    cards_per_whorl = int(params["cards"]) if lod == 0 else 4
    segments = 3 if lod == 0 else 2
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Tapered trunk with shared rings (smooth normals).
    sides = 10 if lod == 0 else 7
    levels = 7 if lod == 0 else 5
    rings = []
    for iz in range(levels + 1):
        t = iz / levels
        z = height * t
        radius = base_radius * (1.0 - 0.95 * t) ** 1.08 + 0.022
        ring = []
        for ia in range(sides):
            angle = TAU * ia / sides
            ring.append(bm.verts.new((math.cos(angle) * radius, math.sin(angle) * radius, z)))
        rings.append(ring)
    for iz in range(levels):
        z0, z1 = height * iz / levels, height * (iz + 1) / levels
        for ia in range(sides):
            ib = (ia + 1) % sides
            face = bm.faces.new((rings[iz][ia], rings[iz][ib], rings[iz + 1][ib], rings[iz + 1][ia]))
            face.material_index = 0
            face.smooth = True
            for loop, (u, v) in zip(face.loops, [(ia / sides * 2.0, z0 * 0.36), ((ia + 1) / sides * 2.0, z0 * 0.36),
                                                  ((ia + 1) / sides * 2.0, z1 * 0.36), (ia / sides * 2.0, z1 * 0.36)]):
                loop[uv_layer].uv = (u, v)
    # Root flare collar.
    for ia in range(sides):
        ib = (ia + 1) % sides
        a0, a1 = TAU * ia / sides, TAU * ib / sides
        p0 = Vector((math.cos(a0) * base_radius * 1.25, math.sin(a0) * base_radius * 1.25, 0.02))
        p1 = Vector((math.cos(a1) * base_radius * 1.25, math.sin(a1) * base_radius * 1.25, 0.02))
        q0 = Vector((math.cos(a0) * base_radius * 0.95, math.sin(a0) * base_radius * 0.95, 0.55))
        q1 = Vector((math.cos(a1) * base_radius * 0.95, math.sin(a1) * base_radius * 0.95, 0.55))
        face = bm.faces.new((bm.verts.new(p0), bm.verts.new(p1), bm.verts.new(q1), bm.verts.new(q0)))
        face.material_index = 0
        face.smooth = True
        for loop, (u, v) in zip(face.loops, [(ia / sides * 2.0, 0.0), ((ia + 1) / sides * 2.0, 0.0),
                                              ((ia + 1) / sides * 2.0, 0.25), (ia / sides * 2.0, 0.25)]):
            loop[uv_layer].uv = (u, v)

    # Branch-card whorls: folded/tilted sprigs keep volume from every camera.
    cell_keys = ["b", "c", "a", "b", "c", "d", "b"]
    for whorl in range(whorl_count):
        t = (whorl + 0.35) / whorl_count
        z_root = height * (0.155 + 0.825 * t)
        length = max_len * (1.0 - 0.875 * t) ** 0.86 + 0.26
        if t > 0.93:
            length *= 0.78
        phase = whorl * 2.399963 + rng.random() * 0.55
        for card_index in range(cards_per_whorl):
            azimuth = phase + TAU * card_index / cards_per_whorl + rng.uniform(-0.16, 0.16)
            radial = Vector((math.cos(azimuth), math.sin(azimuth), 0.0))
            tangent = Vector((-math.sin(azimuth), math.cos(azimuth), 0.0))
            cell = cell_keys[(card_index + whorl * 2) % len(cell_keys)]
            col, row, aspect = CELLS[cell]
            card_len = length * rng.uniform(0.86, 1.12)
            width = card_len * aspect * (1.08 if lod == 0 else 1.14)
            # Lower branches droop; upper branches rise slightly.
            tip_rise = -0.25 + 0.36 * t
            droop = 0.20 - 0.08 * t
            # Roll each card around its radial axis so the spray is not edge-on.
            roll = (0.62 if card_index % 2 == 0 else -0.62) * (0.72 + 0.25 * rng.random())
            if card_index % 3 == 0:
                roll *= 0.35
            side_vec = (tangent * math.cos(roll) + Vector((0, 0, 1)) * math.sin(roll)).normalized()
            rise_vec = (Vector((0, 0, 1)) * math.cos(roll) - tangent * math.sin(roll)).normalized()
            u0, u1 = col * 0.5 + 0.006, (col + 1) * 0.5 - 0.006
            v_base = 1.0 - (row + 1) * 0.5 + 0.008
            v_top = 1.0 - row * 0.5 - 0.008
            # Cross-sections along the branch from trunk to tip.
            sections = []
            for seg in range(segments + 1):
                s = seg / segments
                center = radial * (0.04 + card_len * s * 0.96) + Vector((0, 0, z_root + (tip_rise * s - droop * s * s) * card_len))
                half_w = width * (0.09 + 0.91 * s ** 0.72) * 0.5
                sections.append((center, half_w, s))
            for seg in range(segments):
                c0, w0, s0 = sections[seg]
                c1, w1, s1 = sections[seg + 1]
                a = c0 - side_vec * w0
                b = c0 + side_vec * w0
                c = c1 + side_vec * w1
                d = c1 - side_vec * w1
                face = bm.faces.new((bm.verts.new(a), bm.verts.new(b), bm.verts.new(c), bm.verts.new(d)))
                face.material_index = 1
                face.smooth = False
                for loop, (u, v) in zip(face.loops, [(u0, v_base + (v_top - v_base) * s0), (u1, v_base + (v_top - v_base) * s0),
                                                      (u1, v_base + (v_top - v_base) * s1), (u0, v_base + (v_top - v_base) * s1)]):
                    loop[uv_layer].uv = (u, v)
    # Top leader: two crossed upright cards so the crown never ends as a bare pole.
    for index, azimuth in enumerate((0.4, 0.4 + math.pi * 0.5)):
        col, row, aspect = CELLS["d" if index == 0 else "a"]
        center_base = Vector((0, 0, height * 0.90))
        radial = Vector((math.cos(azimuth), math.sin(azimuth), 0))
        tangent = Vector((-math.sin(azimuth), math.cos(azimuth), 0))
        length = height * 0.115
        width = length * aspect * 1.35
        u0, u1 = col * 0.5 + 0.006, (col + 1) * 0.5 - 0.006
        v_base = 1.0 - (row + 1) * 0.5 + 0.008
        v_top = 1.0 - row * 0.5 - 0.008
        for seg in range(2):
            s0, s1 = seg * 0.5, (seg + 1) * 0.5
            p0 = center_base + Vector((0, 0, length * s0))
            p1 = center_base + Vector((0, 0, length * s1))
            w0 = width * (0.12 + 0.88 * s0) * 0.5
            w1 = width * (0.12 + 0.88 * s1) * 0.5
            face = bm.faces.new((bm.verts.new(p0 - tangent * w0), bm.verts.new(p0 + tangent * w0),
                                 bm.verts.new(p1 + tangent * w1), bm.verts.new(p1 - tangent * w1)))
            face.material_index = 1
            face.smooth = False
            for loop, (u, v) in zip(face.loops, [(u0, v_base + (v_top - v_base) * s0), (u1, v_base + (v_top - v_base) * s0),
                                                  (u1, v_base + (v_top - v_base) * s1), (u0, v_base + (v_top - v_base) * s1)]):
                loop[uv_layer].uv = (u, v)

    # Material slots must exist before bmesh writes face material indices.
    mesh = bpy.data.meshes.new(name)
    for material in materials:
        mesh.materials.append(material)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.name = name
    return obj


def export_glb(path: Path, objects: list[bpy.types.Object]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_animations=False, export_skins=False, export_morph=False,
                              export_cameras=False, export_lights=False, export_image_format="AUTO")


def render_preview(path: Path, objects: list[bpy.types.Object]) -> None:
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = 900, 640
    scene.render.image_settings.file_format = "PNG"
    try:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE"
    scene.render.filepath = str(path)
    world = bpy.data.worlds.new("PreviewWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.42, 0.5, 0.55, 1.0)
    bg.inputs["Strength"].default_value = 0.85
    bpy.ops.mesh.primitive_plane_add(size=60.0, location=(0, 0, 0))
    ground = bpy.context.active_object
    mat = bpy.data.materials.new("PreviewGround")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.16, 0.19, 0.14, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.95
    ground.data.materials.append(mat)
    bpy.ops.object.light_add(type="SUN")
    sun = bpy.context.active_object
    sun.data.energy = 4.5
    sun.data.angle = math.radians(2.0)
    sun.rotation_euler = (math.radians(52), math.radians(5), math.radians(-35))
    bpy.ops.object.light_add(type="AREA", location=(-8, -12, 6))
    fill = bpy.context.active_object
    fill.data.energy = 1500.0
    fill.data.size = 10.0
    fill.rotation_euler = ((Vector((0, 0, 6)) - fill.location).to_track_quat("-Z", "Y").to_euler())
    bpy.ops.object.camera_add(location=(16.0, -26.0, 6.4))
    camera = bpy.context.active_object
    camera.data.lens = 38.0
    camera.rotation_euler = ((Vector((0.0, 0.0, 6.7)) - camera.location).to_track_quat("-Z", "Y").to_euler())
    scene.camera = camera
    bpy.ops.render.render(write_still=True)


def main() -> int:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    OUT.mkdir(parents=True, exist_ok=True)
    bark = make_bark_material()
    needles = make_needle_material()
    objects: list[bpy.types.Object] = []
    records: list[dict] = []
    preview_copies: list[bpy.types.Object] = []
    positions = [(-6.0, 0.0), (0.0, 1.2), (6.2, 0.0)]
    for index, (name, params) in enumerate(VARIANTS.items()):
        for lod in (0, 1):
            mesh_name = f"{name}_lod{lod}"
            obj = build_mesh(mesh_name, params, lod, [bark, needles])
            objects.append(obj)
            obj.data.calc_loop_triangles()
            records.append({
                "mesh": mesh_name, "variant": name, "lod": lod, "triangles": len(obj.data.loop_triangles),
                "height_m": round(float(params["height"]), 3), "trunk_radius_m": round(float(params["radius"]), 3),
                "whorls": int(params["whorls"]) if lod == 0 else max(10, int(params["whorls"] * 0.54)),
                "cards_per_whorl": int(params["cards"]) if lod == 0 else 4,
                "materials": ["M_VS01_FirBark", "M_VS01_FirNeedles"],
                "source": "Poly Haven fir_tree_01 (CC0) twig atlas matted into alpha cards; original trunk/card mesh",
                "origin": "ground_pivot_center_xz",
            })
            if lod == 0:
                copy = obj.copy()
                copy.data = obj.data.copy()
                bpy.context.scene.collection.objects.link(copy)
                copy.location = (positions[index][0], positions[index][1], 0.0)
                preview_copies.append(copy)
    glb = OUT / "conifers.glb"
    export_glb(glb, objects)
    render_preview(OUT / "preview.png", preview_copies)
    manifest = {
        "generator": "tools/environment/vs01/build_card_conifers.py", "blender": bpy.app.version_string,
        "glb": str(glb), "glb_bytes": glb.stat().st_size, "glb_sha256": sha256_file(glb),
        "card_atlas": str(CARDS), "card_atlas_sha256": sha256_file(CARDS),
        "preview": str(OUT / "preview.png"), "meshes": records,
        "collision_box_by_letter": {"a": [0.6, 3.0, 0.6], "b": [0.52, 2.6, 0.52], "c": [0.66, 3.0, 0.66]},
    }
    (OUT / "conifers_manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print("CONIFERS_OK meshes=", len(records), "mb=", round(glb.stat().st_size / 1024**2, 2), flush=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print("CONIFERS_FAILED", repr(exc), flush=True)
        import traceback
        traceback.print_exc()
        sys.exit(1)
