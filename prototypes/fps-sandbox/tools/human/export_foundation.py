"""Offline MPFB authoring tool. Run with Blender, not the Godot runtime."""

import argparse
import hashlib
import importlib
import json
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
from face_catalog import MACROS, build_catalog, write_runtime_catalog
from face_parts import add_face_parts, textured_material, SKIN_TEXTURE


VERSION = "2.0.18"
RIG = "game_engine"


def services():
    packages = [name for name in bpy.context.preferences.addons.keys()
                if name.endswith(".mpfb") or name == "mpfb"]
    if len(packages) != 1:
        raise RuntimeError("Enable exactly one MPFB extension before exporting")
    package = packages[0]
    root = Path(importlib.import_module(package).__file__).parent
    import tomllib
    with (root / "blender_manifest.toml").open("rb") as stream:
        actual = tomllib.load(stream)["version"]
    if actual != VERSION:
        raise RuntimeError(f"Expected MPFB {VERSION}, found {actual}")
    human = importlib.import_module(package + ".services.humanservice").HumanService
    target = importlib.import_module(package + ".services.targetservice").TargetService
    return human, target, root


def coordinates(points):
    values = np.empty(len(points) * 3, dtype=np.float32)
    points.foreach_get("co", values)
    return values.reshape((-1, 3))


def mixed_coordinates(mesh):
    keys = mesh.data.shape_keys.key_blocks
    basis = coordinates(keys[0].data)
    result = basis.copy()
    for key in list(keys)[1:]:
        if key.value:
            result += (coordinates(key.data) - basis) * key.value
    return result


def macro_shape(human_service, target_service, parameter, value):
    info = target_service.get_default_macro_info_dict()
    info[parameter] = value
    obj = human_service.create_human(mask_helpers=False, feet_on_ground=False,
                                     macro_detail_dict=info)
    result = mixed_coordinates(obj)
    mesh = obj.data
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(mesh)
    return result


def collect_shapes(body, human_service, target_service, data_root):
    neutral = mixed_coordinates(body)
    original = coordinates(body.data.shape_keys.key_blocks[0].data)
    shapes = {}
    for parameter in MACROS:
        for suffix, value in (("min", 0.0), ("max", 1.0)):
            shapes[f"{parameter}_{suffix}"] = macro_shape(
                human_service, target_service, parameter, value)
    for row in build_catalog():
        parameter = row["id"]
        for suffix, path in zip(("min", "max"), row["paths"]):
            if not path:
                continue
            file = data_root / "data" / "targets" / (path + ".target.gz")
            if not file.is_file():
                raise FileNotFoundError(file)
            name = f"authoring_{parameter}_{suffix}"
            target_service.load_target(body, str(file), weight=0.0, name=name)
            key = body.data.shape_keys.key_blocks[name]
            shapes[f"{parameter}_{suffix}"] = neutral + coordinates(key.data) - original
            body.shape_key_remove(key)
    return neutral, shapes


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def build_runtime_mesh(body, rig, neutral, shapes):
    body_group = body.vertex_groups["body"].index
    keep = np.array([any(g.group == body_group and g.weight > 0.0
                         for g in v.groups) for v in body.data.vertices])
    if not keep.any() or keep.all():
        raise RuntimeError("Expected distinct body and authoring helper vertices")
    # Bake grounding into both bind-space meshes and bone rests. glTF skin
    # positions are exported in world space; a translated root doubles it in Godot.
    ground = float(neutral[keep, 2].min())
    neutral[:, 2] -= ground
    for shape in shapes.values():
        shape[:, 2] -= ground
    rig.data.transform(Matrix.Translation((0.0, 0.0, -ground)))
    body.shape_key_clear()
    body.data.vertices.foreach_set("co", neutral.ravel())
    body.shape_key_add(name="Basis")
    for name, shape in shapes.items():
        key = body.shape_key_add(name=name)
        key.data.foreach_set("co", shape.ravel())
        key.value = 0.0
    activate(body)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for vertex, retained in zip(body.data.vertices, keep):
        vertex.select = not bool(retained)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="VERT")
    bpy.ops.object.mode_set(mode="OBJECT")
    body.data.update()
    if len(body.data.vertices) != int(keep.sum()):
        raise RuntimeError("Helper removal did not preserve the expected topology")
    if not body.data.uv_layers:
        raise RuntimeError("Body UV layer was lost")
    for polygon in body.data.polygons:
        polygon.use_smooth = True
    for key in list(body.data.shape_keys.key_blocks)[1:]:
        if np.max(np.abs(coordinates(key.data) -
                         coordinates(body.data.shape_keys.key_blocks[0].data))) < 1e-5:
            raise RuntimeError(f"Empty shape: {key.name}")
    return body


