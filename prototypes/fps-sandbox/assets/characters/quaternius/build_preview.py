"""Build the in-place Ostravon preview GLB from the original Quaternius ZIPs."""
from __future__ import annotations

import argparse
import bisect
import copy
import json
import math
import struct
import zipfile
from pathlib import Path

import retarget_kinemiq
from fps_chest import torso_primitive
from animation_contacts import ContactMesh, bake_contacts


LIBRARIES = (
    ("Universal Animation Library[Standard].zip", "UAL1_Standard.glb", (
        "Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop",
        "Crouch_Idle_Loop", "Crouch_Fwd_Loop", "Jump_Start", "Jump_Loop", "Jump_Land",
        "Pistol_Idle_Loop", "Pistol_Aim_Neutral", "Pistol_Shoot", "Pistol_Reload",
    )),
    ("Universal Animation Library 2[Standard].zip", "UAL2_Standard.glb", (
        "Slide_Start", "Slide_Loop", "Slide_Exit", "ClimbUp_1m",
        "NinjaJump_Start", "NinjaJump_Idle_Loop", "NinjaJump_Land",
    )),
)
LOWER_BODY_CUT = 1.29
ACCESSOR_WIDTH = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read_glb(archive: Path, filename: str) -> tuple[dict, bytes]:
    with zipfile.ZipFile(archive) as source:
        entry, = [name for name in source.namelist() if name.endswith("/" + filename)]
        data = source.read(entry)
    magic, version, length, json_size, json_type = struct.unpack_from("<4sIIII", data)
    if (magic, version, length, json_type) != (b"glTF", 2, len(data), 0x4E4F534A):
        raise ValueError(f"Unexpected GLB header in {filename}")
    return json.loads(data[20:20 + json_size]), data[28 + json_size:]


def rig_signature(document: dict) -> list:
    nodes = document["nodes"]
    return [
        (index, nodes[index])
        for index in document["skins"][0]["joints"]
    ]


class PackedViews:
    def __init__(self, sources: list[tuple[dict, bytes]]) -> None:
        self.sources = sources
        self.binary = bytearray()
        self.views = []
        self.accessors = []
        self.view_ids = {}
        self.accessor_ids = {}

    def add_view(self, payload: bytes, metadata: dict) -> int:
        self.binary.extend(bytes(-len(self.binary) % 4))
        index = len(self.views)
        self.views.append({
            **metadata, "buffer": 0, "byteOffset": len(self.binary), "byteLength": len(payload),
        })
        self.binary.extend(payload)
        return index

    def accessor(self, library: int, index: int) -> int:
        key = (library, index)
        if key in self.accessor_ids:
            return self.accessor_ids[key]
        source, payload = self.sources[library]
        accessor = source["accessors"][index].copy()
        view_index = accessor["bufferView"]
        view_key = (library, view_index)
        if view_key not in self.view_ids:
            view = source["bufferViews"][view_index]
            start = view.get("byteOffset", 0)
            end = start + view["byteLength"]
            metadata = {k: v for k, v in view.items() if k in {"target", "byteStride"}}
            self.view_ids[view_key] = self.add_view(payload[start:end], metadata)
        accessor["bufferView"] = self.view_ids[view_key]
        result = len(self.accessors)
        self.accessors.append(accessor)
        self.accessor_ids[key] = result
        return result

    def flat_accessor(self, data: bytes, shape: str, component: int, count: int,
                      metadata: dict | None = None) -> int:
        index = len(self.accessors)
        view = self.add_view(data, {})
        self.accessors.append({
            **(metadata or {}), "bufferView": view, "componentType": component,
            "count": count, "type": shape,
        })
        return index

    def rows(self, library: int, index: int) -> list[tuple]:
        source, payload = self.sources[library]
        accessor = source["accessors"][index]
        view = source["bufferViews"][accessor["bufferView"]]
        component = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}[accessor["componentType"]]
        unpack = struct.Struct("<" + component * ACCESSOR_WIDTH[accessor["type"]])
        stride = view.get("byteStride", unpack.size)
        offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        rows = [unpack.unpack_from(payload, offset + row * stride) for row in range(accessor["count"])]
        if accessor.get("normalized"):
            maximum = {5121: 255, 5123: 65535}[accessor["componentType"]]
            return [tuple(value / maximum for value in row) for row in rows]
        return rows


