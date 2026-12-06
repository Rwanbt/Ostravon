from __future__ import annotations

import json
import math
import struct
from pathlib import Path


CLIPS = (
    "Crawl_Idle_Loop", "Crawl_Fwd_Loop", "Crawl_Enter", "Crawl_Exit",
    "Move_-_vault", "Move_-_climb_up_2_m",
)


def read_source(path: Path) -> tuple[dict, bytes]:
    payload = path.read_bytes()
    magic, version, length, size, chunk = struct.unpack_from("<4sIIII", payload)
    if (magic, version, length, chunk) != (b"glTF", 2, len(payload), 0x4E4F534A):
        raise ValueError(f"Unexpected GLB header in {path.name}")
    return json.loads(payload[20:20 + size]), payload[28 + size:]


def inverse(rotation: tuple) -> tuple:
    x, y, z, w = rotation
    return -x, -y, -z, w


def rotate(rotation: tuple, vector: tuple) -> tuple:
    x, y, z, w = rotation
    a, b, c = vector
    u, v, s = 2 * (y * c - z * b), 2 * (z * a - x * c), 2 * (x * b - y * a)
    return (a + w * u + y * s - z * v,
            b + w * v + z * u - x * s,
            c + w * s + x * v - y * u)


def bind_rotation(matrix: tuple) -> tuple:
    # Column-major inverse binds already give the rows of the physical bind rotation.
    a, b, c, _ = matrix[0:4]
    d, e, f, _ = matrix[4:8]
    g, h, i, _ = matrix[8:12]
    diagonal = (a, e, i)
    trace = sum(diagonal)
    if trace > 0.0:
        twice = 2.0 * math.sqrt(1.0 + trace)
        return (h - f) / twice, (c - g) / twice, (d - b) / twice, twice / 4.0
    axis = max(range(3), key=diagonal.__getitem__)
    j, k = (axis + 1) % 3, (axis + 2) % 3
    rows = ((a, b, c), (d, e, f), (g, h, i))
    twice = 2.0 * math.sqrt(1.0 + diagonal[axis] - diagonal[j] - diagonal[k])
    rotation = [0.0, 0.0, 0.0, (rows[k][j] - rows[j][k]) / twice]
    rotation[axis] = twice / 4.0
    rotation[j] = (rows[axis][j] + rows[j][axis]) / twice
    rotation[k] = (rows[axis][k] + rows[k][axis]) / twice
    return tuple(rotation)


def difference(left: tuple, right: tuple) -> tuple:
    return tuple(a - b for a, b in zip(left, right))


class BindRig:
    def __init__(self, pack, library: int) -> None:
        document, _ = pack.sources[library]
        nodes = document["nodes"]
        skin = document["skins"][0]
        self.ids = {nodes[joint]["name"]: joint for joint in skin["joints"]}
        parent_ids = {child: index for index, node in enumerate(nodes)
                      for child in node.get("children", [])}
        self.parents = {name: nodes[parent_ids[index]]["name"] for name, index in self.ids.items()}
        matrices = pack.rows(library, skin["inverseBindMatrices"])
        for other_skin in document["skins"][1:]:
            if other_skin["joints"] != skin["joints"] or pack.rows(
                    library, other_skin["inverseBindMatrices"]) != matrices:
                raise ValueError("Source meshes disagree on bind poses")
        self.rotations = {}
        self.positions = {}
        for name, matrix in zip(self.ids, matrices, strict=True):
            rotation = bind_rotation(matrix)
            self.rotations[name] = rotation
            self.positions[name] = rotate(rotation, tuple(-value for value in matrix[12:15]))

    def local_position(self, name: str) -> tuple:
        parent = self.parents[name]
        return rotate(inverse(self.rotations[parent]), difference(
            self.positions[name], self.positions[parent]))


def smoothstep(weight: float) -> float:
    return weight * weight * (3.0 - 2.0 * weight)


