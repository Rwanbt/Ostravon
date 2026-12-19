"""Reproducible Blender CLI asset pipeline for Ostravon Vertical Slice 01.

Reads Poly Haven glTF sources, normalises transforms, measures real dimensions,
decimates meshes while preserving UVs/normals, builds simplified collision
boxes, exports packed GLBs compatible with Godot 4, renders pack previews and
writes a JSON manifest with triangle counts, materials, sizes and hashes.

Usage:
    blender -b --python tools/environment/vs01/blender_pipeline.py -- \
        --plan tools/environment/vs01/pipeline_plan.json [--only pack1,pack2] [--no-preview]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import sys
import time
from pathlib import Path

import bpy
from mathutils import Vector

TEXTURE_SUFFIXES = (".jpg", ".jpeg", ".png", ".exr", ".webp")


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--plan", required=True)
    parser.add_argument("--only", default="")
    parser.add_argument("--no-preview", action="store_true")
    return parser.parse_args(argv)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_source(gltf_path: Path) -> None:
    if not gltf_path.exists():
        raise FileNotFoundError(gltf_path)
    bpy.ops.import_scene.gltf(filepath=str(gltf_path))


def dedupe_materials(keep_materials: dict[str, bpy.types.Material]) -> None:
    for material in list(bpy.data.materials):
        if material.name in keep_materials:
            continue
        base = material.name.split(".")[0]
        existing = keep_materials.get(base)
        if existing is None:
            keep_materials[base] = material
            continue
        for obj in bpy.data.objects:
            if obj.type != "MESH" or obj.data is None:
                continue
            for slot in obj.material_slots:
                if slot.material == material:
                    slot.material = existing


def take_object(source_object: str, new_objects: list[bpy.types.Object]) -> bpy.types.Object:
    obj = next((o for o in new_objects if o.name == source_object), None)
    if obj is None or obj.type != "MESH":
        available = [o.name for o in new_objects if o.type == "MESH"]
        raise RuntimeError(f"source object {source_object!r} not found; available={available[:20]}")
    # Detach from the glTF hierarchy and drop only the variant layout translation.
    # The mesh keeps its authored local origin (trunk base / plant centre).
    obj.parent = None
    obj.location = (0.0, 0.0, 0.0)
    for other in new_objects:
        if other != obj:
            bpy.data.objects.remove(other, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return obj


def triangle_count(obj: bpy.types.Object) -> int:
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def world_bounds(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    corners = [obj.matrix_world @ Vector(corner) for corner in obj.bound_box]
    minimum = Vector((min(v.x for v in corners), min(v.y for v in corners), min(v.z for v in corners)))
    maximum = Vector((max(v.x for v in corners), max(v.y for v in corners), max(v.z for v in corners)))
    return minimum, maximum


def decimate(obj: bpy.types.Object, max_tris: int) -> tuple[int, int]:
    before = triangle_count(obj)
    if max_tris <= 0 or before <= max_tris:
        return before, before
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    modifier = obj.modifiers.new(name="VS01_Decimate", type="DECIMATE")
    modifier.decimate_type = "COLLAPSE"
    modifier.ratio = max(0.0001, float(max_tris) / float(before))
    modifier.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    return before, triangle_count(obj)


def split_materials_into_primitives(obj: bpy.types.Object) -> None:
    """glTF meshes may hold several materials per primitive; keep them as slots."""
    if not obj.data.materials:
        raise RuntimeError(f"{obj.name} has no material after import")


def ensure_ground_origin(obj: bpy.types.Object) -> Vector:
    minimum, _maximum = world_bounds(obj)
    return minimum


def add_collision_box(name: str, size: list[float], center: list[float],
                      collection: bpy.types.Collection) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    sx, sy, sz = (float(v) * 0.5 for v in size)
    cx, cy, cz = (float(v) for v in center)
    verts = [(-sx + cx, -sy + cy, -sz + cz), (sx + cx, -sy + cy, -sz + cz),
             (sx + cx, sy + cy, -sz + cz), (-sx + cx, sy + cy, -sz + cz),
             (-sx + cx, -sy + cy, sz + cz), (sx + cx, -sy + cy, sz + cz),
             (sx + cx, sy + cy, sz + cz), (-sx + cx, sy + cy, sz + cz)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj.display_type = "WIRE"
    return obj


def export_selected(path: Path, objects: list[bpy.types.Object]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_animations=False,
        export_skins=False,
        export_morph=False,
        export_cameras=False,
        export_lights=False,
        export_extras=True,
        export_image_format="AUTO",
    )


def render_preview(pack_dir: Path, objects: list[bpy.types.Object], bounds: dict) -> str:
    """Render a simple three-quarter preview for human inspection."""
    scene = bpy.context.scene
    scene.render.resolution_x = 640
    scene.render.resolution_y = 420
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    engine = "BLENDER_EEVEE_NEXT"
    try:
        scene.render.engine = engine
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in {
            item.identifier for item in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items
        } else "BLENDER_WORKBENCH"
    scene.render.filepath = str(pack_dir / "preview.png")

    world = bpy.data.worlds.new("PreviewWorld")
    scene.world = world
    world.use_nodes = True
    background = world.node_tree.nodes.get("Background")
    if background:
        background.inputs["Color"].default_value = (0.11, 0.13, 0.15, 1.0)
        background.inputs["Strength"].default_value = 0.7

    center = Vector(bounds["center"])
    extent = max(2.0, float(bounds["extent"]))
    bpy.ops.mesh.primitive_plane_add(size=extent * 5.0, location=(center.x, center.y, bounds["min_z"]))
    ground = bpy.context.active_object
    ground_mat = bpy.data.materials.new("PreviewGround")
    ground_mat.diffuse_color = (0.18, 0.2, 0.18, 1.0)
    ground.data.materials.append(ground_mat)

    bpy.ops.object.light_add(type="SUN", location=(center.x + extent, center.y - extent, center.z + extent * 2))
    sun = bpy.context.active_object
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))

    bpy.ops.object.camera_add()
    camera = bpy.context.active_object
    camera.data.lens = 50
    direction = Vector((1.0, -1.25, 0.62)).normalized()
    camera.location = center + direction * extent * 2.25
    camera.rotation_euler = (center - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    bpy.ops.render.render(write_still=True)
    for obj in [ground, sun, camera]:
        bpy.data.objects.remove(obj, do_unlink=True)
    return "preview.png"


def build_pack(pack: dict, plan: dict, preview: bool) -> list[dict]:
    sources_root = Path(plan["sources_root"])
    runtime_root = Path(plan["runtime_root"])
    pack_name = pack["name"]
    pack_dir = runtime_root / pack["category"] / pack_name
    pack_dir.mkdir(parents=True, exist_ok=True)
    started = time.time()
    reset_scene()
    keep_materials: dict[str, bpy.types.Material] = {}
    output_objects: list[bpy.types.Object] = []
    records: list[dict] = []
    texture_files: dict[str, str] = {}

    for spec in pack["outputs"]:
        source = spec.get("source", pack["sources"][0])
        gltf = sources_root / "models" / source / f"{source}_2k.gltf"
        # Import next to finished outputs, then remove only this import's helpers.
        before_objects = set(bpy.data.objects)
        import_source(gltf)
        new_objects = [o for o in bpy.data.objects if o not in before_objects]
        dedupe_materials(keep_materials)
        obj = take_object(spec["source_object"], new_objects)
        split_materials_into_primitives(obj)
        if spec.get("smooth_normals", True):
            for polygon in obj.data.polygons:
                polygon.use_smooth = True
        source_tris = triangle_count(obj)
        before, after = decimate(obj, int(spec.get("max_tris", 0)))
        obj.name = spec["mesh"]
        obj.data.name = spec["mesh"]
        minimum, maximum = world_bounds(obj)
        dims = maximum - minimum
        materials = []
        for material in obj.data.materials:
            if material and material.name not in materials:
                materials.append(material.name)
        images = []
        for image in bpy.data.images:
            if image.source == "FILE" and image.size[0] > 0 and image.size[1] > 0:
                entry = {"name": image.name, "size": [int(image.size[0]), int(image.size[1])]}
                if entry not in images:
                    images.append(entry)
        package = {"name": pack_name, "source": source, "source_gltf": f"models/{source}/{gltf.name}",
                   "source_object": spec["source_object"], "mesh": spec["mesh"],
                   "source_triangles": source_tris, "triangles_before_target": before,
                   "triangles": after, "target_triangles": spec.get("max_tris", 0),
                   "lod": int(spec.get("lod", 0)), "materials": materials, "textures": images,
                   "dimensions_blender_xyz_m": [round(v, 4) for v in dims],
                   "bounds_min": [round(v, 4) for v in minimum], "bounds_max": [round(v, 4) for v in maximum],
                   "origin": "ground_pivot_center_xz" if spec.get("origin", "ground") == "ground" else spec.get("origin")}
        # Re-apply ground pivot if the source origin is not on the ground.
        if spec.get("ground_pivot", True) and abs(minimum.z) > 0.015:
            obj.location.z -= minimum.z
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
            minimum, maximum = world_bounds(obj)
            dims = maximum - minimum
            package["dimensions_blender_xyz_m"] = [round(v, 4) for v in dims]
            package["bounds_min"] = [round(v, 4) for v in minimum]
            package["bounds_max"] = [round(v, 4) for v in maximum]
        package["collision_box_m"] = spec.get("collision_box")
        package["collision_center_m"] = spec.get("collision_center")
        if spec.get("collision_box") is None and spec.get("auto_collision_box"):
            package["collision_box_m"] = [round(dims.x, 4), round(dims.y, 4), round(dims.z, 4)]
            package["collision_center_m"] = [round((minimum.x + maximum.x) * 0.5, 4),
                                             round((minimum.y + maximum.y) * 0.5, 4),
                                             round((minimum.z + maximum.z) * 0.5, 4)]
        records.append(package)
        output_objects.append(obj)

    glb_path = pack_dir / f"{pack_name}.glb"
    export_selected(glb_path, output_objects)
    col_objects = []
    col_collection = bpy.context.scene.collection
    for record in records:
        if record.get("collision_box_m"):
            col_obj = add_collision_box("col_" + record["mesh"], record["collision_box_m"],
                                        record["collision_center_m"] or [0.0, 0.0, 0.0], col_collection)
            col_objects.append(col_obj)
    collision_file = None
    if col_objects:
        collision_file = pack_dir / f"{pack_name}_collision.glb"
        export_selected(collision_file, col_objects)
        for obj in col_objects:
            bpy.data.objects.remove(obj, do_unlink=True)

    overall_min = Vector((min(r["bounds_min"][i] for r in records) for i in range(3)))
    overall_max = Vector((max(r["bounds_max"][i] for r in records) for i in range(3)))
    preview_file = None
    if preview and output_objects:
        try:
            bounds = {"min_z": overall_min.z, "center": (overall_min + overall_max) * 0.5,
                      "extent": max((overall_max - overall_min).length, 0.5)}
            preview_file = render_preview(pack_dir, output_objects, bounds)
        except Exception as error:  # preview is evidence, not a blocker for the runtime pack
            print(f"PREVIEW_WARN {pack_name}: {error}", flush=True)

    for record in records:
        record["pack_glb"] = (pack_dir / f"{pack_name}.glb").relative_to(runtime_root.parent).as_posix() \
            if runtime_root.parent in pack_dir.parents else str(glb_path)
        record["pack_glb_bytes"] = glb_path.stat().st_size
        record["pack_glb_sha256"] = sha256_file(glb_path)
        record["collision_glb"] = str(collision_file) if collision_file else None
        record["preview"] = str(pack_dir / preview_file) if preview_file else None
    print(f"PACK {pack_name} outputs={len(records)} glb_mb={glb_path.stat().st_size / 1024**2:.2f} "
          f"seconds={time.time() - started:.1f}", flush=True)
    return records


def resolve_library_path(value: str) -> Path:
    """Resolve `@library/...` roots beside the repository's sibling asset library."""
    if value.startswith("@library/"):
        repo_root = Path(__file__).resolve().parents[3]
        return (repo_root.parent.parent / "Assets-Ostravon" / "VS01" / value[len("@library/"):]).resolve()
    return Path(value)


