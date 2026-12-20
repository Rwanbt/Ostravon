"""Derive Quality Loop V0.1 material variants from existing OST-TECH-02 / B.2 maps.

No external image is downloaded: every output is a deterministic colour or
roughness grade of maps already tracked in this repository (B.2 pine maps
derived from rough_wood / Poly Haven CC0, and the OST-TECH-02 procedural iron).
Run with the system Python 3.12 (Pillow + numpy):
  python tools/blender_qualification/ost_tech_04/make_derived_textures.py
"""
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

SCRIPT_DIR = Path(__file__).resolve().parent
WORKTREE = SCRIPT_DIR.parents[2]
CONSTRUCTION = WORKTREE / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction"
B2 = CONSTRUCTION / "b2" / "materials"
OT2 = CONSTRUCTION / "ost_tech_02" / "materials"
OUT_ROOT = CONSTRUCTION / "ost_tech_04" / "quality_loop_v01" / "materials"


def load_rgb(path):
    return np.asarray(Image.open(path).convert("RGB"), dtype=np.float32) / 255.0


def load_gray(path):
    return np.asarray(Image.open(path).convert("L"), dtype=np.float32) / 255.0


def save_rgb(array, path, quality=93):
    path.parent.mkdir(parents=True, exist_ok=True)
    image = Image.fromarray(np.clip(array * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGB")
    if path.suffix.lower() in (".jpg", ".jpeg"):
        image.save(path, quality=quality, subsampling=0)
    else:
        image.save(path)


def save_gray(array, path, quality=93):
    save_rgb(np.repeat(array[:, :, None], 3, axis=2), path, quality)


def luminance(rgb):
    return rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)


def grade_wood(rgb, desaturate, gain, tint, lift=0.0, contrast=1.0):
    lum = luminance(rgb)[:, :, None]
    graded = lum + (rgb - lum) * (1.0 - desaturate)
    graded = (graded - 0.5) * contrast + 0.5 + lift
    graded = graded * gain * np.array(tint, dtype=np.float32)
    return np.clip(graded, 0.0, 1.0)


def build_silver():
    src = B2 / "b2_pine_worn"
    rgb = grade_wood(load_rgb(src / "baseColor.jpg"), desaturate=0.50, gain=1.30,
                     tint=(1.00, 0.985, 1.035), lift=0.03, contrast=0.95)
    rough = np.clip(load_gray(src / "roughness.jpg") * 1.05 + 0.07, 0.0, 1.0)
    save_rgb(rgb, OUT_ROOT / "b2_pine_silver" / "baseColor.jpg")
    save_gray(rough, OUT_ROOT / "b2_pine_silver" / "roughness.jpg")


def build_damp():
    src = B2 / "b2_pine_smoked"
    rgb = grade_wood(load_rgb(src / "baseColor.jpg"), desaturate=0.18, gain=0.80,
                     tint=(0.93, 0.99, 0.84), lift=-0.01, contrast=0.92)
    rough = np.clip(load_gray(src / "roughness.jpg") * 1.04 + 0.09, 0.0, 1.0)
    save_rgb(rgb, OUT_ROOT / "b2_pine_damp" / "baseColor.jpg")
    save_gray(rough, OUT_ROOT / "b2_pine_damp" / "roughness.jpg")


def build_end_dark():
    src = B2 / "b2_end_grain"
    rgb = grade_wood(load_rgb(src / "baseColor.jpg"), desaturate=0.28, gain=0.80,
                     tint=(0.97, 0.98, 0.97), lift=-0.01, contrast=0.88)
    save_rgb(rgb, OUT_ROOT / "b2_end_grain_dark" / "baseColor.jpg")


def build_iron():
    src = OT2 / "iron_forged"
    rgb = load_rgb(src / "baseColor.jpg")
    lum = luminance(rgb)
    redness = np.clip((rgb[:, :, 0] - rgb[:, :, 2]) * 7.0 + (rgb[:, :, 0] - 0.21) * 4.0, 0.0, 1.0)
    # Oxide mask: existing rust flecks are kept and slightly widened; the forged
    # body is lifted out of pure black so the hammered relief reads in Godot.
    body = np.stack([lum * 1.28 + 0.015, lum * 1.27 + 0.015, lum * 1.30 + 0.020], axis=2)
    oxide = np.stack([lum * 1.55 + 0.07, lum * 1.05 + 0.025, lum * 0.72 + 0.00], axis=2)
    blended = body * (1.0 - redness[:, :, None] * 0.75) + oxide * (redness[:, :, None] * 0.75)
    save_rgb(np.clip(blended, 0.0, 1.0), OUT_ROOT / "iron_forged_v2" / "baseColor.jpg")
    rough = load_gray(src / "roughness.jpg")
    rough_new = np.clip(0.52 + (rough - 0.649) * 1.35 + redness * 0.22, 0.0, 1.0)
    save_gray(rough_new, OUT_ROOT / "iron_forged_v2" / "roughness.jpg")


def periodic_noise(rng, size, sigma):
    """Seamless band-limited noise (FFT low-pass of white noise), zero mean unit std."""
    white = rng.standard_normal((size, size))
    spectrum = np.fft.fft2(white)
    freq = np.fft.fftfreq(size)
    fy, fx = np.meshgrid(freq, freq, indexing="ij")
    radius = np.sqrt(fx * fx + fy * fy)
    filtered = np.real(np.fft.ifft2(spectrum * np.exp(-0.5 * (radius / sigma) ** 2)))
    filtered -= filtered.mean()
    return filtered / (filtered.std() + 1e-9)


def smoothstep(edge0, edge1, value):
    t = np.clip((value - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def build_iron_v3():
    """Deterministic forged-iron PBR set (no external file, no cross-hatch motif).

    Cycle 2 reused the OST-TECH-02 iron map, whose diagonal weave read as a
    tartan on the narrow straps; this generator builds isotropic pitted iron
    with localised oxide patches instead.
    """
    size = 256
    rng = np.random.default_rng(20261221)
    low = periodic_noise(rng, size, 0.016)
    low2 = periodic_noise(rng, size, 0.022)
    mid = periodic_noise(rng, size, 0.060)
    high = periodic_noise(rng, size, 0.180)
    fine = periodic_noise(rng, size, 0.320)
    oxide = smoothstep(0.20, 0.95, low2 * 0.75 + mid * 0.25)
    pits = smoothstep(0.9, 2.2, -high * 0.7 - fine * 0.3)
    tone = 0.205 + 0.030 * low + 0.022 * mid + 0.012 * high
    iron = np.stack([tone * 0.98, tone * 0.99, tone * 1.04], axis=2)
    rust_colour = np.stack([0.29 + 0.05 * mid, 0.165 + 0.03 * mid, 0.085 + 0.02 * low], axis=2)
    rgb = iron * (1.0 - oxide[:, :, None] * 0.72) + rust_colour * (oxide[:, :, None] * 0.72)
    rgb *= (1.0 - pits[:, :, None] * 0.35)
    rgb = np.clip(rgb, 0.0, 1.0)
    rough = np.clip(0.56 + 0.07 * mid + 0.03 * high + 0.24 * oxide + 0.10 * pits, 0.0, 1.0)
    height = 0.50 * mid + 0.28 * high + 0.16 * fine - 0.45 * pits + 0.35 * oxide * (0.6 + 0.4 * fine)
    strength = 0.055
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    normal = np.stack([-dx * strength, dy * strength, np.ones_like(height)], axis=2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    normal_rgb = normal * 0.5 + 0.5
    ao = np.clip(1.0 - 0.30 * pits - 0.10 * oxide, 0.0, 1.0)
    out = OUT_ROOT / "iron_forged_v3"
    save_rgb(rgb, out / "baseColor.jpg")
    save_gray(rough, out / "roughness.jpg")
    save_rgb(normal_rgb, out / "normal.jpg")
    save_gray(ao, out / "ao.jpg")


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    build_silver()
    build_damp()
    build_end_dark()
    build_iron()
    build_iron_v3()
    manifest = {"schema_version": 1, "generator": "tools/blender_qualification/ost_tech_04/make_derived_textures.py",
                "sources": {}, "outputs": {}}
    for rel in ("b2/materials/b2_pine_worn/baseColor.jpg", "b2/materials/b2_pine_worn/roughness.jpg",
                "b2/materials/b2_pine_smoked/baseColor.jpg", "b2/materials/b2_pine_smoked/roughness.jpg",
                "b2/materials/b2_end_grain/baseColor.jpg",
                "ost_tech_02/materials/iron_forged/baseColor.jpg", "ost_tech_02/materials/iron_forged/roughness.jpg"):
        source = CONSTRUCTION / rel
        manifest["sources"][rel] = {"bytes": source.stat().st_size, "sha256": sha256(source)}
    for path in sorted(OUT_ROOT.rglob("*.jpg")):
        manifest["outputs"][path.relative_to(OUT_ROOT).as_posix()] = {
            "bytes": path.stat().st_size, "sha256": sha256(path)}
    (OUT_ROOT / "derived_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print("QUALITY_LOOP_TEXTURES_OK outputs=%d" % len(manifest["outputs"]))


if __name__ == "__main__":
    main()
