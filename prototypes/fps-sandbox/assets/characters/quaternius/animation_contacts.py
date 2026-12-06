"""Bake visual pelvis corrections from the skinned preview mesh."""
from __future__ import annotations

import bisect
import struct

from retarget_kinemiq import inverse, rotate

FLOOR_CLIPS = {
    "Crawl_Idle_Loop", "Crawl_Fwd_Loop", "Crawl_Enter", "Crawl_Exit",
    "Slide_Start", "Slide_Loop", "Slide_Exit", "Jump_Land", "Land_Soft_Derived", "NinjaJump_Land",
}
JUMP_CLIPS = {"Jump_Takeoff_Trim", "NinjaJump_Start", "NinjaJump_Idle_Loop",
              "NinjaJump_Fall_Derived", "NinjaJump_Land"}
CONTACT_BONES = ("foot", "ball", "toe", "hand", "lowerarm", "calf", "pelvis", "thigh", "spine")
HEIGHT_SAMPLES = 65


class ContactMesh:
    def __init__(self, pack, rig) -> None:
        self.rig = rig
        document = pack.sources[0][0]
        self.nodes = document["nodes"]
        self.joints = document["skins"][0]["joints"]
        self.parents = {child: index for index, node in enumerate(self.nodes)
                        for child in node.get("children", [])}
        self.vertices = set()
        for primitive in document["meshes"][0]["primitives"]:
            attributes = primitive["attributes"]
            source = [pack.rows(0, attributes[key]) for key in ("POSITION", "JOINTS_0", "WEIGHTS_0")]
            for position, joints, weights in zip(*source, strict=True):
                influences = []
                for joint, weight in zip(joints, weights, strict=True):
                    if weight < 1e-6:
                        continue
                    ref = self.joints[joint]
                    bone = self.nodes[ref]["name"]
                    local = rotate(inverse(rig.rotations[bone]), tuple(
                        a - b for a, b in zip(position, rig.positions[bone], strict=True)))
                    influences.append((ref, weight, local))
                support = any(weight >= 0.25 and self.nodes[ref]["name"].lower().startswith(CONTACT_BONES)
                              for ref, weight, _ in influences)
                self.vertices.add((tuple(influences), support))

    def heights(self, pose, multiply) -> tuple[float, float]:
        centers = {}
        rotations = {}

        def update(joint):
            if joint in rotations:
                return
            node = self.nodes[joint]
            local_position = pose.get((joint, "translation"), node.get("translation", (0.0, 0.0, 0.0)))
            local_rotation = pose.get((joint, "rotation"), node.get("rotation", (0.0, 0.0, 0.0, 1.0)))
            parent = self.parents.get(joint)
            if parent is None:
                rotations[joint], centers[joint] = local_rotation, local_position
                return
            update(parent)
            rotations[joint] = multiply(rotations[parent], local_rotation)
            centers[joint] = tuple(a + b for a, b in zip(
                centers[parent], rotate(rotations[parent], local_position), strict=True))

        for joint in self.joints:
            update(joint)
        # Only the vertical row of each animated bone matrix is needed.
        vertical = {joint: (
            centers[joint][1], *(rotate(rotations[joint], axis)[1] for axis in (
                (1, 0, 0), (0, 1, 0), (0, 0, 1)))) for joint in self.joints}
        lowest = support_lowest = float("inf")
        for influences, support in self.vertices:
            height = 0.0
            for joint, weight, (x, y, z) in influences:
                offset, vx, vy, vz = vertical[joint]
                height += weight * (offset + vx * x + vy * y + vz * z)
            lowest = min(height, lowest)
            if support:
                support_lowest = min(height, support_lowest)
        return lowest, support_lowest


