"""Generate deterministic 256 px forged-iron PBR maps for the OST-TECH-02 pilot.

Pure numpy/Pillow recipe; no external download. Outputs baseColor, normal
(OpenGL/Y+), roughness and AO JPEG maps under the worktree asset folder.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

SEED = 20261220
SIZE = 256


def periodic_noise(rng: np.random.Generator, size: int, harmonics: tuple[int, ...], weights: tuple[float, ...]) -> np.ndarray:
    y, x = np.mgrid[0:size, 0:size].astype(np.float64) / size
    field = np.zeros((size, size), dtype=np.float64)
    for harmonic, weight in zip(harmonics, weights):
        field += weight * (
            np.sin(2.0 * np.pi * (harmonic * x + rng.uniform(0.0, 1.0)))
            * np.cos(2.0 * np.pi * (harmonic * y + rng.uniform(0.0, 1.0)))
        )
    field -= field.min()
    peak = field.max()
    return field / peak if peak > 0 else field


def build_maps() -> dict[str, Image.Image]:
    rng = np.random.default_rng(SEED)
    low = periodic_noise(rng, SIZE, (1, 2, 3, 5), (1.0, 0.6, 0.35, 0.2))
    mid = periodic_noise(rng, SIZE, (7, 11, 13, 17), (1.0, 0.7, 0.5, 0.35))
    fine = periodic_noise(rng, SIZE, (29, 37, 43), (1.0, 0.6, 0.4))

    # Hammer dents: periodic inverted bumps placed on a jittered grid.
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float64)
    height = 0.55 * low + 0.30 * mid + 0.15 * fine
    for _ in range(38):
        cx, cy = rng.uniform(0.0, SIZE, 2)
        radius = rng.uniform(5.0, 13.0)
        dx = np.minimum(np.abs(xx - cx), SIZE - np.abs(xx - cx))
        dy = np.minimum(np.abs(yy - cy), SIZE - np.abs(yy - cy))
        bump = np.exp(-((dx * dx + dy * dy) / (2.0 * radius * radius)))
        height -= bump * rng.uniform(0.05, 0.13)
    height = (height - height.min()) / (height.max() - height.min() + 1e-9)

    # Rust flecks concentrate in the dents and in a few broad patches.
    rust_patch = np.clip((periodic_noise(rng, SIZE, (3, 4, 8, 12), (1.0, 0.7, 0.4, 0.25)) - 0.58) * 2.8, 0.0, 1.0)
    rust = np.clip(rust_patch * (0.45 + 0.55 * fine) + np.clip((0.38 - height) * 1.8, 0.0, 1.0) * rust_patch, 0.0, 1.0)

    iron_dark = np.array([34.0, 35.0, 36.0])
    iron_light = np.array([66.0, 66.0, 63.0])
    rust_dark = np.array([74.0, 40.0, 24.0])
    rust_light = np.array([128.0, 68.0, 36.0])

    tone = height[..., None]
    base = iron_dark * (1.0 - tone) + iron_light * tone
    base = base + (mid[..., None] - 0.5) * 14.0
    rust_col = rust_dark * (1.0 - fine[..., None]) + rust_light * fine[..., None]
    base = base * (1.0 - 0.72 * rust[..., None]) + rust_col * (0.72 * rust[..., None])
    base = np.clip(base, 0.0, 255.0).astype(np.uint8)

    # Normal from height gradient (OpenGL: +X right, +Y up in image space).
    strength = 2.6
    gy, gx = np.gradient(height)
    nx = -gx * strength * SIZE / 32.0
    ny = gy * strength * SIZE / 32.0
    nz = np.ones_like(nx)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny, nz = nx / length, ny / length, nz / length
    normal = np.stack(((nx * 0.5 + 0.5) * 255.0, (ny * 0.5 + 0.5) * 255.0, (nz * 0.5 + 0.5) * 255.0), axis=-1)
    normal = np.clip(normal, 0.0, 255.0).astype(np.uint8)

    rough = 0.56 + 0.16 * (1.0 - height) + 0.04 * (fine - 0.5) + 0.24 * rust
    rough = np.clip(rough, 0.0, 1.0)
    rough_img = np.clip(rough * 255.0, 0.0, 255.0).astype(np.uint8)

    ao = 0.78 + 0.22 * height + 0.06 * rust
    ao = np.clip(ao, 0.0, 1.0)
    ao_img = np.clip(ao * 255.0, 0.0, 255.0).astype(np.uint8)

    return {
        "baseColor.jpg": Image.fromarray(base, mode="RGB").convert("RGB"),
        "normal.jpg": Image.fromarray(normal, mode="RGB").convert("RGB"),
        "roughness.jpg": Image.fromarray(rough_img, mode="L").convert("RGB"),
        "ao.jpg": Image.fromarray(ao_img, mode="L").convert("RGB"),
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    default_out = Path(__file__).resolve().parents[4] / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction" / "ost_tech_02" / "materials" / "iron_forged"
    parser.add_argument("--out", type=Path, default=default_out)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    maps = build_maps()
    manifest = {"seed": SEED, "resolution_px": [SIZE, SIZE], "maps": {}}
    for filename, image in maps.items():
        path = args.out / filename
        image.save(path, format="JPEG", quality=92, optimize=True)
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        manifest["maps"][filename] = {"bytes": path.stat().st_size, "sha256": digest}
    (args.out.parent / "iron_forged_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(manifest, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