def main() -> int:
    args = parse_args()
    plan = json.loads(Path(args.plan).read_text(encoding="utf-8"))
    plan["sources_root"] = str(resolve_library_path(plan["sources_root"]))
    plan["runtime_root"] = str(resolve_library_path(plan["runtime_root"]))
    only = {name.strip() for name in args.only.split(",") if name.strip()}
    runtime_root = Path(plan["runtime_root"])
    manifest_path = runtime_root / "vs01_pipeline_manifest.json"
    manifest = {"generated_by": "tools/environment/vs01/blender_pipeline.py", "blender": bpy.app.version_string,
                "packs": {}, "meshes": []}
    if manifest_path.exists():
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        manifest["blender"] = bpy.app.version_string
    for pack in plan["packs"]:
        if only and pack["name"] not in only:
            continue
        records = build_pack(pack, plan, not args.no_preview)
        manifest["packs"][pack["name"]] = {
            "category": pack["category"], "sources": pack["sources"],
            "glb": str(runtime_root / pack["category"] / pack["name"] / f"{pack['name']}.glb"),
            "meshes": [r["mesh"] for r in records],
        }
        manifest["meshes"] = [m for m in manifest["meshes"] if m.get("pack") != pack["name"]] + records
        manifest_path.parent.mkdir(parents=True, exist_ok=True)
        manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print("PIPELINE_OK", manifest_path, flush=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print("PIPELINE_FAILED", repr(exc), flush=True)
        import traceback
        traceback.print_exc()
        sys.exit(1)
