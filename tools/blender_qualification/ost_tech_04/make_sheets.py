"""Build the two conserved before/after sheets for OST-TECH-04 (Pillow).

  python tools/blender_qualification/ost_tech_04/make_sheets.py \
    --ost-tech-02-docs <worktree>/docs/qualification/ost-tech-02 \
    --blender-tmp <temp>/ost-tech-04-renders \
    --godot-tmp <temp>/ost-tech-04-godot \
    --out <worktree>/docs/qualification/ost-tech-04/captures
"""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FONT_CANDIDATES = [r"C:\Windows\Fonts\arialbd.ttf", r"C:\Windows\Fonts\arial.ttf"]


def load_font(size):
    for candidate in FONT_CANDIDATES:
        if Path(candidate).exists():
            return ImageFont.truetype(candidate, size)
    return ImageFont.load_default()


def draw_label(canvas, x, y, text, size):
    draw = ImageDraw.Draw(canvas)
    font = load_font(size)
    for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2)):
        draw.text((x + dx, y + dy), text, font=font, fill=(0, 0, 0))
    draw.text((x, y), text, font=font, fill=(255, 245, 220))


def make_sheet(panels, columns, panel_size, out_path, title):
    rows = (len(panels) + columns - 1) // columns
    width = columns * panel_size[0]
    height = rows * (panel_size[1] + 44) + 50
    canvas = Image.new("RGB", (width, height), (22, 24, 27))
    draw_label(canvas, 16, 10, title, 26)
    for index, (label, image_path) in enumerate(panels):
        col = index % columns
        row = index // columns
        x = col * panel_size[0]
        y = 50 + row * (panel_size[1] + 44)
        image = Image.open(image_path).convert("RGB").resize(panel_size, Image.LANCZOS)
        canvas.paste(image, (x, y))
        draw_label(canvas, x + 12, y + 8, label, 22)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--ost-tech-02-docs", type=Path, required=True)
    parser.add_argument("--blender-tmp", type=Path, required=True)
    parser.add_argument("--godot-tmp", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    b = args.blender_tmp
    g = args.godot_tmp
    make_sheet([
        ("CYCLE 0 - ORIGINAL OST-TECH-02 (A)", args.ost_tech_02_docs / "captures/blender/variant_a/detail.png"),
        ("CYCLE 1 - WOOD / UV / AGING (accepted)", b / "c1/detail.png"),
        ("CYCLE 2 - HARDWARE + PLAID IRON (rejected in Godot)", b / "c2/detail.png"),
        ("CYCLE 3 - HARDWARE + PROCEDURAL IRON (best)", b / "c3/detail.png"),
    ], 2, (768, 576), args.out / "11_comparatif_blender_cycles.png",
        "OST-TECH-04 Quality Loop V0.1 - Blender Cycles, meme camera detail, 1024x768")
    make_sheet([
        ("GODOT - DETAIL ORIGINAL", g / "c3/c3_detail_original.png"),
        ("GODOT - DETAIL QUALITY LOOP C3", g / "c3/c3_detail_best.png"),
        ("GODOT - HAUTEUR JOUEUR ORIGINAL", g / "c3/c3_first_person_original.png"),
        ("GODOT - HAUTEUR JOUEUR QUALITY LOOP C3", g / "c3/c3_first_person_best.png"),
    ], 2, (960, 540), args.out / "12_comparatif_godot_avant_apres.png",
        "OST-TECH-04 Quality Loop V0.1 - Godot 4.7.2 Forward+, memes cameras / lumiere / resolution")


if __name__ == "__main__":
    main()
