"""OSTRAVON OST-TECH-04 - Quality Loop V0.1 bridge-bay builder.

Reuses the frozen OST-TECH-02 geometry library (bridge_core.py untouched) and
applies, per cycle, only reproducible visual corrections:

  --cycle 1  wood realism: derived silver / damp / dark end-grain materials,
             per-plank UV scale jitter and grain direction flip, bottom-of-post
             damp weathering.
  --cycle 2  cycle 1 + forged ironwork upgrade: beam straps, rail-end straps,
             knee-brace plates and hex bolts, all inside the 2.00 x 2.50 x 2.00 m
             visual bounds.
  --cycle 3  cycle 2 + edge wear (larger worn top-edge chamfer on deck planks)
             and rougher damp feet; used to test marginal-gain stopping.

Run headless:
  blender --background --factory-startup --python-exit-code 1 \
    --python tools/blender_qualification/ost_tech_04/quality_loop_v01.py -- \
    --cycle 2 --out-dir <dir> --glb <file.glb> --blend <file.blend>
"""
import argparse
import json
import math
import random
import sys
import time
from pathlib import Path

import bpy
from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
TOOL_DIR = SCRIPT_DIR.parent / "ost_tech_02"
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import bridge_core as core  # noqa: E402

TAU = core.TAU
PINE = core.PINE
WORN = core.WORN
END = "b2_end_grain_dark"
BARK = core.BARK
IRON = "iron_forged_v2"
SILVER = "b2_pine_silver"
DAMP = "b2_pine_damp"
ROLES = (PINE, WORN, SILVER, DAMP, END, BARK, IRON)
TILE_M = {PINE: 0.58, WORN: 0.58, SILVER: 0.58, DAMP: 0.58, END: 0.13, "b2_end_grain": 0.13,
          BARK: 0.85, IRON: 0.32, "iron_forged": 0.32}
NORMAL_STRENGTH = {PINE: 0.95, WORN: 0.88, SILVER: 0.80, DAMP: 0.92, END: 0.90, "b2_end_grain": 0.90,
                   BARK: 1.0, IRON: 0.95, "iron_forged": 0.95}
ROUGHNESS_SCALE = {PINE: 0.97, WORN: 0.95, SILVER: 1.0, DAMP: 1.0, END: 0.98, "b2_end_grain": 0.98,
                   BARK: 0.98, IRON: 1.0, "iron_forged": 1.0}
QC_METALLIC = {IRON: 0.55}


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--loop-cycle", type=int, default=2, choices=(1, 2, 3))
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--glb", type=Path, required=True)
    parser.add_argument("--blend", type=Path, required=True)
    parser.add_argument("--samples", type=int, default=32)
    parser.add_argument("--skip-presentation", action="store_true")
    return parser.parse_args(argv)


def _variant_material(name, color_dir, normal_ao_dir, roughness_dir=None):
    """Build a Principled PBR material sharing normal/AO with a source folder."""
    roughness_dir = roughness_dir or color_dir
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    principled = nodes.get("Principled BSDF")
    principled.inputs["Metallic"].default_value = QC_METALLIC.get(name, 0.0)

    def texture(directory, filename, non_color):
        node = nodes.new("ShaderNodeTexImage")
        image = bpy.data.images.load(str(directory / filename), check_existing=True)
        if non_color:
            image.colorspace_settings.name = "Non-Color"
        node.image = image
        node.interpolation = "Linear"
        return node

    color = texture(color_dir, "baseColor.jpg", False)
    links.new(color.outputs["Color"], principled.inputs["Base Color"])
    normal_texture = texture(normal_ao_dir, "normal.jpg", True)
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.inputs["Strength"].default_value = NORMAL_STRENGTH[name]
    links.new(normal_texture.outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], principled.inputs["Normal"])
    roughness = texture(roughness_dir, "roughness.jpg", True)
    scale = nodes.new("ShaderNodeMath")
    scale.operation = "MULTIPLY"
    scale.inputs[1].default_value = ROUGHNESS_SCALE[name]
    links.new(roughness.outputs["Color"], scale.inputs[0])
    links.new(scale.outputs[0], principled.inputs["Roughness"])
    ao = texture(normal_ao_dir, "ao.jpg", True)
    group = bpy.data.node_groups.get("glTF Material Output")
    if group is None:
        group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        group.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gltf_node = nodes.new("ShaderNodeGroup")
    gltf_node.node_tree = group
    gltf_node.name = "glTF Material Output"
    links.new(ao.outputs["Color"], gltf_node.inputs["Occlusion"])
    material["ostravon_uv_tile_m"] = TILE_M[name]
    return material


