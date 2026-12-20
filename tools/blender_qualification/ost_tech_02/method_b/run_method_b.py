"""Method B - live Blender through MCP for Blender 2.6.7, replayable.

The orchestrator drives the official MCP protocol over stdio against a live,
isolated Blender addon. The shared builder source is loaded once in Blender,
then each construction step is a small MCP `execute_blender_code` call. The
same run inspects the scene with `get_scene_info`, captures a live rendered
view with `look`, exports GLB and saves the packed .blend.

Usage (with the qualification venv Python, or any Python with `mcp` installed):
  python run_method_b.py --python <venv>/Scripts/python.exe [--port 9876]
"""
from __future__ import annotations

import argparse
import asyncio
import hashlib
import json
import sys
import time
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
TOOL_DIR = HERE.parent
WORKTREE = HERE.parents[3]
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

from mcp_client import MCPBlenderClient  # noqa: E402

MARKER = "OSTECH02_JSON:"
API_NAMES = [
    "prepare_asset", "build_posts", "build_beams", "build_planks", "build_rails",
    "build_braces", "build_knee_braces", "build_ironwork", "build_anchors",
    "create_presentation", "collect_stats", "export_delivery", "render_camera",
]


def extract_json(entry: dict[str, Any]) -> Any:
    text = entry["response_text"]
    index = text.rfind(MARKER)
    if index >= 0:
        payload = text[index + len(MARKER):].splitlines()[0].strip()
        return json.loads(payload)
    raise ValueError("No %s marker in MCP response for step %s: %r" % (MARKER, entry["step"], text[:500]))


def bootstrap_code(core_source: str) -> str:
    # Safe mode forbids computed call targets; bind each entry point as an
    # attribute of the already-imported bpy module and call it as bpy._ostech02_x().
    assignments = "\n".join("bpy._ostech02_%s = %s" % (name, name) for name in API_NAMES)
    return core_source + "\n\nimport json\n" + assignments + "\nprint('OSTECH02_API_READY')\n"


def call_code(expression: str) -> str:
    return (
        "import bpy, json\n"
        "_result = " + expression + "\n"
        "print('" + MARKER + "' + json.dumps(_result, ensure_ascii=False))\n"
    )


