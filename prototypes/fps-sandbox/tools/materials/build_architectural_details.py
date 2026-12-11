#!/usr/bin/env python3
"""Original architectural details, generated on CPU from analytic metric relief."""
import argparse
import hashlib
import json
from pathlib import Path
import tempfile

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2] / "assets/materials/architecture"
WIDTH, ROW, PAD = 1024, 256, 64
ACTIVE = ROW - 2 * PAD
SEED = 68104


def quantize(values):
    return np.rint(np.clip(values, 0, 1) * 255).astype(np.uint8)


def periodic_grain(rng):
    # The U axis is periodic at every frequency; V is an independent strip.
    noise = rng.normal(size=(ACTIVE, WIDTH))
    fy = np.fft.fftfreq(ACTIVE)[:, None]
    fx = np.fft.rfftfreq(WIDTH)[None, :]
    smooth = np.fft.irfft2(np.fft.rfft2(noise) * np.exp(-18 * (fx**2 + fy**2)),
                            s=noise.shape, axes=(0, 1))
    return np.clip(smooth / max(smooth.std(), 1e-8), -3, 3)


def trim_row(rng, index):
    grain = periodic_grain(rng)
    u = (np.arange(WIDTH)[None, :] + .5) / WIDTH
    v = (np.arange(ACTIVE)[:, None] + .5) / ACTIVE
    # Long tooling striations and shallow casting pits share colour and relief.
    bands = np.sin(2 * np.pi * (13 * v + .12 * np.cos(2 * np.pi * 3 * u)))
    pits = np.maximum(0, -grain - 1.15)
    height = .00008 * grain + .00010 * bands - .00012 * pits
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * WIDTH / 2
    dy = np.gradient(height, .40 / ACTIVE, axis=0)
    normal = np.stack((-dx, dy, np.ones_like(height)), axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    base = np.array([.56, .53, .47] if index == 0 else [.39, .42, .42])
    pigment = (.016 * grain + .012 * bands - .021 * pits)[..., None]
    colour = quantize(base + pigment)
    orm = quantize(np.stack((1 - .08 * pits, .72 + .025 * grain + .025 * pits,
                             np.zeros_like(height)), axis=-1))
    return [colour, quantize(normal * .5 + .5), orm]


def runoff(rng):
    width, height = 512, 512
    x = (np.arange(width)[None, :] + .5) / width
    y = (np.arange(height)[:, None] + .5) / height
    alpha = np.zeros((height, width))
    # Streaks taper at different lengths. Transparent borders are deliberate.
    for center, length, weight in zip(rng.uniform(.15, .85, 32),
                                       rng.uniform(.26, .92, 32),
                                       rng.uniform(.035, .24, 32)):
        spread = rng.uniform(.005, .020) * (1 + y * .6)
        shift = .008 * np.sin(y * 10 + center * 13)
        streak = np.exp(-.5 * ((x - center - shift) / spread)**2)
        alpha += weight * streak * np.clip(1 - y / length, 0, 1)**1.4
    fade = np.clip(np.minimum(x, 1 - x) / .12, 0, 1)
    fade = fade * np.clip((y - .04) / .10, 0, 1) * np.clip((.96 - y) / .14, 0, 1)
    alpha = np.minimum(alpha * fade, .55)
    rgb = np.broadcast_to(np.array([68, 61, 48], dtype=np.uint8), (height, width, 3))
    return np.concatenate((rgb, quantize(alpha)[..., None]), axis=-1)


def generate(folder):
    rng = np.random.default_rng(SEED)
    rows = [trim_row(rng, index) for index in range(2)]
    maps = {}
    for channel, name in enumerate(("trim_albedo.png", "trim_normal.png", "trim_orm.png")):
        maps[name] = np.concatenate([np.pad(row[channel], ((PAD, PAD), (0, 0), (0, 0)),
                                              mode="edge") for row in rows])
    maps["runoff_albedo.png"] = runoff(rng)
    folder.mkdir(parents=True, exist_ok=True)
    for name, pixels in maps.items():
        Image.fromarray(pixels).save(folder / name)
    manifest = {"schema": 1, "origin": "original analytic CPU recipe, no external image",
                "status": "technical candidate", "seed": SEED,
                "atlas": {"size": [WIDTH, ROW * 2], "row_height": ROW, "padding": PAD,
                          "u_repeat_m": 1, "max_shader_lod": 4,
                          "rows": ["sill", "lintel"]},
                "files": {name: hashlib.sha256((folder / name).read_bytes()).hexdigest()
                          for name in maps}}
    (folder / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--generate", action="store_true", help="create absent candidate only")
    args = parser.parse_args()
    if args.generate:
        if any(ROOT.iterdir()) if ROOT.exists() else False:
            raise SystemExit("Candidate already exists; refusing replacement")
        generate(ROOT)
    else:
        with tempfile.TemporaryDirectory() as tmp:
            candidate = Path(tmp)
            generate(candidate)
            for file in candidate.iterdir():
                if file.read_bytes() != (ROOT / file.name).read_bytes():
                    raise SystemExit("Reproduction mismatch: " + file.name)
        print("Architectural maps and manifest reproduce exactly")


if __name__ == "__main__":
    main()
