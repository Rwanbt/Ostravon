"""Shared Blender-side builder for the OST-TECH-02 modular forest bridge bay.

The module is authored in meters with Blender's +Z up. It is exported with the
standard glTF Y-up conversion, so Blender (x, y, z) becomes Godot (x, z, -y).
Only bpy, math, random and mathutils are imported so the same source can run in
headless Blender (method A) and in live Blender through MCP safe mode (method B).
"""
import math
import random

import bmesh
import bpy
from mathutils import Vector

TAU = math.tau
PINE = "b2_pine_smoked"
WORN = "b2_pine_worn"
END = "b2_end_grain"
BARK = "b2_bark"
IRON = "iron_forged"
ROLES = (PINE, WORN, END, BARK, IRON)
TILE_M = {PINE: 0.58, WORN: 0.58, END: 0.24, BARK: 0.85, IRON: 0.35}
NORMAL_STRENGTH = {PINE: 0.95, WORN: 0.88, END: 0.95, BARK: 1.0, IRON: 0.85}
ROUGHNESS_SCALE = {PINE: 0.97, WORN: 0.95, END: 0.98, BARK: 0.98, IRON: 0.98}

ROOT_NAME = "BridgeBay"
DECK_TOP = 1.40
POST_TOP = 2.50
POST_CENTER = 0.89
HALF_POST = 0.11
ANCHORS_GODOT = {
    "base": (0.0, 0.0, 0.0),
    "foot_px_pz": (0.89, 0.0, 0.89),
    "foot_nx_pz": (-0.89, 0.0, 0.89),
    "foot_px_nz": (0.89, 0.0, -0.89),
    "foot_nx_nz": (-0.89, 0.0, -0.89),
    "deck_top_center": (0.0, DECK_TOP, 0.0),
    "side_px": (1.0, DECK_TOP, 0.0),
    "side_nx": (-1.0, DECK_TOP, 0.0),
    "side_pz": (0.0, DECK_TOP, 1.0),
    "side_nz": (0.0, DECK_TOP, -1.0),
    "post_top_px_pz": (0.89, POST_TOP, 0.89),
    "post_top_nx_pz": (-0.89, POST_TOP, 0.89),
    "post_top_px_nz": (0.89, POST_TOP, -0.89),
    "post_top_nx_nz": (-0.89, POST_TOP, -0.89),
}
PLANK_LAYOUT = []


_OSTECH02_STATE_BOX = {"state": None}


def _state(create=False):
    # Safe mode forbids `global`, so the persistent state lives in a mutable box.
    if _OSTECH02_STATE_BOX["state"] is None and create:
        _OSTECH02_STATE_BOX["state"] = {"paths": {}, "materials": {}, "root": None, "asset_id": ""}
    return _OSTECH02_STATE_BOX["state"]


def _blender_anchor(godot_position):
    x, y, z = godot_position
    return Vector((x, -z, y))


def _color_texture_inputs(node):
    return node


def _build_material(name, base_dir):
    material = bpy.data.materials.get(name)
    if material is not None:
        bpy.data.materials.remove(material)
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    principled = nodes.get("Principled BSDF")
    principled.inputs["Metallic"].default_value = 0.72 if name == IRON else 0.0

    def texture(filename, non_color):
        node = nodes.new("ShaderNodeTexImage")
        image = bpy.data.images.load(base_dir + "/" + filename, check_existing=True)
        if non_color:
            image.colorspace_settings.name = "Non-Color"
        node.image = image
        node.interpolation = "Linear"
        return node

    color = texture("baseColor.jpg", False)
    links.new(color.outputs["Color"], principled.inputs["Base Color"])
    normal_texture = texture("normal.jpg", True)
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.inputs["Strength"].default_value = NORMAL_STRENGTH[name]
    links.new(normal_texture.outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], principled.inputs["Normal"])
    roughness = texture("roughness.jpg", True)
    if ROUGHNESS_SCALE[name] == 1.0:
        links.new(roughness.outputs["Color"], principled.inputs["Roughness"])
    else:
        scale = nodes.new("ShaderNodeMath")
        scale.operation = "MULTIPLY"
        scale.inputs[1].default_value = ROUGHNESS_SCALE[name]
        links.new(roughness.outputs["Color"], scale.inputs[0])
        links.new(scale.outputs[0], principled.inputs["Roughness"])
    ao = texture("ao.jpg", True)
    group = bpy.data.node_groups.get("glTF Material Output")
    if group is None:
        group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        group.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gltf_node = nodes.new("ShaderNodeGroup")
    gltf_node.node_tree = group
    gltf_node.name = "glTF Material Output"
    links.new(ao.outputs["Color"], gltf_node.inputs["Occlusion"])
    material["ostravon_uv_tile_m"] = TILE_M[name]
    material["ostech02_role"] = name
    return material


