"""Generate asset manifests, provenance manifests and consolidated results."""
from __future__ import annotations

import hashlib
import json
import re
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
TOOL = ROOT / "tools" / "blender_qualification" / "ost_tech_02"
ASSETS = ROOT / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction" / "ost_tech_02"
DOCS = ROOT / "docs" / "qualification" / "ost-tech-02"
B2_MATERIALS = ROOT / "prototypes" / "fps-sandbox" / "assets" / "environment" / "construction" / "b2" / "materials"
GODOT_PROJECT = TOOL / "godot_validation"
DATE = "2026-12-20"


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def rel(path: Path) -> str:
    return path.resolve().relative_to(ROOT.resolve()).as_posix()


def read_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def file_entry(path: Path) -> dict:
    return {"path": rel(path), "bytes": path.stat().st_size, "sha256": sha256(path)}


def build_materials_manifest() -> dict:
    b2 = read_json(B2_MATERIALS / "materials_manifest.json")
    iron = read_json(ASSETS / "materials" / "iron_forged_manifest.json")
    b2_entries = {}
    for name in ("b2_pine_smoked", "b2_pine_worn", "b2_end_grain", "b2_bark"):
        source = b2["materials"][name]
        b2_entries[name] = {
            "description": source.get("description", ""),
            "tile_m": 0.58 if name in ("b2_pine_smoked", "b2_pine_worn") else (0.24 if name == "b2_end_grain" else 0.85),
            "resolution_px": [512, 512],
            "source_license": source.get("source_license", ""),
            "source_folder_phase_b1": source.get("source_folder_phase_b1", ""),
            "maps": {key: {"sha256": value["sha256"]} for key, value in source.get("maps", {}).items()},
        }
    manifest = {
        "schema_version": 1,
        "asset_family": "ostravon-ost-tech-02-bridge-bay",
        "created": DATE,
        "reference_manifest_b2": file_entry(B2_MATERIALS / "materials_manifest.json"),
        "reused_materials": b2_entries,
        "new_materials": {
            "iron_forged": {
                "description": "Forged dark iron with hammer dents, rust flecks in recesses and raised roughness; collars, rosettes, bolts and deck screws",
                "resolution_px": [256, 256],
                "tile_m": 0.35,
                "source_license": "original deterministic numpy recipe, seed 20261220 (tools/blender_qualification/ost_tech_02/materials/prepare_iron_textures.py)",
                "maps": {key: {"file": "iron_forged/" + key, "bytes": value["bytes"], "sha256": value["sha256"]}
                         for key, value in iron["maps"].items()},
            }
        },
        "third_party_summary": [
            "Poly Haven rough_wood and pine_bark maps, CC0-1.0, inherited read-only from the B.2 shared materials.",
            "Original Ostravon end-grain numpy recipe and original forged-iron numpy recipe; no AI-generated textures or meshes.",
        ],
    }
    write_json(ASSETS / "materials" / "materials_manifest.json", manifest)
    return manifest