def material(body, texture):
    skin = textured_material("HumanSkinPrototype", texture, roughness=0.58)
    body.data.materials.clear()
    body.data.materials.append(skin)
    for polygon in body.data.polygons:
        polygon.material_index = 0


def save_authoring_source(body, rig, neutral, path):
    helper_mask = body.modifiers.new("Hide helpers", "MASK")
    helper_mask.vertex_group = "body"
    helper_mask.show_in_editmode = True
    activate(body)
    # Keep the original MPFB topology, helper vertices and macro controls.
    rig.location.z = -float(neutral[:, 2].min())
    bpy.ops.wm.save_as_mainfile(filepath=str(path))
    rig.location.z = 0.0
    body.modifiers.remove(helper_mask)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--catalog", type=Path, default=Path(__file__).resolve().parents[2] / "systems/character/anatomy/human_catalog.gd")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    args.output = args.output.resolve()
    args.source = args.source.resolve()
    args.output.mkdir(parents=True, exist_ok=True)
    args.source.parent.mkdir(parents=True, exist_ok=True)
    human_service, target_service, data_root = services()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    body = human_service.create_human(mask_helpers=False, feet_on_ground=False)
    neutral, shapes = collect_shapes(body, human_service, target_service, data_root)
    activate(body)
    rig = human_service.add_builtin_rig(body, RIG)
    if rig is None or not any(b.use_deform for b in rig.data.bones):
        raise RuntimeError("No deformation rig")
    body.name = "HumanBody"
    rig.name = "HumanRig"
    save_authoring_source(body, rig, neutral, args.source.with_name("human_authoring.blend"))
    parts, part_manifest, skin_texture = add_face_parts(human_service, body, rig, neutral, shapes)
    build_runtime_mesh(body, rig, neutral, shapes)
    material(body, skin_texture)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.source))
    activate(body)
    rig.select_set(True)
    for part in parts:
        part.select_set(True)
    glb = args.output / "human_foundation.glb"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB",
                              use_selection=True, export_animations=False,
                              export_morph=True, export_skins=True,
                              export_apply=False)
    body.data.calc_loop_triangles()
    manifest = {
        "schema_version": 2, "mpfb_version": VERSION, "blender_version": bpy.app.version_string,
        "rig": RIG, "bones": len(rig.data.bones), "vertices": len(body.data.vertices),
        "triangles": len(body.data.loop_triangles), "morph_names": list(shapes),
        "parameters": [row["id"] for row in build_catalog()],
        "catalog": build_catalog(),
        "face_parts": part_manifest,
        "skin_texture": SKIN_TEXTURE,
        "glb_sha256": hashlib.sha256(glb.read_bytes()).hexdigest(),
        "asset_license": "CC0-1.0",
        "source": "https://github.com/makehumancommunity/mpfb2",
        "license_reference": "https://static.makehumancommunity.org/about/license.html",
        "extension_archive_sha256": "c075b3e9b94b8e5556a5f03f4653602d02ea306de08126e8f55ed6dee28a2dad",
        "limitations": ["Linear macro endpoints; combined macros and joint adaptation unqualified.",
                        "CC0 diffuse skin; facial parts use head bone, no gaze/jaw animation.",
                        "Clipping across arbitrary combined extremes remains unqualified."],
    }
    (args.output / "human_foundation.json").write_text(json.dumps(manifest, indent=2) + "\n")
    write_runtime_catalog(args.catalog, build_catalog())
    print("Exported", len(shapes), "morphs for", len(manifest["parameters"]), "parameters")


if __name__ == "__main__":
    main()
