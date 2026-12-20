"""Assemble labelled A|B side-by-side comparison sheets for OST-TECH-02."""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[3]
CAPTURES = ROOT / "docs" / "qualification" / "ost-tech-02" / "captures"
OUT = CAPTURES / "comparaison"
PANEL_WIDTH = 1024
HEADER = 68
FOOTER = 40


def _font(size: int):
    for name in ("segoeuib.ttf", "arialbd.ttf", "DejaVuSans-Bold.ttf"):
        candidate = Path("C:/Windows/Fonts") / name
        if candidate.exists():
            return ImageFont.truetype(str(candidate), size)
    return ImageFont.load_default()


def _panel(path: Path) -> Image.Image:
    image = Image.open(path).convert("RGB")
    ratio = PANEL_WIDTH / image.width
    return image.resize((PANEL_WIDTH, round(image.height * ratio)), Image.Resampling.LANCZOS)


def build_sheet(left_path: Path, right_path: Path, left_label: str, right_label: str,
                caption: str, output_path: Path, compare_pixels: bool = False) -> dict:
    left, right = _panel(left_path), _panel(right_path)
    height = max(left.height, right.height)
    sheet = Image.new("RGB", (PANEL_WIDTH * 2, HEADER + height + FOOTER), (18, 21, 24))
    draw = ImageDraw.Draw(sheet)
    title_font, foot_font = _font(28), _font(18)
    draw.text((24, 18), left_label, font=title_font, fill=(244, 216, 160))
    draw.text((PANEL_WIDTH + 24, 18), right_label, font=title_font, fill=(170, 215, 244))
    sheet.paste(left, (0, HEADER))
    sheet.paste(right, (PANEL_WIDTH, HEADER))
    draw.line((PANEL_WIDTH, HEADER, PANEL_WIDTH, HEADER + height), fill=(235, 235, 235), width=3)
    draw.text((24, HEADER + height + 8), caption, font=foot_font, fill=(214, 222, 228))
    output_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(output_path, format="PNG", optimize=True)
    info = {"output": str(output_path), "left": str(left_path), "right": str(right_path),
            "size": [sheet.width, sheet.height]}
    if compare_pixels:
        difference = ImageChops.difference(Image.open(left_path).convert("RGB"), Image.open(right_path).convert("RGB"))
        info["pixel_difference_bbox"] = difference.getbbox()
        info["pixel_difference_extrema"] = [list(pair) for pair in difference.getextrema()]
    return info


def main() -> int:
    sheets = [
        build_sheet(CAPTURES / "blender" / "variant_a" / "hero.png", CAPTURES / "blender" / "variant_b" / "hero.png",
                    "A — Blender Python (headless)", "B — Blender MCP + Skills",
                    "Blender 5.3 · Cycles 32 samples · 1024×768 · mêmes réglages, sortie géométrique et pixels identiques (voir contrôle ci-dessous)",
                    OUT / "blender_hero_a_vs_b.png", True),
        build_sheet(CAPTURES / "godot" / "02_detail_a.png", CAPTURES / "godot" / "03_detail_b.png",
                    "A — Blender Python (headless)", "B — Blender MCP + Skills",
                    "Godot 4.7.2 Forward+ · détail assemblages, platelage et quincaillerie · 1280×720 · même scène de comparaison",
                    OUT / "godot_detail_a_vs_b.png"),
    ]
    manifest = {"schema_version": 1, "sheets": sheets}
    (OUT / "comparison_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(manifest, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