def prepare_quality_asset(b2_dir, iron_dir, derived_dir, asset_id, cycle=1):
    global iron_folder, IRON
    iron_folder = "iron_forged_v3" if cycle >= 3 else "iron_forged_v2"
    if cycle >= 3 and IRON != "iron_forged_v3":
        previous = IRON
        IRON = "iron_forged_v3"
        for table in (TILE_M, NORMAL_STRENGTH, ROUGHNESS_SCALE, QC_METALLIC):
            if previous in table:
                table[IRON] = table.pop(previous)
    TILE_M[IRON] = 0.28 if cycle >= 3 else 0.32
    core.TILE_M.clear()
    core.TILE_M.update(TILE_M)
    core.NORMAL_STRENGTH.clear()
    core.NORMAL_STRENGTH.update(NORMAL_STRENGTH)
    core.ROUGHNESS_SCALE.clear()
    core.ROUGHNESS_SCALE.update(ROUGHNESS_SCALE)
    core.prepare_asset(str(b2_dir).replace("\\", "/"), str(iron_dir).replace("\\", "/"), asset_id)
    state = core._state()
    materials = state["materials"]
    materials[SILVER] = _variant_material(SILVER, derived_dir / SILVER, b2_dir / WORN)
    materials[DAMP] = _variant_material(DAMP, derived_dir / DAMP, b2_dir / PINE)
    materials[END] = _variant_material(END, derived_dir / END, b2_dir / "b2_end_grain",
                                       roughness_dir=b2_dir / "b2_end_grain")
    iron_normal_ao = derived_dir / iron_folder if cycle >= 3 else iron_dir
    materials[IRON] = _variant_material(IRON, derived_dir / iron_folder, iron_normal_ao)
    for material in materials.values():
        material["ostravon_quality_loop"] = "v0.1"
    return state


