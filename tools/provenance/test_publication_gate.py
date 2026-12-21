#!/usr/bin/env python3
"""Fixture tests for Provenance V3 migration + publication gate (isolated copies)."""
from __future__ import annotations

import copy
import json
import os
from pathlib import Path

from provenance_v3 import effective_level, migrate_v2_to_v3, structural_errors
from publication_gate import PROFILES, evaluate, evaluate_asset

HERE = Path(__file__).resolve().parent
OUT = HERE / "results"
OUT.mkdir(exist_ok=True)

# A real v2-shaped record (structure copied from Asset Factory provenance.json v2).
V2_SAMPLE = {
    "schema_version": 2,
    "asset_id": "sample-industrial-axe",
    "template": "TRELLIS.2 Preview 512 with Z-Image-Turbo and BiRefNet",
    "installation": {"note": "local paths omitted in fixture"},
    "duration_seconds": {"image": 24.68, "trellis": 33.09},
    "sha256": {"model.glb": "0" * 64, "validation.json": "1" * 64},
}


def base_v3(asset_id: str, maturity: str = "unclassified") -> dict:
    rec = migrate_v2_to_v3(copy.deepcopy(V2_SAMPLE))
    rec["asset_id"] = asset_id
    p = rec["provenance"]
    p["maturity"] = maturity
    return rec


def full(rec: dict, *, origin="ai_generated_human_edited", licence="compatible", disclosure="pre_generated",
         level="L5", placeholder=False, category="mesh", voice=None) -> dict:
    p = rec["provenance"]
    p["origin"] = origin
    p["tool"] = {"id": "comfyui", "version": "0.48.2", "workflow_ref": "sources/image.api.json", "workflow_sha256": "2" * 64}
    p["models"] = [{"id": "z-image-turbo", "version": "int8_convrot", "role": "image", "licence_ref": "kb:z-image-turbo"}]
    p["licence"] = {"status": licence, "refs": ["kb:trellis2", "kb:z-image-turbo"], "notes": "notice kept" if licence == "attribution_required" else None}
    p["human_modifications"] = [{"actor": "artist", "date": "2026-12-20", "description": "retopology + UV", "before_sha256": None, "after_sha256": None}]
    p["placeholder"] = {"is_placeholder": placeholder, "authorized_for": ["dev_build"] if placeholder else []}
    p["disclosure"] = {"bucket": disclosure, "note": None, "guardrails_ref": None}
    p["voice_rights"] = voice
    p["category"] = category
    vals = p["validations"]
    order = {"unclassified": 0, "L0": 0, "L1": 1, "L2": 2, "L3": 3, "L4": 4, "L5": 5}
    rank = order[level]
    vals["technical"] = {"status": "pass" if rank >= 2 else "pending", "by": "auto", "date": "2026-12-20", "ref": "validation.json", "notes": None}
    vals["artistic"] = {"status": "approved" if rank >= 3 else "pending", "by": "art-owner", "date": "2026-12-20", "ref": None, "notes": None}
    vals["in_game"] = {"status": "pass" if rank >= 4 else "pending", "by": "reviewer", "date": "2026-12-20", "ref": None, "notes": None}
    vals["publication"] = {"status": "authorized" if rank >= 5 else "pending",
                           "scope": ["fp_internal", "external_publication"] if rank >= 5 else [],
                           "by": "approver" if rank >= 5 else None, "date": "2026-12-20" if rank >= 5 else None,
                           "conditions": None}
    p["maturity"] = level
    p["unknowns"] = []
    return rec


def build_fixtures() -> dict:
    fx = {}
    # F0: unmigrated v2 legacy record
    fx["legacy_v2_axe"] = copy.deepcopy(V2_SAMPLE)
    # F1: migrated v2 (everything unknown, unclassified)
    fx["migrated_v2_unknown"] = migrate_v2_to_v3(copy.deepcopy(V2_SAMPLE))
    # F2: declared placeholder authorised for dev
    r = base_v3("placeholder-rock", "L0")
    r["provenance"]["placeholder"] = {"is_placeholder": True, "authorized_for": ["dev_build"]}
    r["provenance"]["licence"] = {"status": "compatible", "refs": [], "notes": None}
    r["provenance"]["origin"] = "ai_generated"
    fx["placeholder_authorized_dev"] = r
    # F3: same placeholder but NOT authorised
    r2 = copy.deepcopy(r); r2["asset_id"] = "placeholder-unauthorized"; r2["provenance"]["placeholder"]["authorized_for"] = []
    fx["placeholder_unauthorized"] = r2
    # F4: blocking licence (e.g. non-commercial weights)
    fx["blocked_licence"] = full(base_v3("bad-licence-prop", "L4"), licence="incompatible", level="L4")
    # F5: unknown licence (explicitly unknown)
    fx["unknown_licence"] = full(base_v3("unknown-licence-prop", "L4"), licence="unknown", level="L4")
    # F6: supported L4 asset with fp_internal authorisation (valid for fp_internal, not external)
    r = full(base_v3("ingame-proto", "L4"), level="L4")
    r["provenance"]["validations"]["publication"] = {"status": "authorized", "scope": ["fp_internal"], "by": "approver", "date": "2026-12-21", "conditions": "internal only"}
    fx["fp_internal_ready"] = r
    # F7: declared L5 but validations only support L2 (inconsistency must be caught)
    r = full(base_v3("overclaimed", "L5"), level="L2")
    r["provenance"]["maturity"] = "L5"
    fx["overclaimed_maturity"] = r
    # F8: complete external asset (AI-assisted, pre-generated disclosure)
    fx["external_ready"] = full(base_v3("finished-prop", "L5"), level="L5")
    # F9: voice asset with missing voice rights
    r = full(base_v3("voice-warning", "L5"), level="L5", category="audio_voice")
    fx["voice_missing_rights"] = r
    # F10: voice asset with cleared contract
    r2 = copy.deepcopy(r); r2["asset_id"] = "voice-cleared"
    r2["provenance"]["voice_rights"] = {"voice_id": "actor-01", "source": "actor_contract", "contract_ref": "CTR-2026-01", "tts_allowed": True, "scope": "ping", "expiry": "2027-12-31", "consent_status": "signed"}
    fx["voice_cleared"] = r2
    # F11: AI-origin asset without disclosure bucket -> external blocked
    r = full(base_v3("no-disclosure", "L5"), level="L5")
    r["provenance"]["disclosure"] = {"bucket": "none", "note": None, "guardrails_ref": None}
    fx["ai_without_disclosure"] = r
    # F12: placeholder explicitly authorised for fp_internal (no technical validation yet)
    r = base_v3("placeholder-fp", "L0")
    r["provenance"]["placeholder"] = {"is_placeholder": True, "authorized_for": ["fp_internal"]}
    r["provenance"]["licence"] = {"status": "compatible", "refs": [], "notes": None}
    r["provenance"]["origin"] = "ai_generated"
    fx["placeholder_authorized_fp"] = r
    # F13: functional asset, technical pass only, no artistic / in-game / publication authorisation
    r = full(base_v3("functional-no-artistic", "L2"), level="L2")
    fx["functional_no_artistic"] = r
    return fx


