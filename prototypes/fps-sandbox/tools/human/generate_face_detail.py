#!/usr/bin/env python3
"""Bake the dedicated face skin detail map from the canonical body mesh.

Every texel knows its 3D position, so pores have a physical size and each facial
zone gets its own skin structure. Requires numpy and Pillow.

Output channels: RG tangent-space normal, B albedo factor, A roughness offset.
"""
import argparse
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 2048
# UV rectangle of the face inside the HM08 atlas (shared with skin.gdshader).
ORIGIN = np.array([0.72, 0.388])
EXTENT = 0.26
EYE_HEIGHT = 1.553


def read_body(path):
    data = path.read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    document = json.loads(data[20:20 + length])
    binary = data[20 + length + 8:]

    def accessor(index):
        info = document["accessors"][index]
        view = document["bufferViews"][info["bufferView"]]
        dtype = {5121: "u1", 5123: "u2", 5125: "u4", 5126: "f4"}[info["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[info["type"]]
        if view.get("byteStride", 0) not in (0, width * np.dtype(dtype).itemsize):
            raise ValueError("Interleaved GLB buffers are not supported.")
        start = view.get("byteOffset", 0) + info.get("byteOffset", 0)
        return np.frombuffer(binary, dtype, info["count"] * width, start).reshape(-1, width)

    mesh = next(m for m in document["meshes"]
                if any(n.get("name") == "HumanBody" and n.get("mesh") == i
                       for n in document["nodes"]
                       for i, candidate in enumerate(document["meshes"]) if candidate is m))
    part = mesh["primitives"][0]
    return (accessor(part["attributes"]["POSITION"]).astype(np.float64),
            accessor(part["attributes"]["TEXCOORD_0"]).astype(np.float64),
            accessor(part["indices"]).reshape(-1, 3).astype(np.int64))


def rasterize(positions, uvs, triangles):
    surface = np.full((SIZE, SIZE, 3), np.nan)
    pixels = (uvs - ORIGIN) / EXTENT * SIZE - 0.5
    for triangle in triangles:
        a, b, c = pixels[triangle]
        low = np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 1
        high = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
        if (high < 0).any() or (low >= SIZE).any() or (high - low > SIZE // 4).any():
            continue
        low, high = np.maximum(low, 0), np.minimum(high, SIZE - 1)
        x, y = np.meshgrid(np.arange(low[0], high[0] + 1), np.arange(low[1], high[1] + 1))
        area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(area) < 1e-9:
            continue
        v = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / area
        w = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / area
        u = 1.0 - v - w
        # One texel of overlap closes seams between neighbouring triangles.
        slack = 1.0 / max(np.sqrt(abs(area)), 1.0)
        inside = (u >= -slack) & (v >= -slack) & (w >= -slack)
        points = positions[triangle]
        surface[y[inside], x[inside]] = (u[inside, None] * points[0]
                                         + v[inside, None] * points[1]
                                         + w[inside, None] * points[2])
    return surface


def hashed(cells, seed):
    value = (cells[..., 0] * 73856093) ^ (cells[..., 1] * 19349663) ^ (cells[..., 2] * 83492791)
    value = (value + seed * 2654435761) & 0xffffffff
    value = ((value ^ (value >> 15)) * 0x2c1b3c6d) & 0xffffffff
    value = ((value ^ (value >> 12)) * 0x297a2d39) & 0xffffffff
    return (value ^ (value >> 15)) / 4294967296.0


def cellular(points, spacing, seed):
    """Nearest and second nearest jittered point, in cell units, plus its random id."""
    scaled = points / spacing
    base = np.floor(scaled).astype(np.int64)
    nearest = np.full(len(points), 9.0)
    second = np.full(len(points), 9.0)
    identity = np.zeros(len(points))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                cell = base + np.array([dx, dy, dz])
                jitter = np.stack([hashed(cell, seed + k) for k in range(3)], axis=-1)
                distance = np.linalg.norm(cell + jitter - scaled, axis=-1)
                closer = distance < nearest
                second = np.where(closer, nearest, np.minimum(second, distance))
                identity = np.where(closer, hashed(cell, seed + 7), identity)
                nearest = np.where(closer, distance, nearest)
    return nearest, second, identity


def noise(points, spacing, seed):
    scaled = points / spacing
    base = np.floor(scaled).astype(np.int64)
    fraction = scaled - base
    fraction = fraction * fraction * (3.0 - 2.0 * fraction)
    total = np.zeros(len(points))
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                weight = ((fraction[:, 0] if dx else 1 - fraction[:, 0])
                          * (fraction[:, 1] if dy else 1 - fraction[:, 1])
                          * (fraction[:, 2] if dz else 1 - fraction[:, 2]))
                total += weight * hashed(base + np.array([dx, dy, dz]), seed)
    return total


def zone(points, x, y, z, rx, ry, rz, mirrored=False):
    """Soft ellipsoid; y is measured from eye height."""
    px = np.abs(points[:, 0]) if mirrored else points[:, 0]
    d = ((px - x) / rx) ** 2 + ((points[:, 1] - EYE_HEIGHT - y) / ry) ** 2 + ((points[:, 2] - z) / rz) ** 2
    return np.exp(-d * d)


def smoothstep(low, high, value):
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def pores(points, spacing, radius, presence, seed):
    distance, _, identity = cellular(points, spacing, seed)
    size = radius * (0.65 + 0.7 * identity) / spacing
    return np.exp(-(distance / size) ** 2) * (identity < presence)


def skin_layers(points, lips):
    # Sebaceous pores sit on the tip and wings of the nose and the cheek beside
    # them; the bridge stays almost smooth.
    tip = zone(points, 0.0, -0.037, 0.158, 0.010, 0.008, 0.016)
    wings = zone(points, 0.014, -0.042, 0.145, 0.007, 0.008, 0.016, True)
    nose = np.maximum(tip, wings)
    cheeks = zone(points, 0.026, -0.036, 0.134, 0.013, 0.015, 0.028, True)
    outer = zone(points, 0.048, -0.045, 0.110, 0.028, 0.035, 0.040, True)
    forehead = zone(points, 0.0, 0.050, 0.138, 0.055, 0.030, 0.045)
    chin = zone(points, 0.0, -0.100, 0.135, 0.022, 0.018, 0.035)
    lids = zone(points, 0.030, 0.001, 0.138, 0.019, 0.013, 0.030, True)
    under = zone(points, 0.030, -0.016, 0.136, 0.018, 0.007, 0.030, True) * (1 - nose)
    bare = np.clip(1.0 - np.maximum(lids, lips), 0.0, 1.0)

    warp = np.stack([noise(points, 0.0022, k) for k in (101, 102, 103)], axis=-1) - 0.5
    warped = points + warp * 0.0009
    large = pores(warped, 0.00074, 0.000175, 0.8, 11) * np.clip(nose + 0.55 * cheeks, 0, 1)
    medium = pores(warped, 0.00075, 0.00012, 0.45, 23) * np.clip(outer + cheeks + chin + 0.35 * forehead, 0, 1)
    first, second, _ = cellular(warped, 0.0007, 37)
    furrow = 1.0 - smoothstep(0.0, 0.22, second - first)

    # Height in metres; negative is a depression.
    height = -0.000080 * large * bare - 0.000032 * medium * bare
    height -= 0.000014 * furrow * bare * (1.0 - 0.65 * nose)
    height += (noise(points, 0.0017, 41) - 0.5) * 0.000045 * bare
    height -= 0.00004 * chin * (1 - smoothstep(0.25, 0.6, noise(points, 0.0035, 43)))

    # Faint expression lines: forehead and under the eyes run sideways.
    bend = (noise(points, 0.018, 51) - 0.5) * 2.2
    row = np.sin((points[:, 1] / 0.0075 + bend) * 2 * np.pi)
    lines = smoothstep(0.86, 1.0, row) * smoothstep(0.35, 0.7, noise(points, 0.015, 53))
    height -= 0.00007 * lines * forehead
    fine_row = np.sin((points[:, 1] / 0.0017 + bend * 1.6) * 2 * np.pi)
    height -= 0.000022 * smoothstep(0.6, 1.0, fine_row) * np.maximum(under, 0.6 * lids)

    # Lips carry vertical creases instead of pores.
    stretched = points * np.array([1.0, 0.13, 0.13])
    crease_noise = noise(stretched + warp * 0.0006, 0.00085, 61)
    crease = 1.0 - smoothstep(0.0, 0.17, np.abs(crease_noise - 0.5))
    height -= (0.000075 * crease - 0.00004 * (noise(points, 0.0028, 63) - 0.5)) * lips

    spots = smoothstep(0.80, 0.93, noise(points, 0.0028, 71)) * bare
    freckle = smoothstep(0.83, 0.95, noise(points, 0.0013, 73)) * bare
    albedo = (-0.10 * large - 0.04 * medium - 0.025 * furrow) * bare
    albedo += (noise(points, 0.0009, 81) - 0.5) * 0.07 * bare
    albedo -= 0.05 * spots + 0.045 * freckle + 0.17 * crease * lips
    roughness = 0.16 * large + 0.05 * medium + 0.05 * furrow - 0.05 * nose + 0.05 * under
    roughness += (noise(points, 0.006, 91) - 0.5) * 0.16 + 0.22 * crease * lips - 0.04 * forehead
    return height, albedo, roughness


def bake(glb, regions_path, output):
    surface = rasterize(*read_body(glb))
    valid = ~np.isnan(surface[..., 0])
    points = surface[valid]
    rows, columns = np.nonzero(valid)
    regions = np.asarray(Image.open(regions_path).convert("RGBA"), dtype=np.float64) / 255.0
    atlas_u = ORIGIN[0] + (columns + 0.5) / SIZE * EXTENT
    atlas_v = ORIGIN[1] + (rows + 0.5) / SIZE * EXTENT
    lips = regions[np.minimum((atlas_v * regions.shape[0]).astype(int), regions.shape[0] - 1),
                   np.minimum((atlas_u * regions.shape[1]).astype(int), regions.shape[1] - 1), 0]

    height_map = np.zeros((SIZE, SIZE))
    albedo_map = np.zeros((SIZE, SIZE))
    roughness_map = np.zeros((SIZE, SIZE))
    for start in range(0, len(points), 400000):
        chunk = slice(start, start + 400000)
        where = (rows[chunk], columns[chunk])
        height_map[where], albedo_map[where], roughness_map[where] = skin_layers(points[chunk], lips[chunk])

    filled = np.where(valid[..., None], surface, 0.0)
    slopes = []
    for axis in (1, 0):
        ahead = np.roll(filled, -1, axis)
        behind = np.roll(filled, 1, axis)
        metres = np.linalg.norm(ahead - behind, axis=-1) / 2.0
        usable = valid & np.roll(valid, -1, axis) & np.roll(valid, 1, axis) & (metres < 0.002)
        step = (np.roll(height_map, -1, axis) - np.roll(height_map, 1, axis)) / 2.0
        slopes.append(np.where(usable, step / np.maximum(metres, 2e-5), 0.0))
    normal = np.stack([-slopes[0], slopes[1], np.ones((SIZE, SIZE))], axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    image = np.stack([normal[..., 0] * 0.5 + 0.5, normal[..., 1] * 0.5 + 0.5,
                      0.5 + albedo_map, 0.5 + roughness_map], axis=-1)
    Image.fromarray(np.round(np.clip(image, 0, 1) * 255).astype(np.uint8), "RGBA").save(output, optimize=True)
    print(f"{output}: {valid.mean():.1%} covered")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--assets", type=Path, default=Path("assets/characters/human"))
    arguments = parser.parse_args()
    bake(arguments.assets / "human_foundation.glb",
         arguments.assets / "skin/skin_regions.png",
         arguments.assets / "skin/face_detail.png")