def member(start, end, width_axis, half_w, half_h, role, seed, sections=4, chamfer=0.012,
           wobble=0.004, drift_u=0.0, drift_v=0.0, face_overrides=None, cap_role=END,
           smooth=False, uv_scale=1.0, flip_v=False):
    """bridge_core.hewn_member plus per-member UV metric jitter and V flip."""
    rng = random.Random(seed)
    start, end = Vector(start), Vector(end)
    axis = (end - start).normalized()
    u_axis = Vector(width_axis)
    u_axis = (u_axis - axis * u_axis.dot(axis)).normalized()
    v_axis = axis.cross(u_axis).normalized()
    length = (end - start).length
    phase = rng.uniform(0.0, TAU)
    offset_u = rng.uniform(0.0, 1.0)
    offset_v = rng.uniform(0.0, 1.0)
    tile_cap = TILE_M[cap_role] * uv_scale
    rings, centers, perimeters = [], [], []
    for index in range(sections + 1):
        t = index / sections
        envelope = math.sin(math.pi * t)
        centre = start.lerp(end, t)
        centre = centre + u_axis * (drift_u * envelope * math.sin(phase + 2.3 * t))
        centre = centre + v_axis * (drift_v * envelope * math.sin(phase * 0.7 + 3.1 * t))
        factor = 1.0 + wobble * envelope * math.sin(phase + 2.1 * t)
        section = core._ring_points(half_w * factor, half_h * factor, chamfer)
        ring = [centre + u_axis * u + v_axis * v for u, v in section]
        perim = [0.0]
        for j in range(len(ring)):
            perim.append(perim[-1] + (ring[(j + 1) % len(ring)] - ring[j]).length)
        rings.append(ring)
        centers.append(centre)
        perimeters.append(perim)
    overrides = face_overrides if face_overrides is not None else {}
    parts = []
    for index in range(sections):
        for side in range(8):
            ahead = (side + 1) % 8
            face_role = overrides.get((index, side), role)
            if face_role is None:
                face_role = role
            tile_face = TILE_M[face_role] * uv_scale
            quad = [rings[index][side], rings[index][ahead],
                    rings[index + 1][ahead], rings[index + 1][side]]
            v0 = length * (index / sections) / tile_face + offset_v
            v1 = length * ((index + 1) / sections) / tile_face + offset_v
            if flip_v:
                v0, v1 = -v0, -v1
            a0 = perimeters[index][side] / tile_face + offset_u
            a1 = perimeters[index][ahead] / tile_face + offset_u
            b0 = perimeters[index + 1][ahead] / tile_face + offset_u
            b1 = perimeters[index + 1][side] / tile_face + offset_u
            parts.append((quad, face_role, [(a0, v0), (a1, v0), (b0, v1), (b1, v1)], smooth))

    def cap(ring, centre, reverse):
        order = list(range(8))
        if reverse:
            order.reverse()
        center_uv = (0.5 + offset_u, 0.5 + offset_v)
        for k in range(8):
            j0, j1 = order[k], order[(k + 1) % 8]
            tri = [centre, ring[j0], ring[j1]]
            uv = [center_uv]
            for point in (ring[j0], ring[j1]):
                delta = point - centre
                uv.append((0.5 + delta.dot(u_axis) / tile_cap + offset_u,
                           0.5 + delta.dot(v_axis) / tile_cap + offset_v))
            parts.append((tri, cap_role, uv, False))

    cap(rings[0], centers[0], True)
    cap(rings[-1], centers[-1], False)
    return parts


def build_posts(cycle):
    parts = []
    for corner_index, (sx, sy) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        seed = 21001 + corner_index * 17
        outer_faces = {1 if sx > 0 else 5, 3 if sy > 0 else 7}
        inner_main = [side for side in (1, 3, 5, 7) if side not in outer_faces]
        overrides = {}
        for side in inner_main:
            for segment in (0, 1):
                overrides[(segment, side)] = BARK
        overrides[(0, 2)] = BARK
        overrides[(0, 6)] = BARK
        # Weathering: the lowest 0.50 m of every post is damp and lichen-dark.
        for segment in (0, 1):
            for side in range(8):
                if side in (0, 2, 4, 6):
                    continue
                if (segment, side) not in overrides:
                    overrides[(segment, side)] = DAMP
        parts += member((sx * core.POST_CENTER, sy * core.POST_CENTER, 0.0),
                        (sx * core.POST_CENTER, sy * core.POST_CENTER, core.POST_TOP),
                        Vector((1, 0, 0)), core.HALF_POST, core.HALF_POST, PINE, seed,
                        sections=10, chamfer=0.016 if cycle >= 3 else 0.015, wobble=0.0,
                        drift_u=0.0, drift_v=0.0, face_overrides=overrides, cap_role=END)
    core._parts_to_object("Posts", parts)
    return len(parts)