def _clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for collection in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.images,
                       bpy.data.lights, bpy.data.cameras):
        for block in list(collection):
            try:
                collection.remove(block)
            except Exception:
                pass
    for collection in list(bpy.data.collections):
        try:
            bpy.data.collections.remove(collection)
        except Exception:
            pass


def prepare_asset(b2_material_dir, otech_material_dir, asset_id):
    """Clear the isolated scene, build the five PBR materials and the root empty."""
    _clear_scene()
    state = _state(create=True)
    state["paths"] = {"b2": b2_material_dir, "otech": otech_material_dir}
    state["asset_id"] = asset_id
    state["materials"] = {}
    for role in ROLES:
        base = (b2_material_dir + "/" + role) if role != IRON else otech_material_dir
        state["materials"][role] = _build_material(role, base)
    root = bpy.data.objects.new(ROOT_NAME, None)
    root.empty_display_type = "PLAIN_AXES"
    root.empty_display_size = 0.2
    bpy.context.scene.collection.objects.link(root)
    root["asset_family"] = "ostravon-ost-tech-02-bridge-bay"
    root["asset_id"] = asset_id
    root["units"] = "meter"
    root["coordinate_system"] = "glTF/Godot +Y up; Blender authoring +Z up"
    root["contract_reference"] = "ostravon-construction-axis-2m 2.0.0-review (read-only)"
    state["root"] = root
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    return {"asset_id": asset_id, "materials": list(state["materials"].keys()), "root": ROOT_NAME}


def _require_state():
    state = _state(create=False)
    if state is None or state.get("root") is None:
        raise RuntimeError("prepare_asset() must run before building parts")
    return state


def _parts_to_object(name, parts):
    state = _require_state()
    root = state["root"]
    old = bpy.data.objects.get(name)
    if old is not None:
        old_mesh = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        if old_mesh is not None and old_mesh.users == 0:
            bpy.data.meshes.remove(old_mesh)
    vertices, faces, face_roles, face_uvs, face_smooth = [], [], [], [], []
    for points, role, uvs, smooth in parts:
        base = len(vertices)
        vertices.extend([tuple(float(c) for c in point) for point in points])
        faces.append(tuple(range(base, base + len(points))))
        face_roles.append(role)
        face_uvs.extend([(float(u), float(v)) for u, v in uvs])
        face_smooth.append(bool(smooth))
    mesh = bpy.data.meshes.new(name + "_Mesh")
    mesh.from_pydata(vertices, [], faces)
    used_roles = []
    for role in face_roles:
        if role not in used_roles:
            used_roles.append(role)
    for role in used_roles:
        mesh.materials.append(state["materials"][role])
    mesh.update()
    role_to_index = {role: index for index, role in enumerate(used_roles)}
    uv_layer = mesh.uv_layers.new(name="UVMap")
    for polygon, role, smooth in zip(mesh.polygons, face_roles, face_smooth):
        polygon.material_index = role_to_index[role]
        polygon.use_smooth = smooth
    for loop_index, uv in enumerate(face_uvs):
        if loop_index < len(uv_layer.data):
            uv_layer.data[loop_index].uv = uv
    mesh.update()
    # Weld coincident ring/cap vertices so each timber is a closed shell before
    # export; UVs stay per face-corner and are not merged.
    weld = bmesh.new()
    weld.from_mesh(mesh)
    bmesh.ops.remove_doubles(weld, verts=weld.verts, dist=1e-6)
    weld.to_mesh(mesh)
    weld.free()
    mesh.validate(clean_customdata=False)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    obj["component"] = name
    obj["role_list"] = ",".join(used_roles)
    return obj


