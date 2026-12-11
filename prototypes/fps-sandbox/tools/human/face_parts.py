"""Fit CC0 MakeHuman facial assets against the full, unstripped human mesh."""

import importlib
from pathlib import Path

import bpy
import numpy as np


PARTS = (
    ("HumanEyes", "eyes/high-poly/high-poly.mhclo", "eyes/materials/grey_eye.png"),
    ("HumanBrows", "eyebrows/eyebrow004/eyebrow004.mhclo", "eyebrows/eyebrow004/eyebrow004.png"),
    ("HumanLashes", "eyelashes/eyelashes01/eyelashes01.mhclo", "eyelashes/eyelashes01/eyelashes01.png"),
    ("HumanTeeth", "teeth/teeth_shape01/teeth_shape01.mhclo", "teeth/teeth_shape01/teeth.png"),
)
SKIN_TEXTURE = "skins/young_caucasian_male/young_lightskinned_male_diffuse.png"


def array_coordinates(points):
    values = np.empty(len(points) * 3, dtype=np.float32)
    points.foreach_get("co", values)
    return values.reshape((-1, 3))


def textured_material(name, path, *, alpha=False, roughness=0.5):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = roughness
    node = material.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = bpy.data.images.load(str(path), check_existing=True)
    node.image.pack()
    material.node_tree.links.new(node.outputs["Color"], shader.inputs["Base Color"])
    if alpha:
        material.node_tree.links.new(node.outputs["Alpha"], shader.inputs["Alpha"])
        material.surface_render_method = "DITHERED"
    return material


class FittingMap:
    """Weighted triangle attachment data and the asset's reference dimensions."""

    def __init__(self, source):
        attachments = [source.verts[index] for index in range(len(source.verts))]
        self.indices = np.asarray([a["verts"] for a in attachments], dtype=np.int32)
        self.weights = np.asarray([a["weights"] for a in attachments], dtype=np.float32)
        self.offsets = np.asarray([a["offsets"] for a in attachments], dtype=np.float32)
        self.reference_axes = (source.x_scale, source.z_scale, source.y_scale)

    def fit(self, positions):
        scale = np.full(3, 0.1, dtype=np.float32)
        for axis, reference in enumerate(self.reference_axes):
            if reference:
                first, second, distance = reference
                scale[axis] = abs(positions[first, axis] - positions[second, axis]) / distance
        attached = (positions[self.indices] * self.weights[:, :, None]).sum(axis=1)
        return attached + self.offsets * scale


def add_part(name, mapping_path, texture, human, rig, neutral, shapes, ground, mhclo_class, clothes_service):
    source = mhclo_class()
    source.load(str(mapping_path))
    part = source.load_mesh(bpy.context)
    part.name = name
    clothes_service.fit_clothes_to_human(part, human, source, set_parent=False)
    reference = array_coordinates(part.data.vertices)
    mapping = FittingMap(source)
    fitted = mapping.fit(neutral)
    error = float(np.max(np.abs(reference - fitted)))
    if error > 0.00005:
        raise RuntimeError(f"{name}: fitted positions disagree with MPFB ({error}m)")
    part.parent = rig
    part.location = (0, 0, 0)
    part.rotation_euler = (0, 0, 0)
    part.scale = (1, 1, 1)
    fitted[:, 2] -= ground
    part.data.vertices.foreach_set("co", fitted.ravel())
    part.shape_key_add(name="Basis")
    exported = []
    for morph, positions in shapes.items():
        target = mapping.fit(positions)
        target[:, 2] -= ground
        if np.max(np.abs(target - fitted)) <= 1e-5:
            continue
        key = part.shape_key_add(name=morph)
        key.data.foreach_set("co", target.ravel())
        key.value = 0.0
        exported.append(morph)
    if not exported:
        raise RuntimeError(f"No fitting morphs for {name}")
    # The current game-engine rig has no eye or jaw bones. These parts follow
    # head motion; independent gaze and jaw animation need a later rig revision.
    group = part.vertex_groups.new(name="head")
    group.add(list(range(len(part.data.vertices))), 1.0, "REPLACE")
    modifier = part.modifiers.new("HumanArmature", "ARMATURE")
    modifier.object = rig
    part.data.materials.clear()
    alpha = name in ("HumanEyes", "HumanBrows", "HumanLashes")
    material = textured_material(name + "Material", texture, alpha=alpha,
                                 roughness=0.27 if name == "HumanEyes" else 0.6)
    part.data.materials.append(material)
    if name == "HumanEyes":
        material.name = "EyeLeft"
        other = material.copy()
        other.name = "EyeRight"
        part.data.materials.append(other)
    for polygon in part.data.polygons:
        polygon.use_smooth = True
        if name == "HumanEyes":
            polygon.material_index = int(sum(fitted[index, 0] for index in polygon.vertices) < 0)
        else:
            polygon.material_index = 0
    part.data.update()
    part.data.calc_loop_triangles()
    print(name, "fitting targets:", len(exported), "reference error:", error)
    return part, {"source": str(mapping_path.name), "morph_names": exported,
                  "vertices": len(part.data.vertices), "triangles": len(part.data.loop_triangles),
                  "fit_reference_max_error_m": error}


def add_face_parts(human_service, human, rig, neutral, shapes):
    package = human_service.__module__.split(".services.")[0]
    location = importlib.import_module(package + ".services.locationservice").LocationService
    mhclo_class = importlib.import_module(package + ".entities.clothes.mhclo").Mhclo
    clothes_service = importlib.import_module(package + ".services.clothesservice").ClothesService
    data = Path(location.get_user_data())
    body_group = human.vertex_groups["body"].index
    ground = min(float(neutral[vertex.index, 2]) for vertex in human.data.vertices
                 if any(group.group == body_group and group.weight > 0 for group in vertex.groups))
    parts = []
    manifest = {}
    for name, mapping, texture in PARTS:
        part, info = add_part(name, data / mapping, data / texture,
                              human, rig, neutral, shapes, ground, mhclo_class, clothes_service)
        info["source"] = mapping
        info["texture"] = texture
        parts.append(part)
        manifest[name] = info
    return parts, manifest, data / SKIN_TEXTURE