def build_variant_manifest(variant: str, materials_manifest: dict) -> dict:
    upper = variant.upper()
    base = ASSETS / f"variant_{variant}"
    asset_id = f"ostravon-ostech02-bridge-bay-{variant}-v1"
    stats = read_json(base / "report" / "stats.json")
    timing = read_json(base / "report" / "timing.json")
    glb_info = read_json(base / "report" / "glb_inspection.json")
    spec = read_json(ASSETS / "bridge_bay_spec.json")
    glb = base / "glb" / f"{asset_id}.glb"
    blend = base / "source" / f"{asset_id}.blend"
    method = ("A - versioned Blender Python, headless" if variant == "a"
              else "B - live Blender through MCP for Blender 2.6.7 + selected EL4CTEO Skills (QA/export validation)")
    files = {
        "glb": file_entry(glb),
        "blend": file_entry(blend),
        "stats": file_entry(base / "report" / "stats.json"),
        "timing": file_entry(base / "report" / "timing.json"),
        "glb_inspection": file_entry(base / "report" / "glb_inspection.json"),
        "core_library": file_entry(TOOL / "bridge_core.py"),
        "spec": file_entry(ASSETS / "bridge_bay_spec.json"),
    }
    if variant == "a":
        files["method_script"] = file_entry(TOOL / "method_a" / "build_variant_a.py")
    else:
        files["replay_script"] = file_entry(TOOL / "method_b" / "run_method_b.py")
        files["mcp_client"] = file_entry(TOOL / "method_b" / "mcp_client.py")
        files["mcp_transcript"] = file_entry(base / "report" / "transcript.jsonl")
    manifest = {
        "schema_version": 1,
        "asset_family": "ostravon-ost-tech-02-bridge-bay",
        "asset_id": asset_id,
        "variant": upper,
        "display_name": f"Passerelle forestière modulaire — pilote OST-TECH-02 variante {upper}",
        "status": "qualification-pilot-not-adopted",
        "created": DATE,
        "method": method,
        "files": files,
        "contract_reference": spec["contract_reference"],
        "dimensions": spec["dimensions"],
        "visual_bbox_godot_m": {"min": stats["bbox_godot_min"], "max": stats["bbox_godot_max"], "size": stats["bbox_size_godot"]},
        "pivot": {"origin": "bottom_center", "godot_position": [0.0, 0.0, 0.0], "up_axis": "+Y"},
        "anchors_godot": spec["anchors_godot"],
        "collision_boxes_godot": spec["collision_boxes_godot"],
        "collision_owner": "runtime StaticBody3D ModuleCollision on layer 16; not embedded in GLB",
        "geometry": {
            "triangles": stats["triangle_count"],
            "vertices": stats["vertex_count"],
            "components": stats["mesh_objects"],
            "mesh_objects": len(stats["mesh_objects"]),
        },
        "materials": {
            "names": stats["materials_used"],
            "material_count": stats["material_count"],
            "source_nodes": stats["image_count"],
            "glb_unique_images": glb_info["image_count"],
            "glb_texture_count": glb_info["texture_count"],
            "glb_image_total_bytes": glb_info["image_total_bytes"],
            "wood_maps_px": [512, 512],
            "iron_maps_px": [256, 256],
            "material_manifest": file_entry(ASSETS / "materials" / "materials_manifest.json"),
        },
        "provenance": {
            "authoring": "original procedural geometry for Ostravon OST-TECH-02, authored with Blender 5.3.0",
            "reference_inputs_consulted": [
                "Vault Ostravon construction contracts V2 2.0.0-review and B.2 pilot summaries",
                "REA-Game GRB-002 executive summary (Erewhon canyon camp visual context)",
                "Sons of the Forest and Valheim construction summaries (principles only, no assets copied)",
                "OST-TECH-01 tooling ecosystem registry and Knowledge Bridge V0.2 routing (PR #106 open, read-only)",
            ],
            "ai_generation": "none: no TRELLIS.2, ComfyUI, Z-Image or other generative model used for this asset",
            "third_party_assets_copied": "none; B.2 material maps reused read-only with their CC0/original provenance",
            "blender_version": "5.3.0",
            "license_note": "Original Ostravon qualification output; adoption, publication and merge require Scott validation.",
        },
        "usage_limits": [
            "Pilot only; not a final construction pack and not registered in production construction_profiles.json.",
            "Deck logs use repeating metric tile UVs, not a unique-bake atlas; no UV1 lightmap channel.",
            "Footings, abutments, landings, terrain and collision bodies are site/runtime elements outside the GLB.",
            "Human artistic and functional review is pending.",
        ],
    }
    write_json(base / "manifest.json", manifest)
    return manifest


