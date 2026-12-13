"""Build a five-angle artist review from the approved V3 reference manifest.

Images are letterboxed, never mirrored or stretched. This is a visual review,
not a metric registration: the generated reference top view is head-down,
and the character model and camera may differ from the portrait.
"""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

VIEWS = ("front", "left", "right", "back", "top")
LABELS = ("Face", "Profil gauche", "Profil droit", "Dos", "Dessus")


def read_report(folder):
    report_path = folder / "report.json"
    return json.loads(report_path.read_text(encoding="utf-8")) if report_path.exists() else {}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--style", required=True, help="Manifest style name or numeric ID")
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--crop", type=int, nargs=4, metavar=("X0", "Y0", "X1", "Y1"),
                        help="Same optional pixel crop for both Godot render sets, never for reference")
    parser.add_argument("--references", type=Path, default=Path(__file__).resolve().parents[2] /
                        "docs/groom-review/reference-portraits-v3")
    args = parser.parse_args()
    manifest = json.loads((args.references / "manifest.json").read_text(encoding="utf-8"))
    master = args.references / manifest["master"]
    if manifest["status"] != "user-approved" or hashlib.sha256(master.read_bytes()).hexdigest() != manifest["sha256"]:
        raise SystemExit("Approved master reference changed or is not approved")
    styles = [s for s in manifest["styles"] if args.style in (str(s["id"]), s["name"])]
    if len(styles) != 1:
        raise SystemExit("Unknown or ambiguous reference style")
    style = styles[0]
    refs = {v: args.references / style["views"][v] for v in VIEWS}
    candidate = {v: args.candidate / (v + ".png") for v in VIEWS}
    missing = [v for v in VIEWS if not refs[v].is_file() or not candidate[v].is_file()]
    if missing:
        raise SystemExit("Reference or candidate views missing: " + ", ".join(missing))
    rows = [("Reference V3 approuvee", refs, False)]
    if args.baseline:
        rows.append(("Version precedente", {v: args.baseline / (v + ".png") for v in VIEWS}, True))
    rows.append(("Candidat", candidate, True))
    width, row_h = 310, 420
    board = Image.new("RGB", (width * len(VIEWS), 74 + row_h * len(rows)), "#181c22")
    draw = ImageDraw.Draw(board)
    try:
        title = ImageFont.truetype("DejaVuSans.ttf", 23)
        label = ImageFont.truetype("DejaVuSans.ttf", 17)
    except OSError:
        title = label = ImageFont.load_default()
    draw.text((12, 8), "Ostravon | " + style["name"] + " | revue artistique", font=title, fill="white")
    for i, (view, heading) in enumerate(zip(VIEWS, LABELS)):
        x = i * width + 10
        draw.text((x, 47), heading, font=label, fill="white")
        for j, (name, paths, render) in enumerate(rows):
            y = 74 + j * row_h
            draw.text((x, y + 3), name, font=label, fill="#cbd3df")
            path = paths[view]
            if not path.is_file():
                draw.text((x, y + 55), "Vue non disponible", font=label, fill="#9ca3af")
                continue
            with Image.open(path) as src:
                tile = src.convert("RGB")
                if render and args.crop:
                    if not (0 <= args.crop[0] < args.crop[2] <= tile.width and
                            0 <= args.crop[1] < args.crop[3] <= tile.height):
                        raise SystemExit("Render crop outside image")
                    tile = tile.crop(tuple(args.crop))
                tile.thumbnail((width - 20, row_h - 38), Image.Resampling.LANCZOS)
                board.paste(tile, (x + (width - 20 - tile.width) // 2, y + 30))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    board.save(args.output, quality=95)
    report = read_report(args.candidate)
    record = {"style": style["name"], "master_sha256": manifest["sha256"],
              "candidate": str(args.candidate), "candidate_views": list(VIEWS),
              "candidate_count": report.get("count"), "candidate_guides": report.get("guide_count"),
              "baseline": str(args.baseline) if args.baseline else None,
              "render_crop": args.crop, "artistic_review_only": True}
    args.output.with_suffix(".json").write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(record))


if __name__ == "__main__":
    main()
