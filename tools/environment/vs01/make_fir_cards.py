"""Extract alpha-cutout fir branch cards from the CC0 Poly Haven twig atlas.

The original fir_tree_01 model stores needle sprigs as dense geometry over a
photographic atlas. To build lush, game-ready conifers without sparse
decimation, four sprigs are isolated from that atlas with a local-contrast /
darkness matte and packed into a 2x2 RGBA card atlas.
"""
from __future__ import annotations
import json
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, binary_opening, binary_closing, label

REPO_ROOT = Path(__file__).resolve().parents[3]
GAMES_ROOT = REPO_ROOT.parent.parent
LIB_ROOT = GAMES_ROOT / "Assets-Ostravon" / "VS01"
LIB = LIB_ROOT
SRC = LIB / "sources" / "polyhaven" / "models" / "fir_tree_01" / "textures" / "fir_tree_01_twig_diff_2k.jpg"
OUT = LIB / "runtime" / "materials" / "fir_cards"
OUT.mkdir(parents=True, exist_ok=True)

CROPS = {
    "a": (0.19, 0.03, 0.45, 0.36),
    "b": (0.30, 0.42, 0.62, 0.80),
    "c": (0.66, 0.40, 0.97, 0.83),
    "d": (0.63, 0.01, 0.95, 0.41),
}
CELL = 512
atlas = Image.new("RGBA", (CELL * 2, CELL * 2), (0, 0, 0, 0))
report = {}
source = Image.open(SRC).convert("RGB")
W, H = source.size
for index, (key, (x0, y0, x1, y1)) in enumerate(CROPS.items()):
    box = (int(x0 * W), int(y0 * H), int(x1 * W), int(y1 * H))
    crop = source.crop(box).resize((CELL, CELL), Image.Resampling.LANCZOS)
    rgb = np.asarray(crop, dtype=np.float32) / 255.0
    luma = rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114
    # Twigs are thin, locally dark structures. Small/medium local darkness
    # isolates needles and stems while smooth bokeh blobs stay rejected.
    bg_small = gaussian_filter(luma, sigma=4.5)
    bg_medium = gaussian_filter(luma, sigma=11.0)
    dark_small = np.clip((bg_small - luma) / 0.075, 0.0, 1.0)
    dark_medium = np.clip((bg_medium - luma) / 0.13, 0.0, 1.0)
    highpass = np.abs(luma - gaussian_filter(luma, sigma=2.0))
    fine = np.clip((highpass - 0.008) / 0.045, 0.0, 1.0)
    # Chroma isolation: needles are grey-green/dark, bokeh is saturated yellow-green.
    saturation = rgb.max(axis=-1) - rgb.min(axis=-1)
    low_sat = np.clip((0.42 - saturation) / 0.22, 0.0, 1.0)
    structure = np.clip(0.55 * dark_small + 0.55 * dark_medium + 0.35 * fine, 0.0, 1.0)
    alpha = np.clip(structure * (0.55 + 0.45 * low_sat) * 1.7, 0.0, 1.0)
    # Cleanup: remove thin speckles, fill tiny holes, drop tiny islands.
    mask = alpha > 0.30
    mask = binary_closing(mask, structure=np.ones((2, 2)))
    mask = binary_opening(mask, structure=np.ones((2, 2)))
    labels, count = label(mask)
    if count > 0:
        sizes = np.bincount(labels.ravel())
        keep = sizes >= 150
        keep[0] = False
        mask = keep[labels]
    alpha = gaussian_filter(alpha, sigma=0.55) * gaussian_filter(mask.astype(np.float32), 0.7)
    alpha = np.clip(alpha * 1.35, 0.0, 1.0)
    alpha[alpha < 0.08] = 0.0
    # Natural conifer green, slightly richer than the atlas wash.
    rgbf = rgb.copy()
    rgbf[..., 0] *= 0.90
    rgbf[..., 1] *= 1.02
    rgbf[..., 2] *= 0.86
    rgbf = np.clip(rgbf, 0.0, 1.0)
    rgba = np.dstack([rgbf, alpha])
    cell = Image.fromarray((rgba * 255.0).astype(np.uint8), "RGBA")
    col, row = index % 2, index // 2
    atlas.paste(cell, (col * CELL, row * CELL))
    cell.save(OUT / f"sprig_{key}.png")
    report[key] = {"crop": box, "atlas_cell": [col, row], "coverage": round(float((alpha > 0.3).mean()), 4)}

atlas.save(OUT / "fir_cards_rgba.png")
# Color + normal/arm hints for documentation/preview: alpha mask sidecar at 1K.
atlas.resize((1024, 1024), Image.Resampling.LANCZOS).save(OUT / "fir_cards_rgba_1k.png")
# Preview over a dark misty-green plate so halos and missing twigs are visible.
preview = Image.new("RGB", (1024, 1024), (38, 48, 40))
preview.paste(atlas, (0, 0), atlas)
preview.save(OUT / "fir_cards_preview.jpg", quality=90)
(OUT / "fir_cards_manifest.json").write_text(json.dumps({
    "source": str(SRC), "source_asset": "fir_tree_01", "provider": "Poly Haven",
    "license": "CC0 1.0", "method": "local contrast + darkness matte",
    "atlas": "fir_cards_rgba.png", "atlas_size": [1024, 1024], "sprits": report,
}, indent=2), encoding="utf-8")
print(json.dumps(report))