def lower_body_indices(positions: list[tuple], indices: list[int]) -> list[int]:
    """Keep complete mannequin pieces below the upper torso."""
    parents = list(range(len(positions)))
    coincident = {}

    def root(index: int) -> int:
        while index != parents[index]:
            parents[index] = parents[parents[index]]
            index = parents[index]
        return index

    def join(left: int, right: int) -> None:
        parents[root(left)] = root(right)

    # UV and normal seams split indices within a piece.
    for index, position in enumerate(positions):
        key = tuple(round(axis, 5) for axis in position)
        join(index, coincident.setdefault(key, index))
    for offset in range(0, len(indices), 3):
        first, second, third = indices[offset:offset + 3]
        join(first, second)
        join(first, third)

    highest = {}
    for index in indices:
        component = root(index)
        height = positions[index][1]
        highest[component] = max(height, highest.get(component, height))
    return [index for index in indices if highest[root(index)] <= LOWER_BODY_CUT]


def arms_indices(pack: PackedViews, attributes: dict, indices: list[int]) -> list[int]:
    document, _ = pack.sources[0]
    nodes = document["nodes"]
    joints = document["skins"][0]["joints"]
    stems = ("upperarm", "lowerarm", "hand", "index", "middle", "ring", "pinky", "thumb")
    supported = {index for index, joint in enumerate(joints)
                 if nodes[joint]["name"].startswith(stems)}
    joint_rows = pack.rows(0, attributes["JOINTS_0"])
    weights = pack.rows(0, attributes["WEIGHTS_0"])
    belongs = [sum(weight for joint, weight in zip(row, blend, strict=True)
                   if joint in supported) >= 0.72 for row, blend in zip(joint_rows, weights, strict=True)]
    kept = []
    for offset in range(0, len(indices), 3):
        triangle = indices[offset:offset + 3]
        if all(belongs[vertex] for vertex in triangle):
            kept.extend(triangle)
    if not kept:
        raise ValueError("First-person arm mesh is empty")
    return kept


def copy_mesh(pack: PackedViews, original: dict, subset: str = "") -> dict:
    mesh = copy.deepcopy(original)
    if subset:
        mesh["name"] = subset
    for primitive in mesh["primitives"]:
        attributes = primitive["attributes"]
        source_indices = primitive["indices"]
        if subset:
            indices = [row[0] for row in pack.rows(0, source_indices)]
            if subset == "LowerBody":
                kept = lower_body_indices(pack.rows(0, attributes["POSITION"]), indices)
                if not kept:
                    raise ValueError("Body-only mesh would be empty")
            else:
                kept = arms_indices(pack, attributes, indices)
            data = struct.pack("<" + "I" * len(kept), *kept)
            primitive["indices"] = pack.flat_accessor(data, "SCALAR", 5125, len(kept))
        else:
            primitive["indices"] = pack.accessor(0, source_indices)
        primitive["attributes"] = {name: pack.accessor(0, value) for name, value in attributes.items()}
    return mesh


def copy_animation(pack: PackedViews, library: int, original: dict) -> dict:
    source, _ = pack.sources[library]
    animation = {"name": original["name"], "channels": [], "samplers": []}
    for original_channel in original["channels"]:
        target = original_channel["target"]
        bone = source["nodes"][target["node"]]["name"]
        if bone == "root":
            continue
        sampler = original["samplers"][original_channel["sampler"]].copy()
        if original["name"] == "ClimbUp_1m" and bone == "pelvis" and target["path"] == "translation":
            source_rows = pack.rows(library, sampler["output"])
            base_height = source_rows[0][2]
            # Godot already lifts the player. Keep only the local pelvis articulation.
            pelvis = [value for x, y, z in source_rows for value in (x, y, base_height + (z - base_height) * 0.32)]
            sampler["output"] = pack.flat_accessor(
                struct.pack("<" + "f" * len(pelvis), *pelvis), "VEC3", 5126, len(source_rows),
            )
        else:
            sampler["output"] = pack.accessor(library, sampler["output"])
        sampler["input"] = pack.accessor(library, sampler["input"])
        animation["channels"].append({"target": target, "sampler": len(animation["samplers"])})
        animation["samplers"].append(sampler)
    return animation


