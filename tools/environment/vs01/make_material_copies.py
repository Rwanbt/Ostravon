"""Prepare runtime texture copies from downloaded 2K Poly Haven sources."""
from __future__ import annotations
import json, shutil
from pathlib import Path
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[3]
GAMES_ROOT = REPO_ROOT.parent.parent
LIB_ROOT = GAMES_ROOT / "Assets-Ostravon" / "VS01"
ROOT = LIB_ROOT
SRC = ROOT / "sources" / "polyhaven" / "textures"
OUT = ROOT / "runtime" / "materials"
manifest = json.loads((ROOT / "polyhaven_manifest.json").read_text(encoding="utf-8"))
textures = {e["id"]: e for e in manifest["assets"] if e["kind"] == "texture"}

TARGET_1K = ["concrete_floor_worn_001", "rusty_metal_03", "rusty_painted_metal", "metal_plate_02",
             "corrugated_iron", "metal_plate", "brown_mud_leaves_01", "gravel_floor"]


def find(source_dir: Path, suffix: str) -> Path:
    matches = sorted(source_dir.glob(f"*_{suffix}_2k.jpg"))
    if not matches:
        raise FileNotFoundError(f"{suffix} missing in {source_dir}")
    return matches[0]


report = {}
for asset_id in TARGET_1K:
    src_dir = SRC / asset_id
    dst_dir = OUT / asset_id
    dst_dir.mkdir(parents=True, exist_ok=True)
    entry = {"source": asset_id, "license": "CC0", "resolution": 1024, "maps": {}}
    for short, suffix in [("diffuse", "diff"), ("normal", "nor_gl"), ("arm", "arm")]:
        src = find(src_dir, suffix)
        dst = dst_dir / f"{asset_id}_{short}_1k.jpg"
        image = Image.open(src).convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS)
        image.save(dst, "JPEG", quality=93, subsampling=0)
        entry["maps"][short] = str(dst)
    entry["source_2k_maps"] = {k: v["file"] for k, v in textures[asset_id]["maps"].items() if k in ("diffuse", "normal_gl", "arm")}
    report[asset_id] = entry
    print(asset_id, "ok")

(OUT / "material_copies_manifest.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