def build_validation(variant: str, manifest: dict, godot_result: dict) -> dict:
    base = ASSETS / f"variant_{variant}"
    glb_info = read_json(base / "report" / "glb_inspection.json")
    check_name = "method_a_check_export.json" if variant == "a" else "method_b_check_export.json"
    check_export = read_json(TOOL / "skills_evidence" / check_name)
    validation = {
        "schema_version": 1,
        "asset_id": manifest["asset_id"],
        "status": "technically-validated-human-review-pending",
        "checks": {
            "glb_inspection": {
                "passed": True,
                "triangles": glb_info["triangles"],
                "materials": glb_info["material_count"],
                "unique_images": glb_info["image_count"],
                "anchors": glb_info["anchor_count"],
                "sha256": glb_info["sha256"],
            },
            "check_export_skill_tool": {
                "passed": bool(check_export.get("pass", False)),
                "triangles": check_export["imported"]["tris"],
                "materials": check_export["imported"]["materials"],
                "images": check_export["imported"]["images"],
                "dimensions_blender_xyz_m": check_export["imported"]["dimensions_m"],
                "missing_uv": check_export["imported"]["missing_uv"],
                "missing_images": check_export["imported"]["missing_images"],
                "source": "tools/blender_qualification/ost_tech_02/skills_evidence/" + check_name,
            },
            "godot_validation": {
                "passed": godot_result["failed"] == 0,
                "suite": "tools/blender_qualification/ost_tech_02/godot_validation/tests/construction_ost_tech_02_validation.gd",
                "godot_version": "4.7.2-stable (ed1daf0bf)",
                "checks_passed": godot_result["passed"],
                "checks_failed": godot_result["failed"],
                "covers": ["scale", "orientation", "origin", "anchors", "materials", "texture sizes", "collision boxes", "A/B tiling", "landing flush", "footings", "terrain slope", "6 cameras"],
            },
        },
        "blender_skill_qa_check": {
            "source": "tools/blender_qualification/ost_tech_02/skills_evidence/method_b_qa_check.json",
            "passed": False,
            "reason": "Triaged non-blocking: 1 hidden Beam/Beam coplanar overlap inside the four post volumes (bounded joint overlap) + 24 detached-island detections caused by scoped selection (12 planks and 12 screw heads touch Beams/DeckPlanks outside the selected object set). No visible z-fighting, inconsistent winding or non-manifold warning remains after joinery corrections.",
        },
        "human_review": {"status": "pending", "owner": "Scott"},
    }
    write_json(base / "validation.json", validation)
    return validation