def normalized_rotation(values: tuple) -> tuple:
    length = math.sqrt(sum(value * value for value in values))
    return tuple(value / length for value in values)


def interpolate(left: tuple, right: tuple, weight: float, rotation: bool) -> tuple:
    if rotation and sum(a * b for a, b in zip(left, right)) < 0:
        right = tuple(-value for value in right)
    values = tuple(a + (b - a) * weight for a, b in zip(left, right))
    return normalized_rotation(values) if rotation else values


def multiply_rotations(left: tuple, right: tuple) -> tuple:
    ax, ay, az, aw = left
    bx, by, bz, bw = right
    return normalized_rotation((
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    ))


def sample_pose(pack: PackedViews, library: int, name: str, time: float) -> dict:
    source, _ = pack.sources[library]
    animation = next(item for item in source["animations"] if item["name"] == name)
    pose = {}
    for channel in animation["channels"]:
        target = channel["target"]
        bone = source["nodes"][target["node"]]["name"]
        if bone == "root":
            continue
        sampler = animation["samplers"][channel["sampler"]]
        times = [item[0] for item in pack.rows(library, sampler["input"])]
        values = pack.rows(library, sampler["output"])
        at = bisect.bisect_right(times, time)
        if at == 0:
            value = values[0]
        elif at == len(times):
            value = values[-1]
        else:
            ratio = (time - times[at - 1]) / (times[at] - times[at - 1])
            value = interpolate(values[at - 1], values[at], ratio, target["path"] == "rotation")
        pose[(target["node"], target["path"])] = value
    return pose


def blend_pose(first: dict, second: dict, weight: float) -> dict:
    return {key: interpolate(value, second[key], weight, key[1] == "rotation")
            for key, value in first.items()}


def package_pose_clip(pack: PackedViews, name: str, duration: float, poses: list[dict]) -> dict:
    animation = {"name": name, "channels": [], "samplers": []}
    count = len(poses)
    times = [duration * index / (count - 1) for index in range(count)]
    time_id = pack.flat_accessor(struct.pack("<" + "f" * count, *times),
                                 "SCALAR", 5126, count, {"min": [0.0], "max": [duration]})
    for node, path in poses[0]:
        key = (node, path)
        values = tuple(value for pose in poses for value in pose[key])
        shape = "VEC4" if path == "rotation" else "VEC3"
        output = pack.flat_accessor(struct.pack("<" + "f" * len(values), *values),
                                    shape, 5126, count)
        animation["channels"].append({
            "target": {"node": node, "path": path}, "sampler": len(animation["samplers"]),
        })
        animation["samplers"].append({"input": time_id, "output": output, "interpolation": "LINEAR"})
    return animation


def derived_clips(pack: PackedViews) -> list:
    apex = sample_pose(pack, 0, "Jump_Loop", 0.0)
    preimpact = sample_pose(pack, 0, "Jump_Land", 0.0)
    weights = [index / 12 for index in range(13)]
    takeoff = [sample_pose(pack, 0, "Jump_Start", 0.067 + 0.22 * weight) for weight in weights]
    fall = [blend_pose(apex, preimpact, 0.18 + 0.72 * weight) for weight in weights]
    light_landing = [
        blend_pose(sample_pose(pack, 0, "Idle_Loop", 0.0),
                   sample_pose(pack, 0, "Jump_Land", weight * 0.8), 0.32 * (1.0 - weight * 0.25))
        for weight in weights
    ]
    ninja_fall = [sample_pose(pack, 1, "NinjaJump_Land", 0.215 * weight) for weight in weights]
    return [
        package_pose_clip(pack, "NinjaJump_Fall_Derived", 0.36, ninja_fall),
        package_pose_clip(pack, "Jump_Takeoff_Trim", 0.18, takeoff),
        package_pose_clip(pack, "Jump_Fall_Derived", 0.38, fall),
        package_pose_clip(pack, "Land_Soft_Derived", 0.25, light_landing),
    ]