EXPECTED = {
    # asset: {profile: expected decision} — corrected profiles (21/12/2026, Scott decisions)
    "legacy_v2_axe": {"local_experiment": "warn", "dev_build": "warn", "fp_internal": "warn", "external_publication": "block"},
    "migrated_v2_unknown": {"local_experiment": "warn", "dev_build": "warn", "fp_internal": "warn", "external_publication": "block"},
    "placeholder_authorized_dev": {"local_experiment": "warn", "dev_build": "pass", "fp_internal": "block", "external_publication": "block"},
    "placeholder_unauthorized": {"local_experiment": "warn", "dev_build": "warn", "fp_internal": "block", "external_publication": "block"},
    "blocked_licence": {"local_experiment": "block", "dev_build": "block", "fp_internal": "block", "external_publication": "block"},
    "unknown_licence": {"local_experiment": "warn", "dev_build": "warn", "fp_internal": "warn", "external_publication": "block"},
    "fp_internal_ready": {"local_experiment": "pass", "dev_build": "pass", "fp_internal": "pass", "external_publication": "block"},
    "overclaimed_maturity": {"local_experiment": "warn", "dev_build": "warn", "fp_internal": "warn", "external_publication": "block"},
    "external_ready": {"local_experiment": "pass", "dev_build": "pass", "fp_internal": "pass", "external_publication": "pass"},
    "voice_missing_rights": {"local_experiment": "pass", "dev_build": "pass", "fp_internal": "pass", "external_publication": "block"},
    "voice_cleared": {"local_experiment": "pass", "dev_build": "pass", "fp_internal": "pass", "external_publication": "pass"},
    "ai_without_disclosure": {"local_experiment": "pass", "dev_build": "pass", "fp_internal": "pass", "external_publication": "block"},
    "placeholder_authorized_fp": {"local_experiment": "warn", "dev_build": "warn", "fp_internal": "pass", "external_publication": "block"},
    "functional_no_artistic": {"local_experiment": "pass", "dev_build": "pass", "fp_internal": "pass", "external_publication": "block"},
}


def main() -> int:
    fixtures = build_fixtures()
    failures = 0
    table = []
    for name, rec in fixtures.items():
        errs = structural_errors(rec) if name != "legacy_v2_axe" else ["legacy v2 (not migrated)"]
        row = {"fixture": name, "structural_errors": errs, "profiles": {}}
        for profile in PROFILES:
            res = evaluate_asset(rec, profile)
            exp = EXPECTED[name][profile]
            ok = res["decision"] == exp
            if not ok:
                failures += 1
            row["profiles"][profile] = {"decision": res["decision"], "expected": exp, "ok": ok,
                                        "effective_maturity": res["effective_maturity"],
                                        "declared_maturity": res["declared_maturity"],
                                        "blockers": res["blockers"], "warnings": res["warnings"]}
        table.append(row)

    # effective_level consistency spot checks
    saved = fixtures["overclaimed_maturity"]["provenance"]
    lvl, reasons = effective_level(saved)
    assert lvl == "L2" and reasons, (lvl, reasons)

    # evaluate() aggregate check
    agg = evaluate([fixtures["external_ready"], fixtures["placeholder_authorized_dev"]], "dev_build")
    assert agg["overall"] == "pass", agg
    agg2 = evaluate([fixtures["external_ready"], fixtures["placeholder_authorized_dev"]], "external_publication")
    assert agg2["overall"] == "block" and agg2["blocked"] == ["placeholder-rock"], agg2

    result = {"all_fixtures_as_expected": failures == 0, "failures": failures, "fixtures": table}
    (OUT / "gate_results.json").write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    (OUT / "migration_sample.json").write_text(json.dumps(fixtures["migrated_v2_unknown"], ensure_ascii=False, indent=2), encoding="utf-8")

    for row in table:
        cells = " | ".join(row["profiles"][p]["decision"] for p in PROFILES)
        print("%-28s %s" % (row["fixture"], cells))
    print("FAILURES:", failures)
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