def _ring_points(half_u, half_v, chamfer):
    cu = min(chamfer, half_u * 0.45)
    cv = min(chamfer, half_v * 0.45)
    return [
        (half_u - cu, -half_v), (half_u, -half_v + cv),
        (half_u, half_v - cv), (half_u - cu, half_v),
        (-half_u + cu, half_v), (-half_u, half_v - cv),
        (-half_u, -half_v + cv), (-half_u + cu, -half_v),
    ]


def hewn_member(start, end, width_axis, half_w, half_h, role, seed,
                sections=4, chamfer=0.012, wobble=0.004, drift_u=0.0,
                drift_v=0.0, face_overrides=None, cap_role=END, smooth=False):
    """Chamfered, lightly wobbly timber with metric UVs (U around, V along)."""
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
    tile = TILE_M[role]
    tile_cap = TILE_M[cap_role]
    rings, centers, perimeters = [], [], []
    for index in range(sections + 1):
        t = index / sections
        envelope = math.sin(math.pi * t)
        centre = start.lerp(end, t)
        centre = centre + u_axis * (drift_u * envelope * math.sin(phase + 2.3 * t))
        centre = centre + v_axis * (drift_v * envelope * math.sin(phase * 0.7 + 3.1 * t))
        factor = 1.0 + wobble * envelope * math.sin(phase + 2.1 * t)
        section = _ring_points(half_w * factor, half_h * factor, chamfer)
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
            tile_face = TILE_M[face_role]
            quad = [rings[index][side], rings[index][ahead],
                    rings[index + 1][ahead], rings[index + 1][side]]
            v0 = length * (index / sections) / tile_face + offset_v
            v1 = length * ((index + 1) / sections) / tile_face + offset_v
            uv = [
                (perimeters[index][side] / tile_face + offset_u, v0),
                (perimeters[index][ahead] / tile_face + offset_u, v0),
                (perimeters[index + 1][ahead] / tile_face + offset_u, v1),
                (perimeters[index + 1][side] / tile_face + offset_u, v1),
            ]
            parts.append((quad, face_role, uv, smooth))

    def cap(ring, centre, reverse, cap_tile):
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
                uv.append((0.5 + delta.dot(u_axis) / cap_tile + offset_u,
                           0.5 + delta.dot(v_axis) / cap_tile + offset_v))
            parts.append((tri, cap_role, uv, False))

    cap(rings[0], centers[0], True, tile_cap)
    cap(rings[-1], centers[-1], False, tile_cap)
    return parts


def plate_parts(center, size, role=IRON, axis="x", chamfer=0.0025, seed=1):
    center = Vector(center)
    sx, sy, sz = size
    if axis == "x":
        start, end = center + Vector((-sx * 0.5, 0, 0)), center + Vector((sx * 0.5, 0, 0))
        return hewn_member(start, end, Vector((0, 1, 0)), sy * 0.5, sz * 0.5, role, seed,
                           sections=1, chamfer=chamfer, wobble=0.0, cap_role=role)
    if axis == "y":
        start, end = center + Vector((0, -sy * 0.5, 0)), center + Vector((0, sy * 0.5, 0))
        return hewn_member(start, end, Vector((1, 0, 0)), sx * 0.5, sz * 0.5, role, seed,
                           sections=1, chamfer=chamfer, wobble=0.0, cap_role=role)
    start, end = center + Vector((0, 0, -sz * 0.5)), center + Vector((0, 0, sz * 0.5))
    return hewn_member(start, end, Vector((1, 0, 0)), sx * 0.5, sy * 0.5, role, seed,
                       sections=1, chamfer=chamfer, wobble=0.0, cap_role=role)