def build_beams(cycle):
    parts = []
    for index, y in enumerate((-core.POST_CENTER, core.POST_CENTER)):
        seed = 22001 + index * 23
        x_wear = {(2, 7): WORN, (3, 7): WORN, (1, 7): SILVER, (4, 7): SILVER}
        parts += member((-0.996, y, 1.25), (0.996, y, 1.25), Vector((0, 1, 0)),
                        0.105, 0.11, PINE, seed, sections=6, chamfer=0.016,
                        wobble=0.005, drift_u=0.002, drift_v=0.002, face_overrides=x_wear,
                        uv_scale=0.94 if index == 0 else 1.03)
    for index, x in enumerate((-core.POST_CENTER, core.POST_CENTER)):
        seed = 22101 + index * 23
        y_wear = {(2, 3): WORN, (3, 3): WORN, (1, 3): SILVER, (4, 3): SILVER}
        parts += member((x, -0.996, 1.25), (x, 0.996, 1.25), Vector((1, 0, 0)),
                        0.105, 0.11, PINE, seed, sections=6, chamfer=0.016,
                        wobble=0.005, drift_u=0.002, drift_v=0.002, face_overrides=y_wear,
                        uv_scale=0.97 if index == 0 else 1.05)
    core._parts_to_object("Beams", parts)
    return len(parts)


# Per-plank material plan: edges stay darker and sheltered, the walked centre
# bleaches toward silver-grey, two planks are replaced in aged pine.
PLANK_ROLES = (WORN, PINE, WORN, SILVER, SILVER, SILVER, SILVER, SILVER, WORN, PINE, WORN, SILVER)


def build_planks(cycle):
    del core.PLANK_LAYOUT[:]
    rng = random.Random(23000)
    count = 12
    span = 1.98
    gap = 0.011
    raw = [rng.uniform(0.90, 1.10) for _ in range(count)]
    total_raw = sum(raw)
    usable = span - gap * (count - 1)
    widths = [value / total_raw * usable for value in raw]
    cursor = -span * 0.5
    parts = []
    for index, width in enumerate(widths):
        x_center = cursor + width * 0.5
        cursor += width + gap
        seed = 23100 + index * 31
        plank_rng = random.Random(seed)
        y0 = -(0.778 + plank_rng.uniform(-0.0015, 0.0))
        y1 = (0.778 + plank_rng.uniform(-0.0015, 0.0))
        z_center = 1.380 + plank_rng.uniform(-0.0018, 0.0018)
        role = PLANK_ROLES[index]
        uv_scale = plank_rng.uniform(0.86, 1.16)
        flip_v = plank_rng.random() < 0.5
        plank_under = {(3, 3): PINE if role != PINE else WORN}
        if cycle >= 3:
            # Worn top arrises: the two upper edge strips take the silver role
            # so traffic wear catches the edge highlight.
            plank_under = {(seg, 3): SILVER for seg in range(4)}
            plank_under[(3, 3)] = PINE
        parts += member((x_center, y0, z_center), (x_center, y1, z_center),
                        Vector((1, 0, 0)), width * 0.5, 0.02, role, seed,
                        sections=4, chamfer=0.0075 if cycle >= 3 else 0.006, wobble=0.006,
                        drift_u=0.0015, drift_v=0.0012, face_overrides=plank_under,
                        cap_role=END, uv_scale=uv_scale, flip_v=flip_v)
        core.PLANK_LAYOUT.append({"index": index, "x": x_center, "width": width,
                                  "top_z": z_center + 0.02, "role": role, "uv_scale": round(uv_scale, 4)})
    core._parts_to_object("DeckPlanks", parts)
    return len(parts)


def build_rails(cycle):
    parts = []
    for index, y in enumerate((-core.POST_CENTER, core.POST_CENTER)):
        top_over = {(seg, 0): SILVER for seg in range(7)}
        top_over.update({(seg, 4): SILVER for seg in range(7)})
        parts += member((-0.996, y, 2.435), (0.996, y, 2.435), Vector((0, 1, 0)),
                        0.05, 0.06, WORN, 24001 + index * 41, sections=7,
                        chamfer=0.022, wobble=0.005, drift_u=0.0015, drift_v=0.002,
                        face_overrides=top_over, uv_scale=0.93 + 0.08 * index)
        parts += member((-0.996, y, 2.04), (0.996, y, 2.04), Vector((0, 1, 0)),
                        0.035, 0.05, WORN, 24101 + index * 41, sections=5,
                        chamfer=0.012, wobble=0.005, drift_u=0.002, drift_v=0.002,
                        uv_scale=1.07 - 0.09 * index)
    for index, sign in enumerate((-1.0, 1.0)):
        y = sign * 0.7625
        parts += member((-0.776, y, 1.475), (0.776, y, 1.475), Vector((0, 1, 0)),
                        0.0175, 0.075, PINE, 24201 + index * 41, sections=4,
                        chamfer=0.008, wobble=0.005, drift_u=0.001, drift_v=0.0015,
                        uv_scale=0.9 + 0.11 * index)
    core._parts_to_object("Guardrails", parts)
    return len(parts)


