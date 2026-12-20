"""Independent GLB inspector for the OST-TECH-02 pilots (stdlib only).

Reads the GLB 2.0 JSON chunk and binary chunk directly, without Blender or
Godot, and reports meshes, triangles, materials, images, nodes and anchors.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import struct
from pathlib import Path


def load_glb(path: Path) -> tuple[dict, bytes]:
    data = path.read_bytes()
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2 or length != len(data):
        raise ValueError("Not a valid GLB 2.0 file: %s" % path)
    offset = 12
    document = None
    binary = b""
    while offset < length:
        chunk_length, chunk_type = struct.unpack_from("<I4s", data, offset)
        offset += 8
        chunk = data[offset:offset + chunk_length]
        offset += chunk_length
        if chunk_type == b"JSON":
            document = json.loads(chunk.decode("utf-8"))
        elif chunk_type == b"BIN\x00":
            binary = chunk
    if document is None:
        raise ValueError("Missing JSON chunk")
    return document, binary


def inspect(path: Path) -> dict:
    document, binary = load_glb(path)
    accessors = document.get("accessors", [])
    meshes = []
    triangles = 0
    primitive_count = 0
    for mesh in document.get("meshes", []):
        mesh_primitives = []
        for primitive in mesh.get("primitives", []):
            primitive_count += 1
            if primitive.get("mode", 4) != 4:
                raise ValueError("Non-triangle primitive is not supported by this inspector")
            if "indices" in primitive:
                count = accessors[primitive["indices"]]["count"]
            else:
                count = accessors[primitive["attributes"]["POSITION"]]["count"]
            tris = count // 3
            triangles += tris
            mesh_primitives.append({
                "material": document.get("materials", [{}])[primitive.get("material", 0)].get("name", ""),
                "triangles": tris,
                "attributes": sorted(primitive.get("attributes", {}).keys()),
            })
        meshes.append({"name": mesh.get("name", ""), "primitives": mesh_primitives})
    view_sizes = [view.get("byteLength", 0) for view in document.get("bufferViews", [])]
    images = []
    for image in document.get("images", []):
        size = view_sizes[image["bufferView"]] if "bufferView" in image else 0
        images.append({"name": image.get("name", ""), "mimeType": image.get("mimeType", ""), "bytes": size})
    materials = []
    for material in document.get("materials", []):
        pbr = material.get("pbrMetallicRoughness", {})
        materials.append({
            "name": material.get("name", ""),
            "baseColorTexture": "baseColorTexture" in pbr,
            "metallicRoughnessTexture": "metallicRoughnessTexture" in pbr,
            "normalTexture": "normalTexture" in material,
            "occlusionTexture": "occlusionTexture" in material,
            "metallicFactor": pbr.get("metallicFactor", 1.0),
            "roughnessFactor": pbr.get("roughnessFactor", 1.0),
            "doubleSided": material.get("doubleSided", False),
        })
    nodes = []
    anchor_nodes = {}
    for node in document.get("nodes", []):
        name = node.get("name", "")
        entry = {"name": name, "mesh": node.get("mesh"), "translation": node.get("translation", [0.0, 0.0, 0.0])}
        nodes.append(entry)
        if name.startswith("anchor_"):
            anchor_nodes[name[len("anchor_"):]] = [round(float(v), 6) for v in node.get("translation", [0.0, 0.0, 0.0])]
    roots = []
    child_indices = set()
    for node in document.get("nodes", []):
        child_indices.update(node.get("children", []))
    for index, node in enumerate(document.get("nodes", [])):
        if index not in child_indices:
            roots.append(node.get("name", ""))
    texture_count = len(document.get("textures", []))
    return {
        "file": str(path),
        "bytes": path.stat().st_size,
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "generator": document.get("asset", {}).get("generator", ""),
        "gltf_version": document.get("asset", {}).get("version", ""),
        "scene_roots": roots,
        "mesh_count": len(meshes),
        "primitive_count": primitive_count,
        "triangles": triangles,
        "material_count": len(materials),
        "materials": materials,
        "image_count": len(images),
        "image_total_bytes": sum(image["bytes"] for image in images),
        "images": sorted(images, key=lambda item: item["name"]),
        "texture_count": texture_count,
        "node_count": len(nodes),
        "anchor_count": len(anchor_nodes),
        "anchors": anchor_nodes,
        "meshes": meshes,
        "extensions_used": document.get("extensionsUsed", []),
        "extensions_required": document.get("extensionsRequired", []),
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("glb", type=Path)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--summary", action="store_true")
    args = parser.parse_args()
    report = inspect(args.glb.resolve())
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    if args.summary:
        print(json.dumps({key: report[key] for key in ("bytes", "sha256", "mesh_count", "triangles",
                                                       "material_count", "image_count", "image_total_bytes",
                                                       "texture_count", "anchor_count")}, indent=2))
        print("images:", [image["name"] for image in report["images"]])
    else:
        print(json.dumps(report, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