def cylinder_parts(center, normal, radius, depth, role=IRON, sides=8, seed=0):
    rng = random.Random(seed)
    axis = Vector(normal).normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(axis.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    tangent = ref.cross(axis).normalized()
    bitangent = axis.cross(tangent).normalized()
    tile = TILE_M[role]
    offset_u, offset_v = rng.uniform(0, 1), rng.uniform(0, 1)
    center = Vector(center)
    low = center - axis * (depth * 0.5)
    high = center + axis * (depth * 0.5)
    ring_low, ring_high = [], []
    for index in range(sides):
        angle = TAU * index / sides
        radial = tangent * (math.cos(angle) * radius) + bitangent * (math.sin(angle) * radius)
        ring_low.append(low + radial)
        ring_high.append(high + radial)
    circumference = TAU * radius
    parts = []
    for index in range(sides):
        ahead = (index + 1) % sides
        u0 = circumference * index / sides / tile + offset_u
        u1 = circumference * (index + 1) / sides / tile + offset_u
        v0 = offset_v
        v1 = depth / tile + offset_v
        quad = [ring_low[index], ring_low[ahead], ring_high[ahead], ring_high[index]]
        parts.append((quad, role, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], False))

    def cap(ring, midpoint, flip):
        order = list(range(sides))
        if flip:
            order.reverse()
        center_uv = (0.5 + offset_u, 0.5 + offset_v)
        for k in range(sides):
            a = ring[order[k]]
            b = ring[order[(k + 1) % sides]]
            tri = [midpoint, a, b]
            uv = [center_uv]
            for point in (a, b):
                delta = point - midpoint
                uv.append((0.5 + delta.dot(tangent) / tile + offset_u,
                           0.5 + delta.dot(bitangent) / tile + offset_v))
            parts.append((tri, role, uv, False))

    cap(ring_low, low, True)
    cap(ring_high, high, False)
    return parts


def build_posts():
    parts = []
    for corner_index, (sx, sy) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        seed = 21001 + corner_index * 17
        outer_faces = {1 if sx > 0 else 5, 3 if sy > 0 else 7}
        inner_main = [side for side in (1, 3, 5, 7) if side not in outer_faces]

        bark_faces = {}
        for side in inner_main:
            for segment in (0, 1):
                bark_faces[(segment, side)] = BARK
        bark_faces[(0, 2)] = BARK
        bark_faces[(0, 6)] = BARK
        parts += hewn_member((sx * POST_CENTER, sy * POST_CENTER, 0.0),
                             (sx * POST_CENTER, sy * POST_CENTER, POST_TOP),
                             Vector((1, 0, 0)), HALF_POST, HALF_POST, PINE, seed,
                             sections=10, chamfer=0.015, wobble=0.0,
                             drift_u=0.0, drift_v=0.0, face_overrides=bark_faces, cap_role=END)
    _parts_to_object("Posts", parts)
    return len(parts)


def build_beams():
    parts = []
    for index, y in enumerate((-POST_CENTER, POST_CENTER)):
        seed = 22001 + index * 23

        x_wear = {(2, 7): WORN, (3, 7): WORN}
        parts += hewn_member((-0.996, y, 1.25), (0.996, y, 1.25), Vector((0, 1, 0)),
                             0.105, 0.11, PINE, seed, sections=6, chamfer=0.016,
                             wobble=0.005, drift_u=0.002, drift_v=0.002, face_overrides=x_wear)
    for index, x in enumerate((-POST_CENTER, POST_CENTER)):
        seed = 22101 + index * 23

        y_wear = {(2, 3): WORN, (3, 3): WORN}
        parts += hewn_member((x, -0.996, 1.25), (x, 0.996, 1.25), Vector((1, 0, 0)),
                             0.105, 0.11, PINE, seed, sections=6, chamfer=0.016,
                             wobble=0.005, drift_u=0.002, drift_v=0.002, face_overrides=y_wear)
    _parts_to_object("Beams", parts)
    return len(parts)


def build_planks():
    del PLANK_LAYOUT[:]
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
        role = PINE if index in (2, 9) else WORN

        plank_under = {(0, 3): PINE, (1, 3): PINE, (2, 3): PINE, (3, 3): PINE} if role == WORN else {}
        parts += hewn_member((x_center, y0, z_center), (x_center, y1, z_center),
                             Vector((1, 0, 0)), width * 0.5, 0.02, role, seed,
                             sections=4, chamfer=0.006, wobble=0.006,
                             drift_u=0.0015, drift_v=0.0012, face_overrides=plank_under, cap_role=END)
        PLANK_LAYOUT.append({"index": index, "x": x_center, "width": width, "top_z": z_center + 0.02})
    _parts_to_object("DeckPlanks", parts)
    return len(parts)


