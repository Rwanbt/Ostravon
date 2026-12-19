"""Original modular industrial kit + assembled abandoned pumping station (VS01).

Run with Blender 5.3:
    blender -b --python tools/environment/vs01/build_industrial_kit.py

Outputs, under Assets-Ostravon/VS01/runtime/industrial/:
  kit/industrial_kit.glb, kit/industrial_kit_collision.glb, kit/preview.png,
  kit/industrial_kit_manifest.json
  ruin/industrial_ruin.glb, ruin/industrial_ruin_collision.glb,
  ruin/industrial_ruin_manifest.json, ruin/preview.png

All geometry is authored here from primitives; textures are the CC0 Poly Haven
1K runtime copies prepared by make_material_copies.py.
"""
from __future__ import annotations

import hashlib
import json
import math
import sys
import time
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parents[3]
# Repositories live in "<workspace>/Jeux vidéo/<repo>"; the shared asset library
# lives in the sibling folder "<workspace>/Jeux vidéo/Assets-Ostravon".
GAMES_ROOT = REPO_ROOT.parent.parent
LIBRARY_ROOT = GAMES_ROOT / "Assets-Ostravon" / "VS01"
RUNTIME = LIBRARY_ROOT / "runtime"
TEX_ROOT = RUNTIME / "materials"
OUT_KIT = RUNTIME / "industrial" / "kit"
OUT_RUIN = RUNTIME / "industrial" / "ruin"
DEG = math.pi / 180.0

MATS: dict[str, bpy.types.Material] = {}
KIT: dict[str, bpy.types.Object] = {}
KIT_META: dict[str, dict] = {}


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_textured_material(name: str, asset_id: str) -> bpy.types.Material:
    folder = TEX_ROOT / asset_id
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["IOR"].default_value = 1.45
    for key, socket_name, colorspace in [
        ("diffuse", "Base Color", "sRGB"), ("arm", None, "Non-Color"), ("normal", None, "Non-Color")]:
        path = folder / f"{asset_id}_{key}_1k.jpg"
        if not path.exists():
            raise FileNotFoundError(path)
        image = bpy.data.images.load(str(path), check_existing=True)
        image.colorspace_settings.name = colorspace
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        node.location = (-560, 240 - 280 * ["diffuse", "arm", "normal"].index(key))
        if key == "diffuse":
            links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
        elif key == "arm":
            separate = nodes.new("ShaderNodeSeparateColor")
            separate.location = (-260, 60)
            links.new(node.outputs["Color"], separate.inputs["Color"])
            links.new(separate.outputs["Green"], bsdf.inputs["Roughness"])
            links.new(separate.outputs["Blue"], bsdf.inputs["Metallic"])
        else:
            normal_map = nodes.new("ShaderNodeNormalMap")
            normal_map.location = (-260, -300)
            normal_map.inputs["Strength"].default_value = 0.85
            links.new(node.outputs["Color"], normal_map.inputs["Color"])
            links.new(normal_map.outputs["Normal"], bsdf.inputs["Normal"])
    return material


def make_flat_material(name: str, color: tuple[float, float, float], roughness: float,
                       metallic: float = 0.0, emission: float = 0.0) -> bpy.types.Material:
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    bsdf = material.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission
    return material


def build_materials() -> None:
    MATS["concrete"] = make_textured_material("M_VS01_ConcreteWorn", "concrete_floor_worn_001")
    MATS["rust"] = make_textured_material("M_VS01_RustSteel", "rusty_metal_03")
    MATS["painted"] = make_textured_material("M_VS01_PaintedRust", "rusty_painted_metal")
    MATS["galvanized"] = make_textured_material("M_VS01_Galvanized", "metal_plate_02")
    MATS["corrugated"] = make_textured_material("M_VS01_Corrugated", "corrugated_iron")
    MATS["dark"] = make_textured_material("M_VS01_DarkPlate", "metal_plate")
    MATS["rubber"] = make_flat_material("M_VS01_CableRubber", (0.025, 0.027, 0.03), 0.78)
    MATS["sign"] = make_flat_material("M_VS01_SignEnamel", (0.62, 0.59, 0.5), 0.58, 0.1)
    MATS["orange"] = make_flat_material("M_VS01_SafetyOrange", (0.55, 0.16, 0.035), 0.55, 0.15)
    MATS["amber"] = make_flat_material("M_VS01_AmberLamp", (0.95, 0.42, 0.08), 0.3, 0.0, 1.8)
    MATS["darkglass"] = make_flat_material("M_VS01_CabinetGlass", (0.015, 0.02, 0.025), 0.2, 0.3)


# --- Primitive helpers ------------------------------------------------------

def box_uv(obj: bpy.types.Object, scale: float) -> None:
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv = mesh.uv_layers.active.data
    for polygon in mesh.polygons:
        normal = polygon.normal
        ax, ay, az = abs(normal.x), abs(normal.y), abs(normal.z)
        for loop_index in polygon.loop_indices:
            vertex = mesh.vertices[mesh.loops[loop_index].vertex_index].co
            if az >= ax and az >= ay:
                co = (vertex.x, vertex.y)
            elif ax >= ay:
                co = (vertex.y, vertex.z)
            else:
                co = (vertex.x, vertex.z)
            uv[loop_index].uv = (co[0] * scale, co[1] * scale)


def apply_bevel(obj: bpy.types.Object, width: float, segments: int = 2) -> None:
    if width <= 0.0:
        return
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    modifier = obj.modifiers.new("Bevel", "BEVEL")
    modifier.width = width
    modifier.segments = segments
    modifier.limit_method = "ANGLE"
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def add_box(size: tuple[float, float, float], loc: tuple[float, float, float], mat_key: str,
            bevel: float = 0.012, rot: tuple[float, float, float] = (0.0, 0.0, 0.0),
            uv_scale: float = 0.5, name: str = "part") -> bpy.types.Object:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        apply_bevel(obj, min(bevel, min(size) * 0.35), 2)
    box_uv(obj, uv_scale)
    obj.data.materials.clear()
    obj.data.materials.append(MATS[mat_key])
    return obj


def add_cyl(radius: float, depth: float, loc: tuple[float, float, float], mat_key: str,
            rot: tuple[float, float, float] = (0.0, 0.0, 0.0), vertices: int = 16,
            bevel: float = 0.0, name: str = "cyl") -> bpy.types.Object:
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel > 0.0:
        apply_bevel(obj, bevel, 2)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    obj.data.materials.clear()
    obj.data.materials.append(MATS[mat_key])
    return obj