def build_braces(cycle):
    parts = []
    seed = 25000
    for face_sign in (-1.0, 1.0):
        y0 = face_sign * core.POST_CENTER
        for brace_index, x_pair in enumerate(((-0.88, 0.88), (0.88, -0.88))):
            seed += 13
            low_z, high_z = (0.15, 1.11) if brace_index == 0 else (1.11, 0.15)
            y = y0 + face_sign * (0.028 if brace_index == 0 else -0.028)
            parts += member((x_pair[0], y, low_z), (x_pair[1], y, high_z),
                            Vector((0, 1, 0)), 0.0275, 0.05, PINE, seed,
                            sections=3, chamfer=0.009, wobble=0.006,
                            drift_u=0.0015, drift_v=0.002, uv_scale=0.9 + 0.03 * brace_index)
    for face_sign in (-1.0, 1.0):
        x0 = face_sign * core.POST_CENTER
        for brace_index, y_pair in enumerate(((-0.88, 0.88), (0.88, -0.88))):
            seed += 13
            low_z, high_z = (0.15, 1.11) if brace_index == 0 else (1.11, 0.15)
            x = x0 + face_sign * (0.028 if brace_index == 0 else -0.028)
            parts += member((x, y_pair[0], low_z), (x, y_pair[1], high_z),
                            Vector((1, 0, 0)), 0.0275, 0.05, PINE, seed,
                            sections=3, chamfer=0.009, wobble=0.006,
                            drift_u=0.0015, drift_v=0.002, uv_scale=0.95 + 0.03 * brace_index)
    core._parts_to_object("CrossBraces", parts)
    return len(parts)


def build_knee_braces(cycle):
    parts = []
    seed = 25500
    for side_sign in (-1.0, 1.0):
        y = side_sign * core.POST_CENTER
        for end_sign in (-1.0, 1.0):
            seed += 11
            start = (end_sign * 0.76, y, 2.10)
            end = (end_sign * 0.56, y, 2.372)
            parts += member(start, end, Vector((0, 1, 0)), 0.028, 0.038,
                            PINE, seed, sections=2, chamfer=0.007, wobble=0.004,
                            drift_u=0.0006, drift_v=0.0008, uv_scale=0.92 + 0.05 * side_sign)
    core._parts_to_object("KneeBraces", parts)
    return len(parts)