def build(archives: Path, output: Path) -> None:
    sources = [read_glb(archives / filename, glb) for filename, glb, _ in LIBRARIES]
    base = sources[0][0]
    other = sources[1][0]
    if rig_signature(base) != rig_signature(other):
        raise ValueError("The mannequin skeletons differ; retargeting is required.")
    if base.get("images") or base.get("textures"):
        raise ValueError("This preview packer expects the untextured UAL mannequin.")
    sources.extend(retarget_kinemiq.read_source(archives / "KinemIQ" / (name + ".glb"))
                   for name in retarget_kinemiq.CLIPS)
    pack = PackedViews(sources)
    document = copy.deepcopy({k: base[k] for k in ("asset", "scene", "scenes", "nodes", "skins", "materials")})
    document["asset"]["generator"] = "Ostravon preview asset subset"
    original_mesh, = base["meshes"]
    document["meshes"] = [copy_mesh(pack, original_mesh), copy_mesh(pack, original_mesh, "LowerBody"),
                          copy_mesh(pack, original_mesh, "GunArms"),
                          {"name": "FpsChest", "primitives": [torso_primitive(pack, original_mesh["primitives"][0])]}]
    mesh_idx, = [index for index, node in enumerate(base["nodes"]) if "mesh" in node]
    donor = document["nodes"][mesh_idx]
    parent, = [node for node in document["nodes"] if mesh_idx in node.get("children", [])]
    parent["children"].append(len(document["nodes"]))
    document["nodes"].append({**donor, "name": "LowerBody", "mesh": 1})
    parent["children"].append(len(document["nodes"]))
    document["nodes"].append({**donor, "name": "GunArms", "mesh": 2})
    parent["children"].append(len(document["nodes"]))
    document["nodes"].append({**donor, "name": "FpsChest", "mesh": 3})
    for skin in document["skins"]:
        skin["inverseBindMatrices"] = pack.accessor(0, skin["inverseBindMatrices"])
    document["animations"] = []
    for library, (_, _, clips) in enumerate(LIBRARIES):
        animations = {item["name"]: item for item in sources[library][0]["animations"]}
        document["animations"].extend(copy_animation(pack, library, animations[name]) for name in clips)
    document["animations"].extend(derived_clips(pack))
    target = retarget_kinemiq.BindRig(pack, 0)
    helpers = (interpolate, multiply_rotations, package_pose_clip, sample_pose)
    document["animations"].extend(
        retarget_kinemiq.retarget(pack, library, target, helpers)
        for library in range(len(LIBRARIES), len(sources))
    )
    document["asset"].setdefault("extras", {})["kinemiqSourceCredits"] = {
        source["animations"][0]["name"]: source["asset"]["copyright"]
        for source, _ in sources[len(LIBRARIES):]
    }
    document["bufferViews"] = pack.views
    document["accessors"] = pack.accessors
    preview = PackedViews([(document, pack.binary)])
    bake_contacts(pack, preview, document, ContactMesh(pack, target),
                  interpolate, multiply_rotations)
    document["buffers"] = [{"byteLength": len(pack.binary)}]

    metadata = json.dumps(document, separators=(",", ":"), ensure_ascii=True).encode("ascii")
    metadata += b" " * (-len(metadata) % 4)
    pack.binary.extend(bytes(-len(pack.binary) % 4))
    total_size = 28 + len(metadata) + len(pack.binary)
    output.write_bytes(
        struct.pack("<4sIIII", b"glTF", 2, total_size, len(metadata), 0x4E4F534A)
        + metadata + struct.pack("<II", len(pack.binary), 0x004E4942) + pack.binary
    )
    print(f"{output.name}: {total_size:,} bytes, {len(document['animations'])} clips")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archives", type=Path)
    cli.add_argument("output", type=Path)
    options = cli.parse_args()
    build(options.archives, options.output)
