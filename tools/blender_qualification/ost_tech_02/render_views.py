"""Render presentation cameras from an opened OST-TECH-02 .blend.

Usage (after `blender --background <source.blend>`):
  ... --python render_views.py -- --out-dir <dir> --views hero,detail,foot
"""
import argparse
import json
import sys
import time
from pathlib import Path

TOOL_DIR = Path(__file__).resolve().parent
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))
import bridge_core as core  # noqa: E402

VIEWS = {
    "hero": "CameraHero",
    "detail": "CameraDetail",
    "foot": "CameraFoot",
}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--views", default="hero,detail,foot")
    args = parser.parse_args(argv)
    args.out_dir.mkdir(parents=True, exist_ok=True)
    rendered = []
    for view in [item.strip() for item in args.views.split(",") if item.strip()]:
        if view not in VIEWS:
            raise SystemExit("Unknown view: " + view)
        start = time.perf_counter()
        target = args.out_dir / ("%s.png" % view)
        core.render_camera(VIEWS[view], str(target).replace("\\", "/"))
        rendered.append({"view": view, "camera": VIEWS[view], "file": str(target),
                         "seconds": round(time.perf_counter() - start, 3)})
    manifest = {"source_blend": __import__("bpy").data.filepath, "renders": rendered}
    (args.out_dir / "render_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print("OST_TECH_02_RENDERS_OK " + json.dumps(rendered))


if __name__ == "__main__":
    main()
