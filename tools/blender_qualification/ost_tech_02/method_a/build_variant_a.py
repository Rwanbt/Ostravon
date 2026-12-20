"""Method A - versioned Blender Python, headless.

Run:
  blender --background --factory-startup --python-exit-code 1 \
    --python tools/blender_qualification/ost_tech_02/method_a/build_variant_a.py -- \
    --out-dir <dir> --glb <file.glb> --blend <file.blend> [--skip-presentation]
"""
import argparse
import json
import sys
import time
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
TOOL_DIR = SCRIPT_DIR.parent
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import bridge_core as core  # noqa: E402


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--glb", type=Path, required=True)
    parser.add_argument("--blend", type=Path, required=True)
    parser.add_argument("--samples", type=int, default=32)
    parser.add_argument("--skip-presentation", action="store_true")
    return parser.parse_args(argv)


def main():
    args = parse_args()
    worktree = TOOL_DIR.parents[2]
    b2_material_dir = worktree / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction" / "b2" / "materials"
    otech_material_dir = worktree / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction" / "ost_tech_02" / "materials" / "iron_forged"
    args.out_dir.mkdir(parents=True, exist_ok=True)
    args.glb.parent.mkdir(parents=True, exist_ok=True)
    args.blend.parent.mkdir(parents=True, exist_ok=True)

    timings = []
    total_start = time.perf_counter()

    def step(name, function, *step_args, **step_kwargs):
        start = time.perf_counter()
        value = function(*step_args, **step_kwargs)
        timings.append({"step": name, "seconds": round(time.perf_counter() - start, 4)})
        return value

    step("prepare_asset", core.prepare_asset, str(b2_material_dir).replace("\\", "/"),
         str(otech_material_dir).replace("\\", "/"), "ostravon-ostech02-bridge-bay-a-v1")
    step("build_posts", core.build_posts)
    step("build_beams", core.build_beams)
    step("build_planks", core.build_planks)
    step("build_rails", core.build_rails)
    step("build_braces", core.build_braces)
    step("build_knee_braces", core.build_knee_braces)
    step("build_ironwork", core.build_ironwork)
    step("build_anchors", core.build_anchors)
    if not args.skip_presentation:
        step("create_presentation", core.create_presentation, samples=args.samples)
    export_result = step("export_delivery", core.export_delivery,
                         str(args.glb).replace("\\", "/"), str(args.blend).replace("\\", "/"))
    total_seconds = round(time.perf_counter() - total_start, 4)
    stats = core.collect_stats()
    stats["method"] = "A"
    stats["method_description"] = "Versioned Blender Python, headless"
    stats["export"] = export_result
    stats["timings"] = timings
    stats["total_seconds"] = total_seconds
    (args.out_dir / "stats.json").write_text(json.dumps(stats, indent=2) + "\n", encoding="utf-8")
    (args.out_dir / "timing.json").write_text(json.dumps({"method": "A", "total_seconds": total_seconds,
                                                          "steps": timings}, indent=2) + "\n", encoding="utf-8")
    print("OST_TECH_02_A_OK triangles=%d materials=%d bbox_godot=%s total_s=%.3f" % (
        stats["triangle_count"], stats["material_count"], stats["bbox_size_godot"], total_seconds))


if __name__ == "__main__":
    main()
