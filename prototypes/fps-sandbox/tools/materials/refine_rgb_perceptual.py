"""Bounded periodic albedo refinement for immutable equipment RGB review maps.

This is an artistic correction of broad brightness structure, not physical de-lighting.
No resampling, grain synthesis, staging or modification of parent arrays.
"""
import numpy as np

from prepare_generated_plaster import linear, srgb, quantize
from prepare_native_4k import seam_metrics_bounded

# Gaussian sigma as a fraction of tile width, correction strength, maximum
# absolute luminance correction as a fraction of the parent mean luminance.
# A wider blur / weaker correction on oak preserves broad directional grain.
PROFILES = {
    "aluminum_painted": (.025, .85, .35),
    "technical_polymer": (.025, .85, .35),
    "carbon_composite": (.018, .80, .30),
    "fabric_technical": (.018, .80, .30),
    "steel_plate": (.035, .70, .25),
    "wood_oak": (.050, .45, .20),
}
MAPS = {"albedo.png", "normal.png", "orm.png", "height16.png", "depth.png"}
LUMA = np.array([.2126, .7152, .0722], dtype=np.float64)
SEAM_LIMIT = 1.5
MAX_ABSOLUTE_DELTA = .08
BACKOFF = (1., .75, .5, .25, .125, 0.)


def _validate(mid, maps):
    if mid not in PROFILES or not isinstance(maps, dict) or set(maps) != MAPS:
        raise ValueError("Unsupported material or incomplete map set")
    a = maps["albedo.png"]
    if not isinstance(a, np.ndarray) or a.ndim != 3 or a.shape[2] != 3:
        raise ValueError("Expected RGB albedo")
    n = a.shape[0]
    if not 64 <= n <= 2048 or a.shape[1] != n:
        raise ValueError("Expected bounded square raster")
    for key in MAPS:
        v = maps[key]
        shape = (n, n, 3) if key in ("albedo.png", "normal.png", "orm.png") else (n, n)
        dtype = np.uint16 if key == "height16.png" else np.uint8
        if not isinstance(v, np.ndarray) or v.shape != shape or v.dtype != dtype:
            raise ValueError("Invalid map shape or dtype: " + key)


def _lowpass(lum, sigma_fraction):
    """Zero-phase Gaussian convolution on the torus, in linear light."""
    h, w = lum.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.rfftfreq(w)[None, :]
    sigma = sigma_fraction * min(h, w)
    transfer = np.exp(-2 * np.pi**2 * sigma**2 * (fy**2 + fx**2))
    return np.fft.irfft2(np.fft.rfft2(lum) * transfer, s=(h, w), axes=(0, 1))


def _delta(rgb, sigma, strength, relative_bound):
    lum = rgb @ LUMA
    mean_rgb = rgb.mean(axis=(0, 1))
    mean_lum = float(mean_rgb @ LUMA)
    if mean_lum <= 1e-10:
        return np.zeros_like(lum), np.ones(3)
    # A single scalar correction in the mean chromaticity direction preserves
    # additive fine RGB contrast, rather than multiplying/suppressing grain.
    chroma = mean_rgb / mean_lum
    field = _lowpass(lum, sigma)
    raw = -strength * (field - field.mean())
    bound = min(MAX_ABSOLUTE_DELTA, relative_bound * mean_lum)
    lo = np.full(lum.shape, -bound)
    hi = np.full(lum.shape, bound)
    for channel, scale in enumerate(chroma):
        if scale > 1e-10:
            lo = np.maximum(lo, -rgb[:, :, channel] / scale)
            hi = np.minimum(hi, (1. - rgb[:, :, channel]) / scale)
    # Project onto the feasible per-pixel gamut/strength interval with a
    # zero-mean scalar constraint. Bisection finds the global offset;
    # all intervals contain zero, so a feasible solution always exists.
    left = float(np.min(raw - hi))
    right = float(np.max(raw - lo))
    for _ in range(32):
        middle = (left + right) * .5
        if np.clip(raw - middle, lo, hi).mean() > 0:
            left = middle
        else:
            right = middle
    return np.clip(raw - (left + right) * .5, lo, hi), chroma


def _seam_ok(seams):
    return all(
        (m[ratio] <= SEAM_LIMIT if m[ratio] is not None else m[edge] == 0)
        for m in seams.values()
        for ratio, edge in (("ratio", "edge_p95"), ("gradient_ratio", "gradient_edge_p95"))
    )


def refine(mid, maps):
    """Return independent arrays; only albedo can change.

    Quantized output must retain the existing seam gate. Back off the
    correction rather than introducing a seam; a valid unchanged parent
    is the conservative final fallback. An invalid parent is rejected.
    """
    _validate(mid, maps)
    parent = maps["albedo.png"]
    if not _seam_ok(seam_metrics_bounded(parent)):
        raise ValueError("Parent albedo fails seam gate")
    rgb = linear(parent.astype(np.float64) / 255)
    delta, chroma = _delta(rgb, *PROFILES[mid])
    output = {key: value.copy() for key, value in maps.items()}
    for scale in BACKOFF:
        if scale == 0:
            break
        candidate = quantize(srgb(rgb + (scale * delta)[:, :, None] * chroma))
        if _seam_ok(seam_metrics_bounded(candidate)):
            output["albedo.png"] = candidate
            break
    return output


def metrics(mid, before, after):
    """JSON-safe diagnostics of the actual quantized maps, including no-op cases."""
    _validate(mid, before)
    _validate(mid, after)
    sigma, strength, relative_bound = PROFILES[mid]
    a, b = [linear(m["albedo.png"].astype(np.float64) / 255) for m in (before, after)]
    lum_a, lum_b = a @ LUMA, b @ LUMA
    lf_a, lf_b = _lowpass(lum_a, sigma), _lowpass(lum_b, sigma)
    mean_a, mean_b = float(lum_a.mean()), float(lum_b.mean())
    high_a, high_b = lum_a - lf_a, lum_b - lf_b
    rms_a, rms_b = float(np.sqrt(np.mean(high_a**2))), float(np.sqrt(np.mean(high_b**2)))
    seam_a, seam_b = [seam_metrics_bounded(m["albedo.png"]) for m in (before, after)]
    return {
        "sigma_fraction": sigma,
        "strength": strength,
        "relative_luminance_bound": relative_bound,
        "absolute_luminance_bound": min(MAX_ABSOLUTE_DELTA, relative_bound * mean_a),
        "low_frequency_cv_before": float(lf_a.std() / mean_a) if mean_a else 0.,
        "low_frequency_cv_after": float(lf_b.std() / mean_b) if mean_b else 0.,
        "mean_linear_rgb_before": a.mean(axis=(0, 1)).tolist(),
        "mean_linear_rgb_after": b.mean(axis=(0, 1)).tolist(),
        "max_mean_linear_rgb_drift": float(np.max(np.abs(b.mean(axis=(0, 1)) - a.mean(axis=(0, 1))))),
        "max_luminance_delta": float(np.max(np.abs(lum_b - lum_a))),
        "high_frequency_rms_ratio": rms_b / rms_a if rms_a else None,
        "high_frequency_correlation": float(np.mean(high_a * high_b) / (rms_a * rms_b)) if rms_a and rms_b else None,
        "albedo_changed": not np.array_equal(before["albedo.png"], after["albedo.png"]),
        "geometry_orm_unchanged": all(np.array_equal(before[k], after[k]) for k in MAPS - {"albedo.png"}),
        "seams_before": seam_a,
        "seams_after": seam_b,
        "seam_gate_before": _seam_ok(seam_a),
        "seam_gate_after": _seam_ok(seam_b),
    }