def local_pelvis(name: str, offset: tuple, start: tuple, end: tuple, phase: float) -> tuple:
    # In glTF scene coordinates the sampled clips move along +Z and climb along +Y.
    x, height, forward = offset
    if name == "Move_-_vault":
        forward = start[2] + (forward - start[2] - (end[2] - start[2]) * phase) * 0.22
        height = start[1] + (height - start[1]) * 0.16
    elif name == "Move_-_climb_up_2_m":
        forward = start[2] + (forward - start[2] - (end[2] - start[2]) * phase) * 0.24
        # The source dips to plant its hands, then rises. Keep that dip and
        # attenuate the positive lift, which the trajectory already supplies.
        lift = height - start[1]
        height = start[1] + min(lift, 0.0) * 0.55 + max(lift, 0.0) * 0.16 * (1.0 - phase)
    elif name == "Crawl_Fwd_Loop":
        x -= (end[0] - start[0]) * phase
        forward -= (end[2] - start[2]) * phase
    return x, height, forward


def retarget(pack, library: int, target: BindRig, math_helpers):
    interpolate, multiply, package, sample = math_helpers
    document, _ = pack.sources[library]
    name = CLIPS[library - 2]
    animation, = document["animations"]
    if animation["name"] != name:
        raise ValueError(f"Expected {name}, got {animation['name']}")
    if any(item.get("interpolation", "LINEAR") != "LINEAR" for item in animation["samplers"]):
        raise ValueError(f"Unsupported interpolation in {name}")
    donor = BindRig(pack, library)
    if set(donor.ids) - set(target.ids) != {"head_leaf"} or not target.ids.keys() <= donor.ids.keys():
        raise ValueError(f"Incompatible joints in {name}")
    if any(donor.parents[bone] != target.parents[bone] for bone in target.ids if bone != "root"):
        raise ValueError(f"Incompatible hierarchy in {name}")
    duration = max(pack.rows(library, sampler["input"])[-1][0] for sampler in animation["samplers"])
    count = round(duration * 30) + 1
    sampled = [sample(pack, library, name, duration * index / (count - 1)) for index in range(count)]
    pelvis_key = (donor.ids["pelvis"], "translation")
    donor_parent = donor.rotations[donor.parents["pelvis"]]
    target_parent = target.rotations[target.parents["pelvis"]]
    donor_pelvis = donor.local_position("pelvis")
    target_pelvis = target.local_position("pelvis")
    offsets = [rotate(donor_parent, difference(pose[pelvis_key], donor_pelvis)) for pose in sampled]
    poses = [{} for _ in sampled]
    for bone, index in target.ids.items():
        if bone == "root":
            continue
        donor_key = (donor.ids[bone], "rotation")
        target_key = (index, "rotation")
        source_rotation = donor.rotations[bone]
        target_rotation = target.rotations[bone]
        source_parent = donor.rotations[donor.parents[bone]]
        target_bone_parent = target.rotations[target.parents[bone]]
        # Transfer animated bind-space orientation into the destination parent.
        parent_change = multiply(inverse(target_bone_parent), source_parent)
        joint_change = multiply(inverse(source_rotation), target_rotation)
        for pose, source in zip(poses, sampled, strict=True):
            pose[target_key] = multiply(multiply(parent_change, source[donor_key]), joint_change)
    for index, (pose, offset) in enumerate(zip(poses, offsets, strict=True)):
        local = local_pelvis(name, offset, offsets[0], offsets[-1], index / (count - 1))
        correction = rotate(inverse(target_parent), local)
        pose[(target.ids["pelvis"], "translation")] = tuple(
            base + delta for base, delta in zip(target_pelvis, correction))
    if name.endswith("_Loop"):
        for key in poses[0]:
            rotation = key[1] == "rotation"
            seam = interpolate(poses[0][key], poses[-1][key], 0.5, rotation)
            for index in range(5):
                weight = smoothstep(index / 4)
                for frame in (index, count - 1 - index):
                    poses[frame][key] = interpolate(seam, poses[frame][key], weight, rotation)
    clip = package(pack, name, duration, poses)
    clip["extras"] = document["asset"]["extras"]
    return clip