def build_rails():
    parts = []
    for index, y in enumerate((-POST_CENTER, POST_CENTER)):
        parts += hewn_member((-0.996, y, 2.435), (0.996, y, 2.435), Vector((0, 1, 0)),
                             0.05, 0.06, WORN, 24001 + index * 41, sections=7,
                             chamfer=0.022, wobble=0.005, drift_u=0.0015, drift_v=0.002)
        parts += hewn_member((-0.996, y, 2.04), (0.996, y, 2.04), Vector((0, 1, 0)),
                             0.035, 0.05, WORN, 24101 + index * 41, sections=5,
                             chamfer=0.012, wobble=0.005, drift_u=0.002, drift_v=0.002)
    for index, sign in enumerate((-1.0, 1.0)):
        y = sign * 0.7625
        parts += hewn_member((-0.776, y, 1.475), (0.776, y, 1.475), Vector((0, 1, 0)),
                             0.0175, 0.075, PINE, 24201 + index * 41, sections=4,
                             chamfer=0.008, wobble=0.005, drift_u=0.001, drift_v=0.0015)
    _parts_to_object("Guardrails", parts)
    return len(parts)


def build_braces():
    parts = []
    seed = 25000
    # Long faces (y = +-0.89): X braces between the corner posts, folded in Z.
    for face_sign in (-1.0, 1.0):
        y0 = face_sign * POST_CENTER
        for brace_index, x_pair in enumerate(((-0.88, 0.88), (0.88, -0.88))):
            seed += 13
            low_z, high_z = (0.15, 1.11) if brace_index == 0 else (1.11, 0.15)
            y = y0 + face_sign * (0.028 if brace_index == 0 else -0.028)
            parts += hewn_member((x_pair[0], y, low_z), (x_pair[1], y, high_z),
                                 Vector((0, 1, 0)), 0.0275, 0.05, PINE, seed,
                                 sections=3, chamfer=0.009, wobble=0.006,
                                 drift_u=0.0015, drift_v=0.002)
    # End faces (x = +-0.89): X braces between the paired posts, folded in X.
    for face_sign in (-1.0, 1.0):
        x0 = face_sign * POST_CENTER
        for brace_index, y_pair in enumerate(((-0.88, 0.88), (0.88, -0.88))):
            seed += 13
            low_z, high_z = (0.15, 1.11) if brace_index == 0 else (1.11, 0.15)
            x = x0 + face_sign * (0.028 if brace_index == 0 else -0.028)
            parts += hewn_member((x, y_pair[0], low_z), (x, y_pair[1], high_z),
                                 Vector((1, 0, 0)), 0.0275, 0.05, PINE, seed,
                                 sections=3, chamfer=0.009, wobble=0.006,
                                 drift_u=0.0015, drift_v=0.002)
    _parts_to_object("CrossBraces", parts)
    return len(parts)


def build_knee_braces():
    parts = []
    seed = 25500
    for side_sign in (-1.0, 1.0):
        y = side_sign * POST_CENTER
        for end_sign in (-1.0, 1.0):
            seed += 11
            start = (end_sign * 0.76, y, 2.10)
            end = (end_sign * 0.56, y, 2.372)
            parts += hewn_member(start, end, Vector((0, 1, 0)), 0.028, 0.038,
                                 PINE, seed, sections=2, chamfer=0.007, wobble=0.004,
                                 drift_u=0.0006, drift_v=0.0008)
    _parts_to_object("KneeBraces", parts)
    return len(parts)


