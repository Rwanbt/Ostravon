"""Metric, face-only micro-normal hypothesis; never measured depth or roughness."""
import numpy as np

AMPLITUDE = {"brick_red": 0.00030, "cobble_stone": 0.00045}
TILE_M = 1.6


def blur(a, radius):
    out = a.astype(np.float32, copy=False)
    for axis in (0, 1):
        acc = out.copy()
        for i in range(1, radius + 1):
            acc += np.roll(out, i, axis) + np.roll(out, -i, axis)
        out = acc / (2 * radius + 1)
    return out


def derive(mid, albedo, height, mask, normal, relief_m, strength=1.0):
    """Return signed microheight in metres and revised tangent normals.

    Use a fixed physical band, not a fixed number of pixels. Mask support
    excludes joints and protects a one-pixel finite-difference halo.
    Add only the incremental height slope to the existing normal slope.
    The sign of the image-derived signal is a hypothesis, not a scan.
    """
    size = height.shape[0] if height.ndim == 2 else 0
    if (mid not in AMPLITUDE or size not in (1024, 2048) or
        height.shape != (size, size) or mask.shape != height.shape or
        albedo.shape != (size, size, 3) or normal.shape != albedo.shape or
        height.dtype != np.uint16 or any(a.dtype != np.uint8 for a in (albedo, mask, normal)) or
        not np.isfinite(relief_m) or not 0 < relief_m <= .025 or
        not np.isfinite(strength) or not 0 <= strength <= 1):
        raise ValueError("Invalid micro-normal input")
    step = TILE_M / size
    fine = max(1, round(.0016 / step))
    coarse = max(fine + 1, round(.008 / step))
    # Conservative erosion in both axes; support cannot cross joints even
    # after computing the central differences.
    solid = mask == 255
    interior = solid.copy()
    for axis in (0, 1):
        old = interior.copy()
        for offset in range(1, coarse + 2):
            interior &= np.roll(old, offset, axis) & np.roll(old, -offset, axis)
    rgb = albedo.astype(np.float32) / 255
    rgb = np.where(rgb <= .04045, rgb / 12.92, ((rgb + .055) / 1.055) ** 2.4)
    luminance = np.log(np.maximum(rgb @ np.array([.2126, .7152, .0722], np.float32), .015))
    band = blur(luminance, fine) - blur(luminance, coarse)
    scale = max(float(np.percentile(np.abs(band[interior]), 95)), .035) if interior.any() else .035
    weight = blur(interior.astype(np.float32), fine + 1) * interior
    amplitude = AMPLITUDE[mid] * strength
    delta = (np.clip(band / scale, -1, 1) * weight * amplitude).astype(np.float32)
    # Keep representable microheight without clipping the underlying height.
    base = height.astype(np.float32) / 65535 * relief_m
    delta = np.clip(delta, -base, relief_m - base).astype(np.float32)
    dx = (np.roll(delta, -1, 1) - np.roll(delta, 1, 1)) / (2 * step)
    dy = (np.roll(delta, -1, 0) - np.roll(delta, 1, 0)) / (2 * step)
    affected = (dx != 0) | (dy != 0)
    if np.any(affected & ~solid):
        raise ValueError("Micro-normal crossed joint mask")
    # +Y OpenGL convention: X=-dH/du, Y=+dH/dv. Preserve the existing
    # normal vector on all unaffected texels, including the mortar.
    n = normal.astype(np.float32) / 127.5 - 1
    z = np.maximum(n[..., 2], .05)
    tangent = np.stack((n[..., 0] / z - dx, n[..., 1] / z + dy, np.ones_like(dx)), axis=2)
    tangent /= np.maximum(np.linalg.norm(tangent, axis=2, keepdims=True), 1e-8)
    result = normal.copy()
    result[affected] = np.rint(np.clip(tangent[affected] * .5 + .5, 0, 1) * 255).astype(np.uint8)
    return delta, result
