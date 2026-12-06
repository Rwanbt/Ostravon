"""Slice the head-connected torso of the UAL mannequin for the first-person view."""
from __future__ import annotations

import math
import struct
from collections import defaultdict

LOWER_EDGE = 1.221
UPPER_EDGE = 1.335
TORSO_BONES = {"spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"}


def blend(left, right, weight):
    p, n, skin = left
    other_p, other_n, other_skin = right
    position = tuple(a + (b - a) * weight for a, b in zip(p, other_p, strict=True))
    normal = tuple(a + (b - a) * weight for a, b in zip(n, other_n, strict=True))
    length = max(math.sqrt(sum(axis * axis for axis in normal)), 1.0e-8)
    influences = defaultdict(float)
    for bone, amount in skin:
        influences[bone] += (1.0 - weight) * amount
    for bone, amount in other_skin:
        influences[bone] += weight * amount
    skin = sorted(influences.items(), key=lambda pair: pair[1], reverse=True)[:4]
    total = sum(v for _, v in skin)
    return position, tuple(axis / length for axis in normal), [(k, v / total) for k, v in skin]


def cut_top(triangle: list) -> list:
    clipped = []
    for left, right in zip(triangle, triangle[1:] + triangle[:1], strict=True):
        low, high = left[0][1], right[0][1]
        if low <= UPPER_EDGE:
            clipped.append(left)
        if (low <= UPPER_EDGE) != (high <= UPPER_EDGE):
            clipped.append(blend(left, right, (UPPER_EDGE - low) / (high - low)))
    return clipped


def outline(rim: dict) -> list:
    """Convex cap across the narrow torso opening, in x/z order."""
    points = sorted(rim)
    if len(points) < 3:
        raise ValueError("The first-person torso cut has no closed outline")

    def turn(origin, left, right):
        return ((left[0] - origin[0]) * (right[1] - origin[1])
                - (left[1] - origin[1]) * (right[0] - origin[0]))

    def half(order):
        edge = []
        for point in order:
            while len(edge) >= 2 and turn(edge[-2], edge[-1], point) <= 0.0:
                edge.pop()
            edge.append(point)
        return edge[:-1]

    return [rim[point] for point in reversed(half(points) + half(reversed(points)))]


def torso_primitive(pack, original: dict) -> dict:
    attributes = original["attributes"]
    positions, normals, joints, weights = (
        pack.rows(0, attributes[name]) for name in ("POSITION", "NORMAL", "JOINTS_0", "WEIGHTS_0"))
    doc, _ = pack.sources[0]
    names = [doc["nodes"][index]["name"] for index in doc["skins"][0]["joints"]]
    eligible = {index for index, name in enumerate(names) if name in TORSO_BONES}
    indices = [row[0] for row in pack.rows(0, original["indices"])]
    rim = {}
    triangles = []
    for offset in range(0, len(indices), 3):
        corners = indices[offset:offset + 3]
        if not all(abs(positions[index][0]) < 0.20 and positions[index][1] > LOWER_EDGE
                   for index in corners):
            continue
        if not any(joint in eligible and weight > 0.38 for index in corners
                   for joint, weight in zip(joints[index], weights[index], strict=True)):
            continue
        polygon = cut_top([(positions[i], normals[i], list(zip(joints[i], weights[i], strict=True)))
                           for i in corners])
        for vertex in polygon:
            x, y, z = vertex[0]
            if abs(y - UPPER_EDGE) < 1e-6:
                rim[(round(x, 5), round(z, 5))] = vertex
        for index in range(1, len(polygon) - 1):
            triangles.extend((polygon[0], polygon[index], polygon[index + 1]))
    cap = [(point, (0.0, 1.0, 0.0), skin) for point, _, skin in outline(rim)]
    for index in range(1, len(cap) - 1):
        triangles.extend((cap[0], cap[index], cap[index + 1]))
    packed = {"POSITION": [], "NORMAL": [], "JOINTS_0": [], "WEIGHTS_0": []}
    for position, normal, skin in triangles:
        padded = skin + [(0, 0.0)] * (4 - len(skin))
        bones, weights = zip(*padded, strict=True)
        for key, values in zip(packed, (position, normal, bones, weights), strict=True):
            packed[key].extend(values)
    result = {}
    for key, values in packed.items():
        joint = key == "JOINTS_0"
        extra = {}
        if key == "POSITION":
            extra = {label: [fn(values[axis::3]) for axis in range(3)]
                     for label, fn in (("min", min), ("max", max))}
        result[key] = pack.flat_accessor(
            struct.pack(f"<{len(values)}{'B' if joint else 'f'}", *values),
            "VEC4" if joint or key == "WEIGHTS_0" else "VEC3",
            5121 if joint else 5126, len(triangles), extra)
    return {"attributes": result, "material": original["material"], "mode": 4}