def build_ironwork():
    parts = []
    seed = 26000
    # Eight collars just inside the posts: bottom plate + inner face plate.
    for y_sign in (-1.0, 1.0):
        for x_sign in (-1.0, 1.0):
            seed += 7
            y = y_sign * POST_CENTER
            x = x_sign * 0.755
            parts += plate_parts((x, y_sign * 0.896, 1.136), (0.05, 0.208, 0.008), IRON, "x", 0.0025, seed)
            parts += plate_parts((x, y_sign * 0.782, 1.25), (0.05, 0.008, 0.244), IRON, "x", 0.0025, seed + 1)
            parts += cylinder_parts((x, y_sign * 0.778, 1.25), (0.0, -y_sign, 0.0),
                                    0.014, 0.012, IRON, 8, seed + 2)
    for x_sign in (-1.0, 1.0):
        for y_sign in (-1.0, 1.0):
            seed += 7
            x = x_sign * POST_CENTER
            y = y_sign * 0.755
            parts += plate_parts((x_sign * 0.896, y, 1.136), (0.208, 0.05, 0.008), IRON, "y", 0.0025, seed)
            parts += plate_parts((x_sign * 0.782, y, 1.25), (0.008, 0.05, 0.244), IRON, "y", 0.0025, seed + 1)
            parts += cylinder_parts((x_sign * 0.778, y, 1.25), (-x_sign, 0.0, 0.0),
                                    0.014, 0.012, IRON, 8, seed + 2)
    # Four rosettes with bolts at the brace crossings.
    for y_sign in (-1.0, 1.0):
        seed += 5
        y_face = y_sign * (POST_CENTER + 0.028 + 0.0275)
        parts += cylinder_parts((0.0, y_face - y_sign * 0.004, 0.63), (0.0, y_sign, 0.0),
                                0.045, 0.014, IRON, 12, seed)
        parts += cylinder_parts((0.0, y_face + y_sign * 0.006, 0.63), (0.0, y_sign, 0.0),
                                0.014, 0.010, IRON, 8, seed + 1)
    for x_sign in (-1.0, 1.0):
        seed += 5
        x_face = x_sign * (POST_CENTER + 0.028 + 0.0275)
        parts += cylinder_parts((x_face - x_sign * 0.004, 0.0, 0.63), (x_sign, 0.0, 0.0),
                                0.045, 0.014, IRON, 12, seed)
        parts += cylinder_parts((x_face + x_sign * 0.006, 0.0, 0.63), (x_sign, 0.0, 0.0),
                                0.014, 0.010, IRON, 8, seed + 1)
    # Two countersunk-style screw heads per deck plank, over the beams.
    for plank in PLANK_LAYOUT:
        for y_sign in (-1.0, 1.0):
            seed += 3
            parts += cylinder_parts((plank["x"], y_sign * POST_CENTER, plank["top_z"] - 0.002),
                                    (0.0, 0.0, 1.0), 0.009, 0.006, IRON, 6, seed)
    _parts_to_object("Ironwork", parts)
    return len(parts)


def build_anchors():
    state = _require_state()
    root = state["root"]
    for anchor_name, godot_position in ANCHORS_GODOT.items():
        object_name = "anchor_" + anchor_name
        old = bpy.data.objects.get(object_name)
        if old is not None:
            bpy.data.objects.remove(old, do_unlink=True)
        anchor = bpy.data.objects.new(object_name, None)
        anchor.empty_display_type = "PLAIN_AXES"
        anchor.empty_display_size = 0.08
        bpy.context.scene.collection.objects.link(anchor)
        anchor.parent = root
        anchor.location = _blender_anchor(godot_position)
        anchor["godot_position"] = [float(v) for v in godot_position]
    return len(ANCHORS_GODOT)


def _look_at(camera, target):
    direction = Vector(target) - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def _add_camera(name, location, target, lens):
    camera_data = bpy.data.cameras.new(name + "_Data")
    camera_data.lens = lens
    camera_data.clip_start = 0.05
    camera_data.clip_end = 200.0
    camera = bpy.data.objects.new(name, camera_data)
    bpy.context.scene.collection.objects.link(camera)
    camera.location = Vector(location)
    _look_at(camera, target)
    return camera


def _add_area_light(name, location, target, energy, size, color):
    light_data = bpy.data.lights.new(name + "_Data", type="AREA")
    light_data.energy = energy
    light_data.shape = "DISK"
    light_data.size = size
    light_data.color = color
    light = bpy.data.objects.new(name, light_data)
    bpy.context.scene.collection.objects.link(light)
    light.location = Vector(location)
    _look_at(light, target)
    return light