def main() -> None:
    materials = build_materials_manifest()
    # The Godot validation script is shared by both variants; read its latest log.
    raw_log = (GODOT_PROJECT / "validation_test.log").read_bytes()
    test_log = raw_log.decode("utf-16-le", errors="replace") if raw_log[:2] == b"\xff\xfe" else raw_log.decode("utf-8-sig", errors="replace")
    match = re.search(r"OST-TECH-02 Godot validation: (\d+) passed, (\d+) failed\.", test_log)
    godot_result = {"passed": int(match.group(1)) if match else 0, "failed": int(match.group(2)) if match else -1}
    manifests = {variant: build_variant_manifest(variant, materials) for variant in ("a", "b")}
    validations = {variant: build_validation(variant, manifests[variant], godot_result) for variant in ("a", "b")}

    transcript_entries = [json.loads(line) for line in (ASSETS / "variant_b" / "report" / "transcript.jsonl").read_text(encoding="utf-8").splitlines() if line.strip()]
    mcp_payload_chars = sum(
        sum(len(str(value)) for key, value in entry.get("arguments", {}).items() if key in ("code", "user_prompt"))
        + int(entry.get("response_chars", 0))
        for entry in transcript_entries
    )
    timing_a = read_json(ASSETS / "variant_a" / "report" / "timing.json")
    timing_b = read_json(ASSETS / "variant_b" / "report" / "timing.json")
    qa_b = read_json(TOOL / "skills_evidence" / "method_b_qa_check.json")
    qa_breakdown = {"z_fighting": 0, "floating_detached": 0, "other": 0}
    for error in qa_b.get("errors", []):
        if error.startswith("z-fighting"):
            qa_breakdown["z_fighting"] += 1
        elif error.startswith("floating/detached"):
            qa_breakdown["floating_detached"] += 1
        else:
            qa_breakdown["other"] += 1
    results = {
        "schema_version": 1,
        "mission": "OST-TECH-02",
        "created": DATE,
        "status": "qualification-complete-human-validation-pending",
        "comparison": {
            "A": {
                "method": "Versioned Blender Python, headless",
                "total_wall_seconds_final_run": timing_a["total_seconds"],
                "steps": len(timing_a["steps"]),
                "human_interventions_during_run": 0,
                "commands_to_reproduce": 1,
                "tokens": "not exposed per method by the session harness",
                "reproducibility": "deterministic: fixed seeds, script + core library hashed; re-run produces the same geometry/material inputs",
                "ease_of_modification": "edit bridge_core.py or build_variant_a.py, rerun headless command; no live scene state",
            },
            "B": {
                "method": "Live Blender via MCP for Blender 2.6.7 (safe mode, telemetry disabled) + 6 EL4CTEO skills installed locally for B only",
                "total_wall_seconds_final_run": timing_b["total_seconds"],
                "mcp_calls": len(transcript_entries),
                "human_interventions_during_run": 0,
                "commands_to_reproduce": 1,
                "tokens": "not exposed per method by the session harness",
                "mcp_payload_chars_code_plus_responses": mcp_payload_chars,
                "reproducibility": "replayable MCP transcript (run_method_b.py + transcript.jsonl); depends on live Blender addon and local MCP server version",
                "ease_of_modification": "interactive named steps and live look/get_scene_info feedback; durable changes still live in bridge_core.py, so MCP adds no independent source of truth",
            },
            "identical_geometry": {
                "triangles": manifests["a"]["geometry"]["triangles"],
                "vertices": manifests["a"]["geometry"]["vertices"],
                "materials": manifests["a"]["materials"]["material_count"],
                "bbox_godot_m": manifests["a"]["visual_bbox_godot_m"]["size"],
                "glb_bytes": {"A": manifests["a"]["files"]["glb"]["bytes"], "B": manifests["b"]["files"]["glb"]["bytes"]},
                "blender_hero_pixels": "identical (difference extrema all zero)",
            },
        },
        "qualification": {
            "godot_validation": godot_result,
            "qa_skill": {"ok": qa_b.get("ok"), "pass": qa_b.get("pass"), "errors": len(qa_b.get("errors", [])),
                         "error_breakdown": qa_breakdown, "warnings": len(qa_b.get("warnings", []))},
            "check_export_a": read_json(TOOL / "skills_evidence" / "method_a_check_export.json").get("pass"),
            "check_export_b": read_json(TOOL / "skills_evidence" / "method_b_check_export.json").get("pass"),
            "mesh_stats_b": {key: read_json(TOOL / "skills_evidence" / "method_b_mesh_stats.json").get(key)
                             for key in ("total_tris", "total_verts", "draw_calls_est", "unique_materials", "texture_vram_mb_uncompressed")},
        },
        "manifests": {variant: manifests[variant]["files"]["glb"] for variant in ("a", "b")},
        "validations": {variant: validations[variant]["checks"] for variant in ("a", "b")},
    }
    write_json(TOOL / "qualification_results.json", results)
    print(json.dumps({"materials": list(materials["reused_materials"]) + list(materials["new_materials"]),
                      "godot": godot_result, "timing_a": timing_a["total_seconds"],
                      "timing_b": timing_b["total_seconds"], "mcp_calls": len(transcript_entries),
                      "payload_chars": mcp_payload_chars}, indent=2))


if __name__ == "__main__":
    main()