def sample_tracks(tracks, time, interpolate):
    pose = {}
    for key, (times, values) in tracks.items():
        index = bisect.bisect_right(times, time)
        if index == 0:
            pose[key] = values[0]
        elif index == len(times):
            pose[key] = values[-1]
        else:
            weight = (time - times[index - 1]) / (times[index] - times[index - 1])
            pose[key] = interpolate(values[index - 1], values[index], weight, key[1] == "rotation")
    return pose


def correction_curve(name, heights):
    if name in JUMP_CLIPS:
        need = []
        last = len(heights) - 1
        for index, (lowest, support) in enumerate(heights):
            phase = index / last
            match name:
                case "NinjaJump_Start" | "Jump_Takeoff_Trim":
                    # Preserve some tuck as the character leaves the floor.
                    clearance = 0.025 + 0.14 * phase
                    floor = -0.015 - 0.065 * phase
                case "NinjaJump_Idle_Loop":
                    clearance, floor = 0.17, -0.015
                case "NinjaJump_Fall_Derived":
                    clearance, floor = 0.17 * (1.0 - phase), -0.015
                case _:
                    clearance, floor = 0.04, -0.005
            need.append(max(0.0, floor - lowest) - max(0.0, support - clearance))
    else:
        need = [max(0.0, -support + 0.005, -lowest - 0.004) for lowest, support in heights]
    cyclic = name.endswith("_Loop")
    count = len(need) - 1

    def neighbor(index):
        return need[index % count if cyclic else min(count, max(0, index))]

    smoothed = [(neighbor(i - 2) + 2 * neighbor(i - 1) + 3 * neighbor(i)
                 + 2 * neighbor(i + 1) + neighbor(i + 2)) / 9 for i in range(len(need))]
    if name in FLOOR_CLIPS - JUMP_CLIPS:
        smoothed = [max(required, filtered) for required, filtered in zip(need, smoothed, strict=True)]
    if cyclic:
        smoothed[0] = smoothed[-1] = max(smoothed[0], smoothed[-1])
    return smoothed


def bake_contacts(pack, reader, document, model, interpolate, multiply):
    pelvis = model.rig.ids["pelvis"]
    parent = model.rig.parents["pelvis"]
    local_up = rotate(inverse(model.rig.rotations[parent]), (0.0, 1.0, 0.0))
    pelvis_key = (pelvis, "translation")
    for clip in document["animations"]:
        name = clip["name"]
        if name not in FLOOR_CLIPS | JUMP_CLIPS:
            continue
        tracks = {}
        for channel in clip["channels"]:
            key = (channel["target"]["node"], channel["target"]["path"])
            sampler = clip["samplers"][channel["sampler"]]
            tracks[key] = ([row[0] for row in reader.rows(0, sampler["input"])],
                           reader.rows(0, sampler["output"]))
            if key == pelvis_key:
                pelvis_sampler = sampler
        duration = max(times[-1] for times, _ in tracks.values())
        times = [duration * i / (HEIGHT_SAMPLES - 1) for i in range(HEIGHT_SAMPLES)]
        poses = [sample_tracks(tracks, time, interpolate) for time in times]
        heights = [model.heights(pose, multiply) for pose in poses]
        offsets = correction_curve(name, heights)
        values = [axis + height * direction for pose, height in zip(poses, offsets, strict=True)
                  for axis, direction in zip(pose[pelvis_key], local_up, strict=True)]
        pelvis_sampler["input"] = pack.flat_accessor(
            struct.pack(f"<{len(times)}f", *times), "SCALAR", 5126, len(times),
            {"min": [0.0], "max": [duration]})
        pelvis_sampler["output"] = pack.flat_accessor(
            struct.pack(f"<{len(values)}f", *values), "VEC3", 5126, len(times))
        before = [lowest for lowest, _ in heights]
        after = [height + offset for height, offset in zip(before, offsets, strict=True)]
        print(f"{name}: mesh Y [{min(before):+.3f}, {max(before):+.3f}] -> "
              f"[{min(after):+.3f}, {max(after):+.3f}] m")