def create_presentation(samples=32, resolution=(1024, 768)):
    """Add a neutral outdoor studio, three cameras and Cycles settings.

    These helpers are not parented to the BridgeBay root and therefore never
    enter the GLB export.
    """
    scene = bpy.context.scene
    ground_mat = bpy.data.materials.get("PresentationGroundMat")
    if ground_mat is None:
        ground_mat = bpy.data.materials.new("PresentationGroundMat")
        ground_mat.use_nodes = True
        principled = ground_mat.node_tree.nodes.get("Principled BSDF")
        principled.inputs["Base Color"].default_value = (0.16, 0.17, 0.14, 1.0)
        principled.inputs["Roughness"].default_value = 0.95
    ground_parts = hewn_member((-200.0, 0.0, -0.05), (200.0, 0.0, -0.05), Vector((0, 1, 0)),
                               200.0, 0.05, PINE, 1, sections=1, wobble=0.0, cap_role=PINE)
    old = bpy.data.objects.get("PresentationGround")
    if old is not None:
        bpy.data.objects.remove(old, do_unlink=True)
    vertices, faces = [], []
    for points, _role, _uv, _smooth in ground_parts:
        base = len(vertices)
        vertices.extend([tuple(float(c) for c in p) for p in points])
        faces.append(tuple(range(base, base + len(points))))
    mesh = bpy.data.meshes.new("PresentationGround_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(ground_mat)
    mesh.update()
    ground = bpy.data.objects.new("PresentationGround", mesh)
    scene.collection.objects.link(ground)
    ground.location = (0.0, 0.0, 0.0)

    for name in ("CameraHero", "CameraDetail", "CameraFoot", "LightKey", "LightFill", "LightRim"):
        old = bpy.data.objects.get(name)
        if old is not None:
            bpy.data.objects.remove(old, do_unlink=True)
    hero = _add_camera("CameraHero", (4.9, -6.2, 3.25), (0.0, 0.0, 1.18), 50.0)
    _add_camera("CameraDetail", (1.55, -2.55, 2.08), (0.38, -0.8, 1.42), 56.0)
    _add_camera("CameraFoot", (2.8, -3.6, 1.95), (0.0, -0.5, 1.28), 35.0)
    _add_area_light("LightKey", (3.6, -4.2, 5.8), (0.0, 0.0, 1.2), 950.0, 4.5, (1.0, 0.93, 0.84))
    _add_area_light("LightFill", (-4.6, -2.0, 3.2), (0.0, 0.0, 1.3), 420.0, 5.0, (0.76, 0.86, 1.0))
    _add_area_light("LightRim", (0.4, 4.8, 4.6), (0.0, 0.0, 1.4), 780.0, 3.5, (1.0, 0.88, 0.74))

    world = bpy.data.worlds.get("World") or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    background = world.node_tree.nodes.get("Background")
    if background is not None:
        background.inputs["Color"].default_value = (0.50, 0.62, 0.78, 1.0)
        background.inputs["Strength"].default_value = 0.42
    scene.camera = hero
    scene.render.engine = "CYCLES"
    scene.cycles.samples = int(samples)
    scene.cycles.use_denoising = True
    scene.cycles.device = "CPU"
    scene.render.resolution_x = int(resolution[0])
    scene.render.resolution_y = int(resolution[1])
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.render.use_file_extension = True
    return {"ground": "PresentationGround", "cameras": ["CameraHero", "CameraDetail", "CameraFoot"],
            "lights": ["LightKey", "LightFill", "LightRim"], "engine": scene.render.engine,
            "samples": int(samples), "resolution": [int(resolution[0]), int(resolution[1])]}


def collect_stats():
    state = _require_state()
    root = state["root"]
    depsgraph = bpy.context.evaluated_depsgraph_get()
    meshes = []
    bbox_low = Vector((1e9, 1e9, 1e9))
    bbox_high = Vector((-1e9, -1e9, -1e9))
    totals = {"triangles": 0, "vertices": 0, "loops": 0}
    materials_used = set()
    world_vertices = []

    def visit(obj):
        if obj.type == "MESH" and obj.get("component"):
            mesh = obj.data
            obj_tris = sum(len(poly.vertices) - 2 for poly in mesh.polygons)
            totals["triangles"] += obj_tris
            totals["vertices"] += len(mesh.vertices)
            totals["loops"] += len(mesh.loops)
            for slot in obj.material_slots:
                if slot.material is not None:
                    materials_used.add(slot.material.name)
            for vertex in mesh.vertices:
                world = obj.matrix_world @ vertex.co
                world_vertices.append(world)
                for axis in range(3):
                    bbox_low[axis] = min(bbox_low[axis], world[axis])
                    bbox_high[axis] = max(bbox_high[axis], world[axis])
            meshes.append({"name": obj.name, "triangles": obj_tris, "vertices": len(mesh.vertices),
                           "materials": [slot.material.name for slot in obj.material_slots if slot.material],
                           "uv_layers": [layer.name for layer in mesh.uv_layers]})
        for child in obj.children:
            visit(child)

    visit(root)
    images = []
    for material_name in sorted(materials_used):
        material = bpy.data.materials.get(material_name)
        if material is None or not material.use_nodes:
            continue
        for node in material.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image is not None:
                image = node.image
                images.append({"material": material_name, "name": image.name, "path": image.filepath,
                               "size": [int(image.size[0]), int(image.size[1])]})

    def godot(point):
        return [round(point.x, 6), round(point.z, 6), round(-point.y, 6)]

    return {
        "asset_id": state.get("asset_id", ""),
        "root": root.name,
        "triangle_count": totals["triangles"],
        "vertex_count": totals["vertices"],
        "loop_count": totals["loops"],
        "material_count": len(materials_used),
        "materials_used": sorted(materials_used),
        "mesh_objects": meshes,
        "bbox_blender_min": [round(value, 6) for value in bbox_low],
        "bbox_blender_max": [round(value, 6) for value in bbox_high],
        "bbox_godot_min": godot(bbox_low),
        "bbox_godot_max": godot(bbox_high),
        "bbox_size_godot": [round(bbox_high.x - bbox_low.x, 6), round(bbox_high.z - bbox_low.z, 6),
                            round(bbox_high.y - bbox_low.y, 6)],
        "images": images,
        "image_count": len({image["name"] for image in images}),
        "anchors": {name: [float(v) for v in pos] for name, pos in ANCHORS_GODOT.items()},
        "plank_layout": PLANK_LAYOUT,
    }


def _root_hierarchy(root):
    objects = [root]

    def visit(obj):
        for child in obj.children:
            objects.append(child)
            visit(child)

    visit(root)
    return objects


def export_delivery(glb_path, blend_path=None):
    state = _require_state()
    root = state["root"]
    scene = bpy.context.scene
    objects = _root_hierarchy(root)
    for obj in bpy.data.objects:
        if obj is not None:
            obj.select_set(False)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = root
    if blend_path:
        try:
            bpy.ops.file.pack_all()
        except Exception:
            pass
        bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    export_args = {
        "filepath": glb_path,
        "export_format": "GLB",
        "use_selection": True,
        "export_apply": True,
        "export_yup": True,
        "export_cameras": False,
        "export_lights": False,
        "export_extras": True,
        "export_animations": False,
        "export_texcoords": True,
        "export_normals": True,
        "export_materials": "EXPORT",
    }
    try:
        result = bpy.ops.export_scene.gltf(**export_args)
    except TypeError:
        result = bpy.ops.export_scene.gltf(filepath=glb_path, export_format="GLB",
                                            use_selection=True, export_yup=True)
    return {"export_result": str(result), "selected_objects": len(objects), "glb_path": glb_path,
            "blend_path": blend_path or ""}


def render_camera(camera_name, filepath):
    scene = bpy.context.scene
    previous = scene.camera
    camera = bpy.data.objects.get(camera_name)
    if camera is None:
        raise RuntimeError("Unknown camera " + str(camera_name))
    scene.camera = camera
    scene.render.filepath = filepath
    bpy.ops.render.render(write_still=True)
    scene.camera = previous
    return {"camera": camera_name, "filepath": filepath}