async def run(args: argparse.Namespace) -> int:
    variant_dir = WORKTREE / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction" / "ost_tech_02" / "variant_b"
    report_dir = variant_dir / "report"
    report_dir.mkdir(parents=True, exist_ok=True)
    glb_path = (variant_dir / "glb" / "ostravon-ostech02-bridge-bay-b-v1.glb").resolve()
    blend_path = (variant_dir / "source" / "ostravon-ostech02-bridge-bay-b-v1.blend").resolve()
    glb_path.parent.mkdir(parents=True, exist_ok=True)
    blend_path.parent.mkdir(parents=True, exist_ok=True)
    b2_materials = (WORKTREE / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction" / "b2" / "materials").resolve()
    otech_materials = (WORKTREE / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction" / "ost_tech_02" / "materials" / "iron_forged").resolve()
    core_path = TOOL_DIR / "bridge_core.py"
    core_source = core_path.read_text(encoding="utf-8")
    captures_dir = WORKTREE / "docs" / "qualification" / "ost-tech-02" / "captures" / "mcp"
    captures_dir.mkdir(parents=True, exist_ok=True)
    transcript_path = report_dir / "transcript.jsonl"
    stderr_log = report_dir / "mcp_server_stderr.log"

    steps: list[dict[str, Any]] = []
    started = time.perf_counter()
    async with MCPBlenderClient(args.python, transcript_path, stderr_log, "localhost", args.port) as client:
        tools = await client.list_tools()
        preflight = await client.call_text("get_addon_status", {}, "preflight_addon_status")
        status_result = preflight["response_text"]

        first_code = (
            bootstrap_code(core_source)
            + "\n_result = prepare_asset("
            + repr(str(b2_materials).replace("\\", "/")) + ", "
            + repr(str(otech_materials).replace("\\", "/")) + ", "
            + "'ostravon-ostech02-bridge-bay-b-v1')\n"
            + "print('" + MARKER + "' + json.dumps(_result, ensure_ascii=False))\n"
        )
        entry = await client.call_text("execute_blender_code", {"code": first_code}, "prepare_asset_and_api", True)
        prepare_result = extract_json(entry)
        steps.append({"step": "prepare_asset_and_api", "duration_s": entry["duration_s"],
                      "code_chars": len(first_code), "success": entry["success"]})

        for name in ("build_posts", "build_beams", "build_planks", "build_rails", "build_braces",
                     "build_knee_braces", "build_ironwork", "build_anchors"):
            entry = await client.call_text("execute_blender_code",
                                           {"code": call_code("bpy._ostech02_%s()" % name)}, name, True)
            steps.append({"step": name, "duration_s": entry["duration_s"], "result": extract_json(entry),
                          "success": entry["success"]})
        entry = await client.call_text(
            "execute_blender_code",
            {"code": call_code("bpy._ostech02_create_presentation(samples=32, resolution=(1024, 768))")},
            "create_presentation", True)
        steps.append({"step": "create_presentation", "duration_s": entry["duration_s"],
                      "result": extract_json(entry), "success": entry["success"]})

        entry = await client.call_text(
            "get_scene_info",
            {"fields": ["size", "materials", "topology", "details"], "limit": 40},
            "inspect_scene_info")
        scene_info_text = entry["response_text"]
        steps.append({"step": "inspect_scene_info", "duration_s": entry["duration_s"], "success": entry["success"]})

        look_camera = await client.call_image(
            "look",
            {"mode": "camera", "shading": "rendered", "max_size": 768},
            "look_camera_rendered", [captures_dir / "look_camera_rendered.png"])
        steps.append({"step": "look_camera_rendered", "duration_s": look_camera["duration_s"],
                      "saved_images": look_camera["saved_images"], "success": look_camera["success"]})
        look_angles = await client.call_image(
            "look",
            {"mode": "angles", "target": ["BridgeBay"], "shading": "material",
             "views": ["front", "right", "top", "three_quarter"], "max_size": 640},
            "look_angles_material", [captures_dir / "look_angles_material.png"])
        steps.append({"step": "look_angles_material", "duration_s": look_angles["duration_s"],
                      "saved_images": look_angles["saved_images"], "success": look_angles["success"]})

        entry = await client.call_text(
            "execute_blender_code",
            {"code": call_code("bpy._ostech02_export_delivery(%r, %r)" % (str(glb_path).replace("\\", "/"),
                                                                    str(blend_path).replace("\\", "/")))},
            "export_delivery", True)
        export_result = extract_json(entry)
        steps.append({"step": "export_delivery", "duration_s": entry["duration_s"],
                      "result": export_result, "success": entry["success"]})
        entry = await client.call_text("execute_blender_code",
                                       {"code": call_code("bpy._ostech02_collect_stats()")},
                                       "collect_stats", True)
        stats = extract_json(entry)
        steps.append({"step": "collect_stats", "duration_s": entry["duration_s"], "success": entry["success"]})

    total_seconds = round(time.perf_counter() - started, 4)
    stats["method"] = "B"
    stats["method_description"] = "Live Blender through MCP for Blender 2.6.7 (safe mode, telemetry off)"
    stats["export"] = export_result
    stats["timings"] = steps
    stats["total_seconds"] = total_seconds
    stats["mcp_tools_observed"] = tools
    stats["core_sha256"] = hashlib.sha256(core_source.encode("utf-8")).hexdigest()
    stats["addon_status"] = status_result
    (report_dir / "stats.json").write_text(json.dumps(stats, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    (report_dir / "timing.json").write_text(json.dumps({"method": "B", "total_seconds": total_seconds,
                                                        "steps": steps}, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    (report_dir / "scene_info.txt").write_text(scene_info_text, encoding="utf-8")
    print("OST_TECH_02_B_OK triangles=%d materials=%d bbox_godot=%s total_s=%.3f calls=%d" % (
        stats["triangle_count"], stats["material_count"], stats["bbox_size_godot"],
        total_seconds, len(steps) + 1))
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--python", default=sys.executable, help="Python executable of the MCP-for-Blender venv")
    parser.add_argument("--port", type=int, default=9876)
    args = parser.parse_args()
    return asyncio.run(run(args))


if __name__ == "__main__":
    raise SystemExit(main())