def build_ironwork(cycle):
    parts = []
    seed = 26000
    # --- OST-TECH-02 collars, rosettes and deck screws (preserved) ---
    for y_sign in (-1.0, 1.0):
        for x_sign in (-1.0, 1.0):
            seed += 7
            y = y_sign * core.POST_CENTER
            x = x_sign * 0.755
            parts += core.plate_parts((x, y_sign * 0.896, 1.136), (0.05, 0.208, 0.008), IRON, "x", 0.0025, seed)
            parts += core.plate_parts((x, y_sign * 0.782, 1.25), (0.05, 0.008, 0.244), IRON, "x", 0.0025, seed + 1)
            parts += core.cylinder_parts((x, y_sign * 0.778, 1.25), (0.0, -y_sign, 0.0),
                                         0.014, 0.012, IRON, 8, seed + 2)
    for x_sign in (-1.0, 1.0):
        for y_sign in (-1.0, 1.0):
            seed += 7
            x = x_sign * core.POST_CENTER
            y = y_sign * 0.755
            parts += core.plate_parts((x_sign * 0.896, y, 1.136), (0.208, 0.05, 0.008), IRON, "y", 0.0025, seed)
            parts += core.plate_parts((x_sign * 0.782, y, 1.25), (0.008, 0.05, 0.244), IRON, "y", 0.0025, seed + 1)
            parts += core.cylinder_parts((x_sign * 0.778, y, 1.25), (-x_sign, 0.0, 0.0),
                                         0.014, 0.012, IRON, 8, seed + 2)
    for y_sign in (-1.0, 1.0):
        seed += 5
        y_face = y_sign * (core.POST_CENTER + 0.028 + 0.0275)
        parts += core.cylinder_parts((0.0, y_face - y_sign * 0.004, 0.63), (0.0, y_sign, 0.0),
                                     0.045, 0.014, IRON, 12, seed)
        parts += core.cylinder_parts((0.0, y_face + y_sign * 0.006, 0.63), (0.0, y_sign, 0.0),
                                     0.014, 0.010, IRON, 8, seed + 1)
    for x_sign in (-1.0, 1.0):
        seed += 5
        x_face = x_sign * (core.POST_CENTER + 0.028 + 0.0275)
        parts += core.cylinder_parts((x_face - x_sign * 0.004, 0.0, 0.63), (x_sign, 0.0, 0.0),
                                     0.045, 0.014, IRON, 12, seed)
        parts += core.cylinder_parts((x_face + x_sign * 0.006, 0.0, 0.63), (x_sign, 0.0, 0.0),
                                     0.014, 0.010, IRON, 8, seed + 1)
    for plank in core.PLANK_LAYOUT:
        for y_sign in (-1.0, 1.0):
            seed += 3
            parts += core.cylinder_parts((plank["x"], y_sign * core.POST_CENTER, plank["top_z"] - 0.002),
                                         (0.0, 0.0, 1.0), 0.009, 0.006, IRON, 6, seed)
    if cycle < 2:
        core._parts_to_object("Ironwork", parts)
        return len(parts)

    # --- Cycle 2: forged straps readable from outside and from the walkway ---
    # 1. Vertical beam straps on the visible outer beam faces, inside y=+-0.996.
    for y_sign in (-1.0, 1.0):
        for x_sign in (-1.0, 1.0):
            for x_offset in (0.52, 0.71):
                seed += 11
                x = x_sign * x_offset
                y_face = y_sign * (core.POST_CENTER + 0.105)
                parts += core.plate_parts((x, y_face - y_sign * 0.004, 1.25), (0.058, 0.007, 0.242),
                                          IRON, "x", 0.0022, seed)
                for z_bolt in (1.185, 1.315):
                    parts += core.cylinder_parts((x, y_face - y_sign * 0.0015, z_bolt),
                                                 (0.0, y_sign, 0.0), 0.013, 0.010, IRON, 6, seed + 1)
    # 2. End beams: straps on the visible outer faces (x = +-0.996).
    for x_sign in (-1.0, 1.0):
        for y_sign in (-1.0, 1.0):
            for y_offset in (0.52, 0.71):
                seed += 11
                y = y_sign * y_offset
                x_face = x_sign * (core.POST_CENTER + 0.105)
                parts += core.plate_parts((x_face - x_sign * 0.004, y, 1.25), (0.007, 0.058, 0.242),
                                          IRON, "y", 0.0022, seed)
                for z_bolt in (1.185, 1.315):
                    parts += core.cylinder_parts((x_face - x_sign * 0.0015, y, z_bolt),
                                                 (x_sign, 0.0, 0.0), 0.013, 0.010, IRON, 6, seed + 1)
    # 3. Rail-end straps on the walkway face of the top rails, next to each post.
    for y_sign in (-1.0, 1.0):
        y_face = y_sign * (core.POST_CENTER - 0.05)  # inner face of the top rail
        for x_sign in (-1.0, 1.0):
            seed += 13
            x = x_sign * 0.70
            parts += core.plate_parts((x, y_face + y_sign * 0.0035, 2.433), (0.050, 0.007, 0.116),
                                      IRON, "x", 0.002, seed)
            for z_bolt in (2.394, 2.472):
                parts += core.cylinder_parts((x, y_face + y_sign * 0.008, z_bolt),
                                             (0.0, -y_sign, 0.0), 0.011, 0.010, IRON, 6, seed + 1)
    # 4. Knee-brace end plates + bolts at the post-side bearing (visible from walkway).
    for side_sign in (-1.0, 1.0):
        y_face = side_sign * (core.POST_CENTER - 0.028)
        for end_sign in (-1.0, 1.0):
            seed += 17
            x = end_sign * 0.725
            parts += core.plate_parts((x, y_face, 2.115), (0.055, 0.007, 0.085),
                                      IRON, "x", 0.002, seed)
            parts += core.cylinder_parts((x, y_face - side_sign * 0.007, 2.115),
                                         (0.0, -side_sign, 0.0), 0.012, 0.011, IRON, 6, seed + 1)
    core._parts_to_object("Ironwork", parts)
    return len(parts)


