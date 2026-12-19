from pathlib import Path
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[3]
GAMES_ROOT = REPO_ROOT.parent.parent
LIB = GAMES_ROOT / "Assets-Ostravon" / "VS01"
SRC = LIB / "sources" / "polyhaven" / "models" / "fir_tree_01" / "textures"
OUT = LIB / "runtime" / "materials" / "fir_tree_01_bark"
OUT.mkdir(parents=True, exist_ok=True)
for short, key in [("diffuse", "bark_diff"), ("normal", "bark_nor_gl"), ("arm", "bark_arm")]:
    src = SRC / f"fir_tree_01_{key}_2k.jpg"
    Image.open(src).convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS).save(
        OUT / f"fir_tree_01_bark_{short}_1k.jpg", "JPEG", quality=93, subsampling=0)
print("bark copies ok")