def add_sphere(radius: float, loc: tuple[float, float, float], mat_key: str, segments: int = 12,
               name: str = "joint") -> bpy.types.Object:
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=max(6, segments // 2), radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    obj.data.materials.clear()
    obj.data.materials.append(MATS[mat_key])
    return obj


def join_parts(name: str, parts: list[bpy.types.Object], collection: bpy.types.Collection | None = None) -> bpy.types.Object:
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    obj.data.name = name
    bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if collection is not None and collection not in obj.users_collection:
        collection.objects.link(obj)
    return obj


def add_curve_tube(name: str, points: list[tuple[float, float, float]], radius: float, mat_key: str,
                   resolution: int = 12) -> bpy.types.Object:
    curve = bpy.data.curves.new(name, type="CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = resolution
    curve.bevel_depth = radius
    curve.bevel_resolution = 3
    curve.use_fill_caps = True
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for index, point in enumerate(points):
        bezier = spline.bezier_points[index]
        bezier.co = point
        bezier.handle_left_type = "AUTO"
        bezier.handle_right_type = "AUTO"
    obj = bpy.data.objects.new(name, curve)
    bpy.context.scene.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.active_object
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    obj.data.materials.clear()
    obj.data.materials.append(MATS[mat_key])
    return obj


def add_text(name: str, body: str, size: float, extrude: float, loc: tuple[float, float, float],
             mat_key: str, rot: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> bpy.types.Object:
    curve = bpy.data.curves.new(name, type="FONT")
    curve.body = body
    curve.size = size
    curve.extrude = extrude
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    obj = bpy.data.objects.new(name, curve)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = loc
    obj.rotation_euler = rot
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.active_object
    box_uv(obj, 0.6)
    obj.data.materials.clear()
    obj.data.materials.append(MATS[mat_key])
    return obj


def transformed_copy(source: bpy.types.Object, loc: tuple[float, float, float],
                     rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
                     scale: tuple[float, float, float] = (1.0, 1.0, 1.0)) -> bpy.types.Object:
    copy = source.copy()
    copy.data = source.data.copy()
    bpy.context.scene.collection.objects.link(copy)
    copy.location = loc
    copy.rotation_euler = (rot_deg[0] * DEG, rot_deg[1] * DEG, rot_deg[2] * DEG)
    copy.scale = scale
    return copy


# --- Kit piece builders -----------------------------------------------------

def make_ipn(length: float = 3.0, mat_key: str = "rust", uv_scale: float = 0.55) -> bpy.types.Object:
    height, width, flange, web = 0.26, 0.13, 0.018, 0.014
    parts = [
        add_box((length, width, flange), (0, 0, height * 0.5 - flange * 0.5), mat_key, 0.008, uv_scale=uv_scale),
        add_box((length, width, flange), (0, 0, -height * 0.5 + flange * 0.5), mat_key, 0.008, uv_scale=uv_scale),
        add_box((length, web, height - flange * 2.0), (0, 0, 0), mat_key, 0.004, uv_scale=uv_scale),
    ]
    return join_parts("ipn", parts)


def make_post(height: float = 4.0, mat_key: str = "painted") -> bpy.types.Object:
    parts = [
        add_box((0.24, 0.24, height), (0, 0, height * 0.5), mat_key, 0.014, uv_scale=0.5),
        add_box((0.42, 0.42, 0.035), (0, 0, 0.0175), mat_key, 0.01, uv_scale=0.6),
        add_box((0.4, 0.06, 0.28), (0, 0, 0.20), mat_key, 0.008, uv_scale=0.7),
        add_box((0.06, 0.4, 0.28), (0, 0, 0.20), mat_key, 0.008, uv_scale=0.7),
    ]
    for sx in (-0.15, 0.15):
        for sy in (-0.15, 0.15):
            parts.append(add_cyl(0.024, 0.075, (sx, sy, 0.072), "galvanized", vertices=10))
    parts.append(add_box((0.26, 0.26, 0.025), (0, 0, height), mat_key, 0.008, uv_scale=0.7))
    return join_parts("post", parts)


def make_guardrail(length: float = 2.0, mat_key: str = "galvanized") -> bpy.types.Object:
    half = length * 0.5
    parts = [
        add_box((length, 0.055, 0.055), (0, 0, 1.08), mat_key, 0.01, uv_scale=0.8),
        add_box((length, 0.045, 0.045), (0, 0, 0.58), mat_key, 0.008, uv_scale=0.8),
        add_box((length, 0.018, 0.12), (0, 0, 0.08), mat_key, 0.004, uv_scale=0.8),
    ]
    for x in (-half + 0.04, 0.0, half - 0.04):
        parts.append(add_box((0.06, 0.06, 1.10), (x, 0, 0.55), mat_key, 0.01, uv_scale=0.8))
        parts.append(add_box((0.18, 0.14, 0.02), (x, 0, 0.01), mat_key, 0.005, uv_scale=0.8))
    return join_parts("guardrail", parts)


def make_grating(length: float = 2.0, width: float = 1.0, mat_key: str = "galvanized",
                 origin: str = "start") -> bpy.types.Object:
    offset = length * 0.5 if origin == "start" else 0.0
    parts = [
        add_box((length, 0.055, 0.08), (offset, -width * 0.5 + 0.028, 0), mat_key, 0.008, uv_scale=0.7),
        add_box((length, 0.055, 0.08), (offset, width * 0.5 - 0.028, 0), mat_key, 0.008, uv_scale=0.7),
    ]
    cross_count = max(2, int(round(length / 0.25)))
    for index in range(cross_count + 1):
        x = index * length / cross_count
        parts.append(add_box((0.035, width - 0.08, 0.026), (x, 0, 0.005), mat_key, 0.003, uv_scale=0.8))
    bars = max(4, int(round((width - 0.1) / 0.085)))
    for index in range(bars + 1):
        y = -width * 0.5 + 0.05 + index * (width - 0.1) / bars
        parts.append(add_box((length - 0.03, 0.014, 0.028), (offset, y, 0.032), mat_key, 0.002, uv_scale=0.8))
    return join_parts("grating", parts)


def make_pipe_straight(length: float = 3.0, radius: float = 0.11, mat_key: str = "rust",
                       origin: str = "start") -> bpy.types.Object:
    offset = length * 0.5 if origin == "start" else 0.0
    parts = [
        add_cyl(radius, length, (offset, 0, 0), mat_key, rot=(0, math.pi * 0.5, 0), vertices=20),
        add_cyl(radius * 1.42, 0.07, (offset - length * 0.5 + 0.035, 0, 0), mat_key, rot=(0, math.pi * 0.5, 0), vertices=20, bevel=0.008),
        add_cyl(radius * 1.42, 0.07, (offset + length * 0.5 - 0.035, 0, 0), mat_key, rot=(0, math.pi * 0.5, 0), vertices=20, bevel=0.008),
    ]
    return join_parts("pipe_straight", parts)


def make_pipe_run_segment(a: Vector, b: Vector, radius: float, mat_key: str = "rust",
                          add_flanges: bool = True, vertices: int = 16) -> list[bpy.types.Object]:
    delta = b - a
    length = delta.length
    midpoint = (a + b) * 0.5
    quat = Vector((0, 0, 1)).rotation_difference(delta.normalized())
    rotation = quat.to_euler()
    parts = [add_cyl(radius, length, tuple(midpoint), mat_key, rot=tuple(rotation), vertices=vertices)]
    if add_flanges and length > 0.8:
        count = max(1, int(length // 1.5))
        direction = delta.normalized()
        for index in range(count):
            distance = (index + 0.5) * length / count
            center = a + direction * distance
            parts.append(add_cyl(radius * 1.38, 0.065, tuple(center), mat_key, rot=tuple(rotation), vertices=vertices, bevel=0.006))
    parts.append(add_sphere(radius * 1.03, tuple(a), mat_key, segments=12))
    parts.append(add_sphere(radius * 1.03, tuple(b), mat_key, segments=12))
    return parts


def make_elbow_arc(center: Vector, radius: float, start_angle: float, end_angle: float,
                   pipe_radius: float, mat_key: str = "rust", plane: str = "XZ", segments: int = 8) -> list[bpy.types.Object]:
    parts: list[bpy.types.Object] = []
    previous: Vector | None = None
    for index in range(segments + 1):
        angle = start_angle + (end_angle - start_angle) * index / segments
        if plane == "XZ":
            point = center + Vector((math.cos(angle) * radius, 0.0, math.sin(angle) * radius))
        elif plane == "YZ":
            point = center + Vector((0.0, math.cos(angle) * radius, math.sin(angle) * radius))
        else:
            point = center + Vector((math.cos(angle) * radius, math.sin(angle) * radius, 0.0))
        if previous is not None:
            delta = point - previous
            midpoint = (point + previous) * 0.5
            rotation = Vector((0, 0, 1)).rotation_difference(delta.normalized()).to_euler()
            parts.append(add_cyl(pipe_radius, delta.length + 0.012, tuple(midpoint), mat_key, rot=tuple(rotation), vertices=14))
        if index in (0, segments):
            parts.append(add_sphere(pipe_radius * 1.02, tuple(point), mat_key, segments=10))
        previous = point
    return parts


def make_siding_panel(width: float = 2.0, height: float = 1.8, mat_key: str = "corrugated",
                      ribs: int = 18, amplitude: float = 0.024) -> bpy.types.Object:
    mesh = bpy.data.meshes.new("siding_mesh")
    obj = bpy.data.objects.new("siding", mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    columns = ribs * 2 + 1
    rows = 4
    grid: list[list] = []
    for iz in range(rows):
        row = []
        for ix in range(columns):
            u = ix / (columns - 1)
            x = (u - 0.5) * width
            z = iz / (rows - 1) * height
            y = amplitude * math.sin(u * math.tau * ribs)
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for iz in range(rows - 1):
        for ix in range(columns - 1):
            face = bm.faces.new((grid[iz][ix], grid[iz][ix + 1], grid[iz + 1][ix + 1], grid[iz + 1][ix]))
            face.smooth = True
            for loop in face.loops:
                co = loop.vert.co
                loop[uv_layer].uv = ((co.x + width * 0.5) / width, co.z / height)
    bm.to_mesh(mesh)
    bm.free()
    solidify = obj.modifiers.new("Solidify", "SOLIDIFY")
    solidify.thickness = 0.022
    solidify.offset = 0.0
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=solidify.name)
    obj.data.materials.append(MATS[mat_key])
    return obj


def make_cable_run(length: float = 4.0, sag: float = 0.5, radius: float = 0.018) -> bpy.types.Object:
    half = length * 0.5
    points = [(-half, 0, 0), (-half * 0.5, 0, -sag * 0.8), (0, 0, -sag), (half * 0.5, 0, -sag * 0.8), (half, 0, 0)]
    cable = add_curve_tube("cable", points, radius, "rubber")
    return join_parts("cable", [cable])


def make_electrical_box() -> bpy.types.Object:
    parts = [
        add_box((0.78, 0.34, 1.18), (0, 0, 0.98), "painted", 0.018, uv_scale=0.85),
        add_box((0.84, 0.42, 0.05), (0, 0, 0.37), "dark", 0.008, uv_scale=0.8),
        add_box((0.08, 0.08, 0.35), (-0.28, 0.08, 0.19), "galvanized", 0.008, uv_scale=0.8),
        add_box((0.08, 0.08, 0.35), (0.28, 0.08, 0.19), "galvanized", 0.008, uv_scale=0.8),
        add_box((0.68, 0.025, 1.02), (0, -0.182, 0.99), "painted", 0.012, uv_scale=0.85),
        add_box((0.48, 0.012, 0.3), (0, -0.201, 1.22), "darkglass", 0.004, uv_scale=1.0),
        add_box((0.025, 0.045, 0.16), (0.335, -0.215, 0.98), "galvanized", 0.006, uv_scale=0.8),
    ]
    for x in (-0.30, 0.30):
        for z in (0.55, 1.43):
            parts.append(add_cyl(0.018, 0.05, (x, -0.205, z), "galvanized", rot=(math.pi * 0.5, 0, 0), vertices=8))
    for index, z in enumerate((0.68, 0.76, 0.84)):
        parts.append(add_box((0.38, 0.014, 0.025), (0, -0.205, z), "dark", 0.0, uv_scale=1.0))
    parts.append(add_cyl(0.055, 0.045, (0.18, -0.225, 1.12), "amber", rot=(math.pi * 0.5, 0, 0), vertices=14))
    parts.append(add_cyl(0.045, 0.035, (-0.06, -0.225, 1.12), "galvanized", rot=(math.pi * 0.5, 0, 0), vertices=14))
    parts.append(add_cyl(0.07, 0.07, (-0.2, 0.14, 1.61), "galvanized", vertices=12))
    parts.append(add_cyl(0.07, 0.07, (-0.2, 0.14, 1.67), "rust", vertices=12))
    return join_parts("electrical_box", parts)


def make_concrete_block(size: tuple[float, float, float], bevel: float = 0.05, mat_key: str = "concrete",
                        uv_scale: float = 0.3) -> bpy.types.Object:
    block = add_box(size, (0, 0, size[2] * 0.5), mat_key, bevel, uv_scale=uv_scale)
    return join_parts("concrete", [block])


def build_kit() -> None:
    collection = bpy.data.collections.new("VS01_IndustrialKit")
    bpy.context.scene.collection.children.link(collection)
    specs = [
        ("ipn_beam_3m", "Poutre IPN 3 m", "structure", make_ipn(3.0), (3.0, 0.13, 0.26), (0, 0, 0)),
        ("ipn_beam_6m", "Poutre IPN 6 m", "structure", make_ipn(6.0), (6.0, 0.13, 0.26), (0, 0, 0)),
        ("angle_profile_3m", "Cornière acier 3 m", "profile", None, (3.0, 0.1, 0.1), (0, 0, 0)),
        ("square_tube_2m", "Tube carré 2 m", "profile", None, (2.0, 0.08, 0.08), (0, 0, 0)),
        ("flat_bar_2m", "Plat acier 2 m", "profile", None, (2.0, 0.016, 0.18), (0, 0, 0)),
        ("industrial_post_4m", "Poteau industriel 4 m", "structure", make_post(4.0), (0.42, 0.42, 4.0), (0, 0, 2.0)),
        ("guardrail_2m", "Garde-corps 2 m", "safety", make_guardrail(2.0), (2.0, 0.12, 1.1), (0, 0, 0.55)),
        ("catwalk_grating_2m", "Caillebotis 2 × 1 m", "walkway", make_grating(2.0, 1.0, origin="center"), (2.0, 1.0, 0.1), (0, 0, 0)),
        ("walkway_deck_2m", "Passerelle tôlé 2 × 1 m", "walkway", None, (2.0, 1.0, 0.1), (0, 0, 0)),
        ("pipe_straight_3m", "Tuyau droit 3 m (Ø 220)", "piping", make_pipe_straight(3.0), (3.0, 0.32, 0.32), (1.5, 0, 0)),
        ("pipe_elbow_90", "Coude 90° (R 500, Ø 220)", "piping", None, (0.75, 0.32, 0.75), (0.35, 0, 0.35)),
        ("siding_panel_2m", "Panneau de bardage ondulé 2 × 1,8 m", "cladding", make_siding_panel(2.0, 1.8), (2.0, 0.12, 1.8), (0, 0, 0.9)),
        ("concrete_plinth", "Support béton 1,2 × 1,2 × 0,7 m", "foundation", make_concrete_block((1.2, 1.2, 0.7)), (1.2, 1.2, 0.7), (0, 0, 0.35)),
        ("concrete_footing", "Semelle béton 1,6 × 1,6 × 1 m", "foundation", make_concrete_block((1.6, 1.6, 1.0), 0.06), (1.6, 1.6, 1.0), (0, 0, 0.5)),
        ("cable_run_4m", "Nappe de câbles 4 m (affaissement 0,5 m)", "electrical", make_cable_run(4.0), (4.0, 0.09, 0.55), (0, 0, -0.25)),
        ("electrical_box", "Boîtier électrique avec voyant", "electrical", make_electrical_box(), (0.86, 0.44, 1.72), (0, 0, 0.86)),
        ("walkway_step", "Marche de passerelle 0,9 m", "walkway", None, (0.9, 0.3, 0.06), (0, 0, 0)),
        ("roof_sheet_2m", "Tôle de couverture ondulée 2 × 2,4 m", "cladding", None, (2.0, 2.4, 0.1), (0, 0, 0)),
    ]
    # Profiles and deck/steps built with the same primitive vocabulary.
    for name, _label, _role, _obj, _size, _center in specs:
        if name == "angle_profile_3m":
            make = join_parts("angle", [
                add_box((3.0, 0.10, 0.012), (0, -0.044, -0.044), "galvanized", 0.006, uv_scale=0.8),
                add_box((3.0, 0.012, 0.10), (0, -0.038, 0.0), "galvanized", 0.006, uv_scale=0.8)])
            KIT[name] = make
        elif name == "square_tube_2m":
            KIT[name] = join_parts("tube", [add_box((2.0, 0.08, 0.08), (0, 0, 0), "galvanized", 0.012, uv_scale=0.8)])
        elif name == "flat_bar_2m":
            KIT[name] = join_parts("flat", [add_box((2.0, 0.016, 0.18), (0, 0, 0), "galvanized", 0.006, uv_scale=0.8)])
        elif name == "walkway_deck_2m":
            parts = [add_box((2.0, 1.0, 0.035), (0, 0, 0.02), "galvanized", 0.01, uv_scale=0.55),
                     add_box((2.0, 0.06, 0.08), (0, -0.47, -0.01), "rust", 0.008, uv_scale=0.7),
                     add_box((2.0, 0.06, 0.08), (0, 0.47, -0.01), "rust", 0.008, uv_scale=0.7)]
            for index in range(13):
                parts.append(add_box((0.06, 0.9, 0.014), (-0.9 + index * 0.15, 0, 0.045), "galvanized", 0.004, uv_scale=0.9))
            KIT[name] = join_parts("deck", parts)
        elif name == "pipe_elbow_90":
            parts = make_elbow_arc(Vector((0, 0, 0.55)), 0.55, -math.pi * 0.5, 0.0, 0.11, "rust", "XZ", 10)
            KIT[name] = join_parts("elbow", parts)
        elif name == "walkway_step":
            parts = [add_box((0.9, 0.28, 0.045), (0, 0, 0.025), "galvanized", 0.01, uv_scale=0.7)]
            for index in range(5):
                parts.append(add_box((0.82, 0.028, 0.016), (0, -0.1 + index * 0.05, 0.055), "rust", 0.004, uv_scale=0.9))
            KIT[name] = join_parts("step", parts)
        elif name == "roof_sheet_2m":
            # Corrugated panel laid flat: build vertical then rotate.
            panel = make_siding_panel(2.0, 2.4, "corrugated", ribs=16, amplitude=0.028)
            panel.rotation_euler = (math.pi * 0.5, 0, 0)
            panel.location = (0, 0, 0)
            bpy.context.view_layer.objects.active = panel
            panel.select_set(True)
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
            panel.name = "roof_sheet"
            KIT[name] = panel
        else:
            KIT[name] = _obj
        KIT[name].name = name
        KIT[name].data.name = name
        if collection not in KIT[name].users_collection:
            collection.objects.link(KIT[name])
        # Leave only the template in the kit collection; unlink from scene root.
        if collection in KIT[name].users_collection and bpy.context.scene.collection in KIT[name].users_collection:
            bpy.context.scene.collection.objects.unlink(KIT[name])
        KIT_META[name] = {"label": _label, "role": _role, "collision_box_m": list(_size),
                          "collision_center_blender_m": list(_center),
                          "dimensions_blender_xyz_m": [round(v, 4) for v in KIT[name].dimensions]}


def export_selected_glb(path: Path, objects: list[bpy.types.Object]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_animations=False, export_skins=False, export_morph=False,
                              export_cameras=False, export_lights=False, export_extras=True, export_image_format="AUTO")


def make_collision_object(name: str, size: list[float], center: list[float]) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    sx, sy, sz = (v * 0.5 for v in size)
    cx, cy, cz = center
    verts = [(-sx + cx, -sy + cy, -sz + cz), (sx + cx, -sy + cy, -sz + cz), (sx + cx, sy + cy, -sz + cz), (-sx + cx, sy + cy, -sz + cz),
             (-sx + cx, -sy + cy, sz + cz), (sx + cx, -sy + cy, sz + cz), (sx + cx, sy + cy, sz + cz), (-sx + cx, sy + cy, sz + cz)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    return obj


def render_scene(path: Path, camera_loc: tuple[float, float, float], target: tuple[float, float, float],
                 lens: float = 42.0, ground_z: float = 0.0, resolution: tuple[int, int] = (960, 640)) -> None:
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = resolution
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    try:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE"
    scene.render.filepath = str(path)
    world = bpy.data.worlds.new("VS01PreviewWorld")
    scene.world = world
    world.use_nodes = True
    background = world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (0.16, 0.19, 0.22, 1.0)
    background.inputs["Strength"].default_value = 0.8
    helpers = []
    bpy.ops.mesh.primitive_plane_add(size=80.0, location=(0, 0, ground_z))
    ground = bpy.context.active_object
    ground.name = "PreviewGround"
    mat = bpy.data.materials.new("PreviewGroundMat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.16, 0.19, 0.15, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.92
    ground.data.materials.append(mat)
    helpers.append(ground)
    bpy.ops.object.light_add(type="SUN", location=(10, -12, 18))
    sun = bpy.context.active_object
    sun.data.energy = 4.0
    sun.data.angle = math.radians(4.0)
    sun.rotation_euler = (math.radians(48), math.radians(8), math.radians(28))
    helpers.append(sun)
    bpy.ops.object.light_add(type="AREA", location=(-8, -10, 7))
    fill = bpy.context.active_object
    fill.data.energy = 900.0
    fill.data.size = 8.0
    fill.rotation_euler = ((Vector(target) - fill.location).to_track_quat("-Z", "Y").to_euler())
    helpers.append(fill)
    bpy.ops.object.camera_add(location=camera_loc)
    camera = bpy.context.active_object
    camera.data.lens = lens
    camera.rotation_euler = (Vector(target) - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    helpers.append(camera)
    bpy.ops.render.render(write_still=True)
    for helper in helpers:
        bpy.data.objects.remove(helper, do_unlink=True)


def build_kit_outputs() -> dict:
    OUT_KIT.mkdir(parents=True, exist_ok=True)
    kit_objects = [KIT[name] for name in KIT]
    for obj in kit_objects:
        if obj.name not in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.link(obj)
    glb = OUT_KIT / "industrial_kit.glb"
    export_selected_glb(glb, kit_objects)
    collisions = []
    for name, meta in KIT_META.items():
        collision = make_collision_object("col_" + name, meta["collision_box_m"], meta["collision_center_blender_m"])
        collisions.append(collision)
    col_glb = OUT_KIT / "industrial_kit_collision.glb"
    export_selected_glb(col_glb, collisions)
    for collision in collisions:
        bpy.data.objects.remove(collision, do_unlink=True)
    # Preview: lay copies out on a 6×3 grid, keeping templates untouched.
    preview_copies = []
    spacing_x, spacing_y = 3.2, 2.7
    for index, obj in enumerate(kit_objects):
        col, row = index % 6, index // 6
        copy = transformed_copy(obj, ((col - 2.5) * spacing_x, (1 - row) * spacing_y, 1.0 if row == 0 else 0.1))
        preview_copies.append(copy)
    render_scene(OUT_KIT / "preview.png", (11.0, -15.0, 11.0), (0.0, -1.0, 1.2), lens=44.0, ground_z=0.0)
    for copy in preview_copies:
        bpy.data.objects.remove(copy, do_unlink=True)

    pieces = []
    for name, obj in KIT.items():
        triangles = sum(len(poly.vertices) - 2 for poly in obj.data.polygons)
        meta = KIT_META[name]
        pieces.append({"name": name, **meta, "triangles": triangles,
                       "materials": [m.name for m in obj.data.materials if m],
                       "bounds_min": [round(v, 4) for v in obj.bound_box[0]],
                       "bounds_max": [round(v, 4) for v in obj.bound_box[6]]})
    manifest = {"generator": "tools/environment/vs01/build_industrial_kit.py", "blender": bpy.app.version_string,
                "license": "Original Ostravon geometry, CC0 Poly Haven textures",
                "glb": str(glb), "glb_bytes": glb.stat().st_size, "glb_sha256": sha256_file(glb),
                "collision_glb": str(col_glb), "collision_glb_sha256": sha256_file(col_glb),
                "preview": str(OUT_KIT / "preview.png"), "piece_count": len(pieces), "pieces": pieces}
    (OUT_KIT / "industrial_kit_manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print("KIT_OK pieces=", len(pieces), "mb=", round(glb.stat().st_size / 1024**2, 2), flush=True)
    return manifest


# --- Assembled ruin ---------------------------------------------------------

class Ruin:
    def __init__(self) -> None:
        self.objects: list[bpy.types.Object] = []

    def kit(self, name: str, loc, rot=(0, 0, 0), scale=(1, 1, 1)) -> bpy.types.Object:
        obj = transformed_copy(KIT[name], tuple(loc), tuple(rot), tuple(scale))
        self.objects.append(obj)
        return obj

    def add(self, obj: bpy.types.Object) -> bpy.types.Object:
        self.objects.append(obj)
        return obj

    def box(self, size, loc, mat, bevel=0.012, rot=(0, 0, 0), uv_scale=0.5) -> bpy.types.Object:
        return self.add(add_box(size, loc, mat, bevel, rot, uv_scale))

    def cyl(self, radius, depth, loc, mat, rot=(0, 0, 0), vertices=16, bevel=0.0) -> bpy.types.Object:
        return self.add(add_cyl(radius, depth, loc, mat, rot, vertices, bevel))

    def pipe_segment(self, a, b, radius, mat="rust", flanges=True, vertices=16) -> None:
        for part in make_pipe_run_segment(Vector(a), Vector(b), radius, mat, flanges, vertices):
            self.add(part)

    def elbow(self, center, radius, start_angle, end_angle, pipe_radius, mat="rust", plane="XZ", segments=8) -> None:
        for part in make_elbow_arc(Vector(center), radius, start_angle, end_angle, pipe_radius, mat, plane, segments):
            self.add(part)

    def cable(self, points, radius=0.018, mat="rubber") -> None:
        self.add(add_curve_tube("cable", [tuple(p) for p in points], radius, mat))


def build_ruin() -> dict:
    OUT_RUIN.mkdir(parents=True, exist_ok=True)
    # Clear any previous ruin assembly and make sure kit templates are linked for copying.
    for obj in list(bpy.data.objects):
        if obj.name not in KIT:
            bpy.data.objects.remove(obj, do_unlink=True)
    for obj in KIT.values():
        if obj.name not in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.link(obj)
    ruin = Ruin()

    # 1. Concrete slab with a broken-off corner, on deep footings that tolerate terrain.
    ruin.box((10.8, 8.0, 0.38), (-0.5, 0.0, -0.19), "concrete", 0.045, uv_scale=0.22)
    ruin.box((1.2, 3.4, 0.36), (5.5, -1.3, -0.2), "concrete", 0.04, uv_scale=0.22)
    ruin.box((1.8, 1.7, 0.33), (-6.6, 2.4, -0.23), "concrete", 0.035, rot=(0, 0, 14), uv_scale=0.22)
    for x, y, depth in [(-4.9, -3.0, 2.4), (-1.4, -3.0, 2.0), (4.9, -2.9, 2.6), (-4.9, 3.0, 2.2),
                        (1.0, 3.0, 2.5), (5.3, 1.8, 2.8), (2.9, -1.0, 1.6)]:
        ruin.kit("concrete_footing", (x, y, -depth), (0, 0, 0), (1.0, 1.0, depth))

    # 2. Steel portal frame: intact west bay, sagging east bay, open south frontage.
    ruin.kit("industrial_post_4m", (-4.8, 2.0, 0), (0, 0, 0), (1.0, 1.0, 1.45))
    ruin.kit("industrial_post_4m", (-4.8, -2.0, 0), (0, 0, 0), (1.0, 1.0, 1.45))
    ruin.kit("industrial_post_4m", (0.7, 2.0, 0), (0, 0, 0), (1.0, 1.0, 1.42))
    ruin.kit("industrial_post_4m", (4.95, 2.12, -0.04), (1.5, 6.0, 0), (1.0, 1.0, 1.33))
    ruin.kit("industrial_post_4m", (4.92, -2.02, -0.08), (-5.5, 10.5, 0), (1.0, 1.0, 1.26))
    # Main longitudinal IPN beams.
    ruin.kit("ipn_beam_3m", (-3.0, 2.0, 5.95), (0, 0, 0), (2.25, 1.0, 1.0))
    ruin.kit("ipn_beam_3m", (-3.0, -2.0, 5.95), (0, 0, 0), (2.25, 1.0, 1.0))
    ruin.kit("ipn_beam_3m", (1.65, 2.0, 5.72), (0, 6.8, 0), (1.75, 1.0, 1.0))
    ruin.kit("ipn_beam_3m", (1.70, -2.0, 5.45), (0, 8.6, -1.0), (1.75, 1.0, 1.0))
    # Transverse beams at bays (slightly sagging toward the collapsed bay).
    for x, z, yaw, tilt in [(-4.8, 6.08, 90, 0), (0.7, 5.92, 90, -1.5), (4.98, 5.48, 90, 4.0)]:
        ruin.kit("ipn_beam_3m", (x, 0.0, z), (0, tilt, yaw), (1.75, 1.0, 1.0))
    # Diagonal bracing on the intact bay (both sides).
    for y in (-2.0, 2.0):
        for x0, x1, z0, z1 in [(-4.8, -2.6, 4.2, 5.78), (-4.8, -2.6, 0.55, 3.8)]:
            length = math.hypot(x1 - x0, z1 - z0)
            angle = math.degrees(math.atan2(z1 - z0, x1 - x0))
            ruin.box((length, 0.07, 0.07), ((x0 + x1) * 0.5, y, (z0 + z1) * 0.5), "rust", 0.01,
                     rot=(0, -angle * DEG, 0), uv_scale=0.65)
    # Collapsed hanging purlin at the broken east corner.
    ruin.box((3.6, 0.11, 0.14), (5.25, -2.35, 3.65), "rust", 0.012, rot=(18 * DEG, 66 * DEG, 12 * DEG), uv_scale=0.6)

    # 3. Roof purlins and patchy corrugated sheets sloping toward the collapsed bay.
    slope = (5.50 - 6.20) / 10.2
    roof_angle = math.degrees(math.atan(slope))
    def roof_z(x: float) -> float:
        return 6.20 + (x + 5.1) * slope
    for y in (-1.42, -0.45, 0.5, 1.42):
        ruin.box((10.6, 0.1, 0.12), (-0.1, y, roof_z(-0.1) + 0.15), "rust", 0.012,
                 rot=(0, roof_angle * DEG, 0), uv_scale=0.55)
    panel_centers = [(-4.05, -1.05, 1.75, 2.15, 0.0, "corrugated"), (-2.25, -1.05, 1.75, 2.15, 0.0, "corrugated"),
                     (-4.05, 1.12, 1.75, 2.15, 0.0, "painted"), (-2.25, 1.12, 1.75, 2.15, 0.0, "corrugated"),
                     (3.15, -0.05, 1.72, 2.85, 1.5, "corrugated"), (4.80, 0.15, 1.15, 2.5, -7.0, "painted")]
    for x, y, width, depth, yaw, mat in panel_centers:
        panel = make_siding_panel(width, depth, mat, ribs=14)
        panel.rotation_euler = (math.pi * 0.5, 0, 0)
        panel.rotation_euler = (panel.rotation_euler.x, roof_angle * DEG, 0)
        bpy.context.view_layer.objects.active = panel
        bpy.ops.object.select_all(action="DESELECT")
        panel.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        panel.rotation_euler = (0, roof_angle * DEG, yaw * DEG)
        panel.location = (x, y, roof_z(x) + 0.25 + (0.12 if yaw != 0 else 0.0))
        ruin.add(panel)
    # A single hanging sheet off the east fascia.
    lean = make_siding_panel(1.55, 1.9, "corrugated", ribs=12)
    lean.rotation_euler = (0, 0, 0)
    lean.location = (5.55, -2.55, 3.1)
    lean.rotation_euler = (math.radians(56), math.radians(-22), math.radians(8))
    ruin.add(lean)

    # 4. Back and west wall cladding: patchy, missing panels, a few loose sheets.
    wall_specs = []
    for col in range(3):
        for row in range(3):
            if (col, row) in {(2, 2), (1, 0)}:
                continue
            material = "corrugated" if (col + row) % 3 != 0 else "painted"
            wall_specs.append((-4.88 + col * 1.82, 2.42, 0.05 + row * 1.84, 0.0, 90.0 if False else 0.0, material))
    wall_specs.append((-1.1, 2.52, 1.0, -12.0, 0.0, "corrugated"))
    for x, y, z, roll, _yaw, mat in wall_specs:
        panel = make_siding_panel(1.76, 1.82, mat, ribs=16)
        panel.location = (x, y, z)
        panel.rotation_euler = (0, math.radians(roll), 0)
        ruin.add(panel)
    for row in range(3):
        for col in range(2):
            if row == 2 and col == 1:
                continue
            panel = make_siding_panel(1.76, 1.82, "painted" if (row + col) % 2 == 0 else "corrugated", ribs=16)
            panel.rotation_euler = (0, 0, math.radians(-90))
            panel.location = (-5.12, -1.35 + col * 1.85, 0.07 + row * 1.84)
            ruin.add(panel)

    # 5. Mezzanine catwalk, guardrails, stair and supports.
    deck_z = 3.08
    for index in range(3):
        ruin.kit("catwalk_grating_2m", (-3.6 + index * 2.0, 1.56, deck_z), (0, 0, 0), (1.0, 1.22, 1.0))
    for x in (-4.7, -2.6, -0.55, 1.45):
        ruin.box((0.12, 1.42, 0.16), (x, 1.56, deck_z - 0.11), "rust", 0.012, uv_scale=0.6)
        ruin.box((0.12, 1.3, 0.12), (x, 1.58, deck_z - 0.55), "painted", 0.01, uv_scale=0.6)
        for y in (0.95, 2.17):
            ruin.box((0.1, 0.1, 0.55), (x, y, deck_z - 0.32), "rust", 0.01, uv_scale=0.6)
    for index in range(3):
        ruin.kit("guardrail_2m", (-3.68 + index * 2.0, 0.92, deck_z), (0, 0, 0))
    ruin.kit("guardrail_2m", (1.52, 1.56, deck_z), (0, 0, 90), (1.18, 1.0, 1.0))
    # Stair from the east landing to the slab.
    stair_start_x, stair_y, rise, run, steps = 1.78, 1.56, 0.31, 0.275, 9
    stair_angle = math.degrees(math.atan2(rise, run))
    for side in (0.46, -0.46):
        stringer_len = math.hypot(steps * run, steps * rise) + 0.35
        ruin.box((stringer_len, 0.06, 0.18), (stair_start_x + steps * run * 0.5, stair_y + side, deck_z - steps * rise * 0.5 + 0.02),
                 "rust", 0.012, rot=(0, -stair_angle * DEG, 0), uv_scale=0.6)
    for index in range(1, steps + 1):
        if index == 6:
            continue  # missing tread: visible decay, stair still reads clearly
        x = stair_start_x + (index - 0.5) * run
        z = deck_z - index * rise
        ruin.kit("walkway_step", (x, stair_y, z), (0, 0, 0), (1.0, 1.0, 1.0))
    for index in (1, 4, 8):
        x = stair_start_x + index * run
        z = deck_z - index * rise
        ruin.box((0.055, 0.055, 0.95), (x, stair_y + 0.46, z + 0.45), "galvanized", 0.01, rot=(0, -stair_angle * DEG, 0), uv_scale=0.8)
    rail_len = math.hypot(steps * run, steps * rise)
    ruin.box((rail_len, 0.055, 0.055), (stair_start_x + steps * run * 0.5, stair_y + 0.46, deck_z - steps * rise * 0.5 + 0.97),
             "galvanized", 0.01, rot=(0, -stair_angle * DEG, 0), uv_scale=0.8)

    # 6. Main process pipe (Ø 36 cm), elbow, drop, flanges and valve.
    main_y, main_z = 2.20, 4.55
    ruin.pipe_segment((-5.25, main_y, main_z), (2.75, main_y, main_z), 0.18, "rust", True, 20)
    ruin.elbow((2.75, main_y, main_z - 0.55), 0.55, math.pi * 0.5, 0.0, 0.18, "rust", "XZ", 10)
    ruin.pipe_segment((3.30, main_y, main_z - 0.55), (3.30, main_y, 0.30), 0.18, "rust", True, 20)
    ruin.pipe_segment((3.30, main_y, 0.30), (3.30, 0.3, 0.30), 0.18, "rust", False, 20)
    # Pipe support brackets to posts.
    for x in (-4.3, -1.6, 0.9):
        ruin.box((0.1, 0.26, 0.1), (x, 2.22, 4.76), "galvanized", 0.01, uv_scale=0.7)
        ruin.box((0.1, 0.1, 0.56), (x, 2.22, 4.48), "galvanized", 0.01, uv_scale=0.7)
    # Valve wheel on the vertical drop, facing the opening (-Y).
    vanish = 0.26
    bpy.ops.mesh.primitive_torus_add(major_radius=vanish, minor_radius=0.026, major_segments=20, minor_segments=8,
                                     location=(3.30, main_y - 0.28, 2.15), rotation=(math.pi * 0.5, 0, 0))
    wheel = bpy.context.active_object
    wheel.name = "valve_wheel"
    wheel.data.materials.append(MATS["orange"])
    ruin.add(wheel)
    for spoke in range(3):
        angle = spoke * math.tau / 3.0
        ruin.cyl(0.014, vanish * 1.8, (3.30, main_y - 0.28, 2.15), "orange",
                 rot=(0, angle, 0), vertices=8)
    ruin.cyl(0.035, 0.32, (3.30, main_y - 0.20, 2.15), "galvanized", rot=(math.pi * 0.5, 0, 0), vertices=10)
    ruin.cyl(0.26, 0.065, (3.30, main_y, 2.15), "rust", rot=(0, 0, 0), vertices=18, bevel=0.01)
    # Secondary smaller pipe along the mezzanine and down the west post.
    ruin.pipe_segment((-5.08, 2.36, 3.72), (1.50, 2.36, 3.72), 0.085, "painted", True, 14)
    ruin.elbow((1.50, 2.36, 3.72 - 0.32), 0.32, math.pi * 0.5, 0.0, 0.085, "painted", "XZ", 7)
    ruin.pipe_segment((1.82, 2.36, 3.40), (1.82, 2.36, 0.35), 0.085, "painted", True, 14)
    ruin.pipe_segment((-5.08, 2.36, 3.72), (-5.08, 2.36, 0.35), 0.085, "painted", True, 14)

    # 7. Electrical cabinet, conduit, warning plate, control cable.
    ruin.kit("electrical_box", (-2.65, -2.42, 0.0), (0, 0, 0))
    ruin.pipe_segment((-2.85, -2.42, 1.70), (-2.85, -2.42, 4.95), 0.035, "galvanized", False, 10)
    ruin.pipe_segment((-2.85, -2.42, 4.95), (-4.70, -2.42, 4.95), 0.035, "galvanized", False, 10)
    # Open cabinet door and stencilled hazard plate (geometry, not UI).
    ruin.box((0.075, 0.02, 0.22), (-2.22, -2.665, 0.95), "orange", 0.004, uv_scale=1.0)
    ruin.box((0.04, 0.022, 0.14), (-2.225, -2.67, 0.95), "rubber", 0.0, rot=(0, 32 * DEG, 0), uv_scale=1.0)
    add_text("danger_label", "DANGER", 0.075, 0.006, (-2.65, -2.618, 1.45), "sign", (90 * DEG, 0, 0))
    # Keep the freshly created text object in the ruin group.
    ruin.objects.append(bpy.context.active_object)

    # 8. Sagging electrical cable bundles between the bays (plus conduit along the back).
    for y, z0, sag, radius in [(-1.86, 5.72, 0.62, 0.02), (-1.72, 5.62, 0.86, 0.016), (1.75, 5.68, 0.52, 0.022),
                               (1.58, 5.6, 0.76, 0.016)]:
        ruin.cable([(-4.72, y, z0), (-3.2, y, z0 - sag * 0.72), (-1.5, y, z0 - sag), (0.1, y, z0 - sag * 0.86),
                    (0.72, y - 0.02, z0 - 0.05)], radius)
    ruin.cable([(0.72, -1.86, 5.6), (1.9, -1.8, 5.1), (3.1, -1.72, 4.65), (4.45, -1.9, 5.05)], 0.022)
    ruin.cable([(0.72, -1.86, 5.55), (1.8, -1.82, 4.45), (2.55, -1.8, 3.25), (2.65, -1.86, 2.15)], 0.014)
    ruin.cable([(-4.72, 2.08, 5.2), (-3.4, 2.12, 4.35), (-1.9, 2.12, 3.95)], 0.018)
    # Dangling broken cable loop.
    ruin.cable([(0.75, -1.86, 5.4), (0.95, -1.96, 4.5), (0.72, -2.02, 3.55), (0.86, -2.05, 2.75), (1.02, -2.05, 2.35)], 0.014)

    # 9. Stencil sign on the intact west fascia, high-contrast silhouette.
    sign_text = add_text("station_sign", "STATION 07", 0.46, 0.018, (-2.85, -2.17, 5.95), "sign", (90 * DEG, 0, 0))
    ruin.objects.append(sign_text)
    # White painted plate behind sign for readability over rusty beam.
    ruin.box((2.52, 0.035, 0.62), (-2.85, -2.14, 5.95), "dark", 0.015, uv_scale=0.5)
    # Bolts on plate corners.
    for dx in (-1.14, 1.14):
        for dz in (-0.24, 0.24):
            ruin.cyl(0.028, 0.04, (-2.85 + dx, -2.18, 5.95 + dz), "galvanized", rot=(90 * DEG, 0, 0), vertices=8)
    # Re-add sign text last so it sits just in front of the plate.
    bpy.context.scene.collection.objects.unlink(sign_text)
    ruin.objects.remove(sign_text)
    bpy.data.objects.remove(sign_text, do_unlink=True)
    sign_text = add_text("station_sign", "STATION 07", 0.46, 0.02, (-2.85, -2.185, 5.95), "sign", (90 * DEG, 0, 0))
    ruin.objects.append(sign_text)

    # 10. Loose fallen cladding sheet leaning on the slab front-left; reads as debris.
    debris = make_siding_panel(1.8, 1.2, "painted", ribs=14)
    debris.location = (-5.15, -3.25, 0.02)
    debris.rotation_euler = (math.radians(68), math.radians(4), math.radians(-18))
    ruin.add(debris)

    # Join by material to keep draw calls low; apply transforms into ruin local space.
    by_material: dict[str, list[bpy.types.Object]] = {}
    for obj in ruin.objects:
        if obj is None or obj.name not in bpy.data.objects:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        # Convert text/curves/meshes already meshes; copy materials from slots.
        key = obj.data.materials[0].name if obj.data.materials and obj.data.materials[0] else "default"
        by_material.setdefault(key, []).append(obj)
    joined_objects: list[bpy.types.Object] = []
    collision_boxes: list[dict] = []
    for key, parts in by_material.items():
        # Apply object transforms on copies via join (join bakes world transforms into active local).
        bpy.ops.object.select_all(action="DESELECT")
        for part in parts:
            part.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
        merged = bpy.context.active_object
        merged.name = "ruin_" + key.replace("M_VS01_", "").replace(" ", "_")
        merged.data.name = merged.name
        # Bake to identity so the GLB root sits at origin.
        bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        merged.data.calc_loop_triangles()
        joined_objects.append(merged)

    # Collision proxy boxes in ruin-local coordinates (meters, Z-up in Blender).
    for size, center in [((10.8, 8.0, 0.38), (-0.5, 0.0, -0.19)), ((1.2, 3.4, 0.36), (5.5, -1.3, -0.2)),
                         ((0.45, 0.45, 5.8), (-4.8, 2.0, 2.9)), ((0.45, 0.45, 5.8), (-4.8, -2.0, 2.9)),
                         ((0.45, 0.45, 5.6), (0.7, 2.0, 2.8)), ((0.55, 0.55, 5.3), (5.25, 2.12, 2.65)),
                         ((0.6, 0.6, 5.0), (5.35, -2.02, 2.5)), ((0.9, 0.45, 1.8), (-2.65, -2.42, 0.9)),
                         ((4.9, 0.14, 1.1), (-1.7, 0.92, deck_z + 0.55)), ((3.9, 0.8, 0.25), (-1.7, 1.56, deck_z)),
                         ((2.5, 0.8, 0.25), (2.9, stair_y, 1.45)), ((12.0, 0.25, 3.0), (-0.4, 2.5, 4.1))]:
        collision_boxes.append({"size": list(size), "center": list(center)})
    col_parts = [make_collision_object(f"col_{index:02d}", item["size"], item["center"]) for index, item in enumerate(collision_boxes)]
    glb = OUT_RUIN / "industrial_ruin.glb"
    export_selected_glb(glb, joined_objects)
    col_glb = OUT_RUIN / "industrial_ruin_collision.glb"
    export_selected_glb(col_glb, col_parts)
    for part in col_parts:
        bpy.data.objects.remove(part, do_unlink=True)
    render_scene(OUT_RUIN / "preview.png", (-13.5, -17.5, 7.2), (-0.2, 0.2, 3.15), lens=43.0, ground_z=0.0, resolution=(1100, 720))
    # Restore the templates used by the preview before measuring the ruin groups.
    meshes = []
    for merged in joined_objects:
        merged.data.calc_loop_triangles()
        meshes.append({"name": merged.name, "triangles": len(merged.data.loop_triangles),
                       "materials": [m.name for m in merged.data.materials if m]})
    manifest = {"generator": "tools/environment/vs01/build_industrial_kit.py", "blender": bpy.app.version_string,
                "title": "Ancienne station de pompage 07 — ruine industrielle envahie",
                "license": "Original Ostravon geometry, CC0 Poly Haven textures",
                "glb": str(glb), "glb_bytes": glb.stat().st_size, "glb_sha256": sha256_file(glb),
                "collision_glb": str(col_glb), "collision_glb_sha256": sha256_file(col_glb),
                "preview": str(OUT_RUIN / "preview.png"),
                "triangles": sum(m["triangles"] for m in meshes), "meshes": meshes, "collision_boxes": collision_boxes,
                "footprint_m": [12.0, 8.0], "height_m": 6.6,
                "local_axes_blender": "+X width, +Y depth (front faces -Y), +Z up; slab top at z=0"}
    (OUT_RUIN / "industrial_ruin_manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print("RUIN_OK meshes=", len(meshes), "tris=", manifest["triangles"], "mb=", round(glb.stat().st_size / 1024**2, 2), flush=True)
    return manifest


def main() -> int:
    started = time.time()
    reset()
    build_materials()
    build_kit()
    build_kit_outputs()
    build_ruin()
    print("INDUSTRIAL_OK seconds=", round(time.time() - started, 1), flush=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print("INDUSTRIAL_FAILED", repr(exc), flush=True)
        import traceback
        traceback.print_exc()
        sys.exit(1)