def build_anchors():
    return core.build_anchors()


def main():
    args = parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)
    args.glb.parent.mkdir(parents=True, exist_ok=True)
    args.blend.parent.mkdir(parents=True, exist_ok=True)
    b2_dir = SCRIPT_DIR.parents[2] / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction" / "b2" / "materials"
    ot2_dir = SCRIPT_DIR.parents[2] / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction" / "ost_tech_02" / "materials" / "iron_forged"
    derived_dir = args.blend.resolve().parents[2] / "materials"
    timings = []
    total_start = time.perf_counter()

    def step(name, function, *step_args):
        start = time.perf_counter()
        value = function(*step_args)
        timings.append({"step": name, "seconds": round(time.perf_counter() - start, 4)})
        return value

    asset_id = "ostravon-ostech04-bridge-bay-ql-v01-c%d" % args.loop_cycle
    step("prepare_asset", prepare_quality_asset, b2_dir, ot2_dir, derived_dir, asset_id, args.loop_cycle)
    step("build_posts", build_posts, args.loop_cycle)
    step("build_beams", build_beams, args.loop_cycle)
    step("build_planks", build_planks, args.loop_cycle)
    step("build_rails", build_rails, args.loop_cycle)
    step("build_braces", build_braces, args.loop_cycle)
    step("build_knee_braces", build_knee_braces, args.loop_cycle)
    step("build_ironwork", build_ironwork, args.loop_cycle)
    step("build_anchors", build_anchors)
    if not args.skip_presentation:
        step("create_presentation", core.create_presentation, args.samples)
    export_result = step("export_delivery", core.export_delivery,
                         str(args.glb).replace("\\", "/"), str(args.blend).replace("\\", "/"))
    total_seconds = round(time.perf_counter() - total_start, 4)
    stats = core.collect_stats()
    stats["method"] = "quality_loop_v01"
    stats["cycle"] = args.loop_cycle
    stats["export"] = export_result
    stats["timings"] = timings
    stats["total_seconds"] = total_seconds
    (args.out_dir / "stats.json").write_text(json.dumps(stats, indent=2) + "\n", encoding="utf-8")
    (args.out_dir / "timing.json").write_text(json.dumps({"cycle": args.loop_cycle, "total_seconds": total_seconds,
                                                          "steps": timings}, indent=2) + "\n", encoding="utf-8")
    print("OST_TECH_04_QL_OK cycle=%d triangles=%d materials=%d bbox_godot=%s glb_bytes=%d total_s=%.3f" % (
        args.loop_cycle, stats["triangle_count"], stats["material_count"], stats["bbox_size_godot"],
        args.glb.stat().st_size, total_seconds))


if __name__ == "__main__":
    main()
