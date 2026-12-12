"""Read-only directional tile diagnostics: broad structure versus wrap-edge anomalies.

CPU box mips in linear light (albedo), linear data (ORM), and normalized averaged
normal vectors. Normal resultant length is retained as a subpixel variance proxy.
These are diagnostic proxies, not GPU captures or a physical BRDF simulation.
"""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

from prepare_generated_plaster import linear
from refine_rgb_perceptual import _lowpass
from prepare_native_4k import seam_metrics_bounded

MAPS = ("albedo.png", "normal.png", "orm.png")
LUMA = np.array([.2126, .7152, .0722], dtype=np.float64)
MIP_FACTORS = (1, 2, 4, 8, 16, 32)
SIGMAS = (.01, .025, .0625)
EPS = 1e-10


def _rms(a, axis=None):
    return np.sqrt(np.mean(a * a, axis=axis))


def _ratio(a, b):
    return float(a / b) if b > EPS else None


def _compare(edge, interior):
    """Report absolute magnitudes and robust position among interior boundaries."""
    interior = np.asarray(interior)
    median = float(np.median(interior))
    p95 = float(np.percentile(interior, 95))
    return {
        "edge": float(edge), "interior_median": median, "interior_p95": p95,
        "edge_over_median": _ratio(edge, median),
        "edge_over_p95": _ratio(edge, p95),
        "interior_fraction_below_edge": float(np.mean(interior < edge - EPS)),
    }


def _strip_contrast(z, width):
    """For every boundary, RMS difference between means of adjacent strips.

    z is [axis position, perpendicular position]; output[0] is the wrap
    boundary. Interior controls exclude strips crossing the wrap boundary.
    """
    padded = np.concatenate((z[-width:], z, z[:width]), axis=0)
    cs = np.concatenate((np.zeros_like(padded[:1]), np.cumsum(padded, axis=0)), axis=0)
    n = len(z)
    left = (cs[width:width+n] - cs[:n]) / width
    right = (cs[2*width:2*width+n] - cs[width:width+n]) / width
    return _rms(right - left, axis=1)


def axis_metrics(a, axis):
    z = np.moveaxis(a, axis, 0)
    d = z - np.roll(z, 1, axis=0)
    jump = _rms(d, axis=1)
    curvature = _rms(np.roll(d, -1, axis=0) - d, axis=1)
    # Both samples flanking the boundary matter for gradient continuity.
    grad = np.maximum(curvature, np.roll(curvature, 1))
    # Fine detail power at wrap compared with all same-width interior strips.
    # This can expose flattened/blended bands even when wrap pixel jumps pass.
    local = z - np.roll(z, 1, axis=0)
    local_power = np.mean(local**2, axis=1)
    strip = {}
    n = len(z)
    for width in (1, 2, 4, 8, 16, 32, 64):
        if 4 * width >= n:
            break
        c = _strip_contrast(z, width)
        # Compare average edge-local gradient energy across a 2w band to
        # interior gradient bands (exclude both wrap and partial controls).
        power = np.concatenate((local_power[-width:], local_power, local_power[:width]))
        prefix = np.concatenate(([0.], np.cumsum(power)))
        energy = np.sqrt(np.maximum(0., (prefix[2*width:2*width+n] - prefix[:n]) / (2*width)))
        strip[str(width)] = {
            "mean_strip_contrast": _compare(c[0], c[width:n-width+1]),
            "local_gradient_rms": _compare(energy[0], energy[width+1:n-width+1]),
        }
    return {
        "jump_rms": _compare(jump[0], jump[1:]),
        "gradient_jump_rms": _compare(grad[0], grad[2:-1]),
        "strips_px": strip,
    }


def broad_metrics(a):
    mean = float(a.mean())
    total_std = float(a.std())
    scales = {}
    for sigma in SIGMAS:
        low = _lowpass(a, sigma)
        std = float(low.std())
        scales[str(sigma)] = {
            "std": std, "cv_abs_mean": _ratio(std, abs(mean)),
            "fraction_of_total_std": _ratio(std, total_std),
            "axis_band_std": {"x": float(low.mean(axis=0).std()),
                              "y": float(low.mean(axis=1).std())},
        }
    return {"mean": mean, "std": total_std, "lowpass_sigma_tile": scales}


def _downsample(a):
    h, w, c = a.shape
    return a.reshape(h//2, 2, w//2, 2, c).mean(axis=(1, 3))


def _channels(map_name, a):
    if map_name == "albedo.png":
        return {"luma": a @ LUMA, "r": a[:, :, 0], "g": a[:, :, 1], "b": a[:, :, 2]}
    if map_name == "orm.png":
        return dict(zip(("ao", "roughness", "metallic"), np.moveaxis(a, -1, 0)))
    length = np.linalg.norm(a, axis=2)
    normalized = a / np.maximum(length[:, :, None], EPS)
    return {"nx": normalized[:, :, 0], "ny": normalized[:, :, 1],
            "nz": normalized[:, :, 2], "normal_resultant_length": length}


def diagnose_map(name, image):
    if name not in MAPS or not isinstance(image, np.ndarray) or image.dtype != np.uint8 \
            or image.ndim != 3 or image.shape[2] != 3 or image.shape[0] != image.shape[1]:
        raise ValueError("Expected bounded square uint8 RGB map")
    n = image.shape[0]
    if n < 64 or n > 2048 or n & (n-1):
        raise ValueError("Expected power-of-two resolution 64–2048")
    a = image.astype(np.float64) / 255.
    if name == "albedo.png":
        a = linear(a)
    elif name == "normal.png":
        a = a * 2 - 1
        a /= np.maximum(np.linalg.norm(a, axis=2, keepdims=True), EPS)
    levels = {}
    for factor in MIP_FACTORS:
        if n // factor < 16:
            break
        if factor != 1:
            a = _downsample(a)
        channels = {}
        for label, scalar in _channels(name, a).items():
            channels[label] = {
                "broad": broad_metrics(scalar),
                "axes": {"x": axis_metrics(scalar, 1), "y": axis_metrics(scalar, 0)},
            }
        levels[str(factor)] = {"size": list(a.shape[:2]), "channels": channels}
    return {"encoded_base_p95_seam": seam_metrics_bounded(image), "mips": levels}


def _read_file(path, max_bytes):
    if path.is_symlink() or not path.is_file() or path.stat().st_size > max_bytes:
        raise ValueError("Invalid input: " + str(path))
    data = path.read_bytes()
    if not data or len(data) > max_bytes:
        raise ValueError("Invalid input size: " + str(path))
    return data


def diagnose_candidate(path):
    """Read only explicitly named candidate; verify the manifest/map identities."""
    import io
    path = Path(path).absolute()
    if path.is_symlink() or not path.is_dir():
        raise ValueError("Expected candidate directory")
    raw = _read_file(path / "manifest.json", 262144)
    digest = hashlib.sha256(raw).hexdigest()
    manifest = json.loads(raw)
    if not isinstance(manifest, dict) or manifest.get("id") not in ("carbon_composite", "fabric_technical") \
            or manifest.get("pattern") != "directional" or manifest.get("status") != "candidate" \
            or manifest.get("contract") not in ("equipment-original-rgb-v1", "family-refined-rgb-v1"):
        raise ValueError("Expected directional family RGB candidate")
    prefix = "refinedrgb_" if manifest["contract"] == "family-refined-rgb-v1" else "equipmentrgb_"
    if path.name != prefix + digest[:12] or not isinstance(manifest.get("files"), dict):
        raise ValueError("Manifest revision mismatch")
    report = {"id": manifest["id"], "revision": path.name, "manifest_sha256": digest,
              "source_sha256": manifest.get("source_sha256"), "maps": {},
              "method": "CPU linear box mip proxies; normal resultant length estimates unresolved variation; not GPU evidence"}
    for name in MAPS:
        encoded = _read_file(path / name, 32*1024*1024)
        sha = hashlib.sha256(encoded).hexdigest()
        if sha != manifest["files"].get(name):
            raise ValueError("Map hash mismatch: " + name)
        with Image.open(io.BytesIO(encoded)) as im:
            if im.mode != "RGB" or im.size != (1024, 1024):
                raise ValueError("Expected 1K RGB map")
            report["maps"][name] = {"sha256": sha, **diagnose_map(name, np.asarray(im))}
    if _read_file(path / "manifest.json", 262144) != raw:
        raise ValueError("Manifest changed during analysis")
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("candidate", type=Path, nargs="+")
    args = parser.parse_args()
    if len(args.candidate) > 8:
        parser.error("Maximum eight explicit candidate paths")
    try:
        results = [diagnose_candidate(path) for path in args.candidate]
        print(json.dumps(results, indent=2, allow_nan=False))
    except (ValueError, OSError) as exc:
        parser.exit(1, str(exc) + "\n")


if __name__ == "__main__":
    main()
