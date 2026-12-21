#!/usr/bin/env python3
"""Publication gate prototype for Provenance V3 records (stdlib only).

Corrected profiles (Scott decisions, 21/12/2026):
- local_experiment    : minimal traceability; reports known problems. Never blocks on
                        maturity/validations/placeholder. Legally incompatible licences
                        are respected at every profile (block).
- dev_build           : technical compatibility (a failed technical validation blocks;
                        unknown/pending is reported); declared/authorised placeholders are
                        allowed; licence problems are reported, legally incompatible or
                        insufficient licences block.
- fp_internal         : functional assets for the tested scope. Identified placeholders
                        must be explicitly authorised for fp_internal; no L4/L5 maturity
                        requirement; no final artistic validation required. Legally
                        incompatible/insufficient licences block; other licence issues are
                        reported.
- external_publication: compatible licences (no unknown/to_verify/experimental),
                        complete provenance, required validations (technical pass,
                        artistic approved, in_game pass), voice rights, applicable AI
                        disclosure, explicit publication authorisation for external scope.

Internal use is NOT an automatic right to use a legally incompatible component.
Nothing here is wired into CI.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from provenance_v3 import (
    MATURITY_LEVELS,
    PROFILES,
    effective_level,
    migrate_v2_to_v3,
    structural_errors,
)

AI_ORIGINS = {"ai_generated", "ai_generated_human_edited", "human_with_ai_assist", "mixed"}
LEGALLY_INCOMPATIBLE = {"incompatible", "insufficient"}
UNCLEAR_LICENCES = {"unknown", "to_verify", "experimental_only"}
CLEAR_LICENCES = {"compatible", "attribution_required"}


def _as_v3(record: dict) -> tuple[dict, list[str]]:
    if record.get("schema_version") == 3 and "provenance" in record:
        return record, structural_errors(record)
    return migrate_v2_to_v3(record), []


def evaluate_asset(record: dict, profile: str) -> dict:
    if profile not in PROFILES:
        raise ValueError("unknown profile %r" % profile)
    rec, errs = _as_v3(record)
    asset_id = rec.get("asset_id", "<missing>")
    blockers: list[str] = []
    warnings: list[str] = []
    p = rec.get("provenance") or {}
    licence = p.get("licence") or {}
    lic_status = licence.get("status") or "unknown"
    placeholder = p.get("placeholder") or {}
    is_placeholder = placeholder.get("is_placeholder")
    authorised_for = set(placeholder.get("authorized_for") or [])
    declared = p.get("maturity", "unclassified")
    supported, level_reasons = effective_level(p)
    origin = p.get("origin", "unknown")
    disclosure = p.get("disclosure") or {}
    validations = p.get("validations") or {}
    publication = validations.get("publication") or {}
    technical = (validations.get("technical") or {}).get("status", "unknown")
    artistic = (validations.get("artistic") or {}).get("status", "unknown")
    in_game = (validations.get("in_game") or {}).get("status", "unknown")
    external = profile == "external_publication"

    # Structural errors: report always; block only external (legacy v2 is a valid legacy state).
    if errs:
        (blockers if external else warnings).extend(errs)

    # 1. Legally incompatible / insufficient licences block at EVERY profile.
    if lic_status in LEGALLY_INCOMPATIBLE:
        blockers.append("licence status %s is legally incompatible / insufficient (all profiles)" % lic_status)
    elif external and lic_status not in CLEAR_LICENCES:
        blockers.append("external publication requires a cleared licence (status=%s)" % lic_status)
    elif lic_status == "attribution_required" and not (licence.get("notes") or licence.get("refs")):
        (blockers if external else warnings).append("attribution required but no attribution note/ref recorded")
    elif lic_status in UNCLEAR_LICENCES:
        warnings.append("licence status %s is not cleared (reported, not blocking for %s)" % (lic_status, profile))

    # 2. Placeholders.
    if is_placeholder is True:
        if profile == "local_experiment":
            warnings.append("placeholder asset (local experiment)")
        elif profile == "dev_build":
            if "dev_build" not in authorised_for:
                warnings.append("placeholder not explicitly authorised_for dev_build")
        elif profile == "fp_internal":
            if "fp_internal" not in authorised_for:
                blockers.append("placeholder asset is not explicitly authorised for fp_internal")
        else:  # external
            blockers.append("placeholder asset is never allowed for external_publication")
    elif is_placeholder is None:
        (warnings if profile in ("local_experiment", "dev_build", "fp_internal") else blockers).append(
            "placeholder status unknown")

    # 3. Technical compatibility (dev, fp_internal, external).
    if profile in ("dev_build", "fp_internal", "external_publication"):
        if is_placeholder is True and profile != "external_publication":
            if technical == "fail":
                warnings.append("technical validation failed (declared placeholder)")
        elif technical == "fail":
            blockers.append("technical validation failed")
        elif technical in ("unknown", "pending"):
            if external:
                blockers.append("technical validation is %s (required for external publication)" % technical)
            else:
                warnings.append("technical validation is %s" % technical)
        if is_placeholder is not True and technical in ("unknown", "pending") and profile == "dev_build":
            warnings.append("technical compatibility not formally recorded")

    # 4. Maturity / artistic / in-game: only external publication requires them.
    if external:
        need_level = "L5"
        order = {m: i for i, m in enumerate(MATURITY_LEVELS)}
        if order.get(supported, 0) < order[need_level]:
            blockers.append("effective maturity %s < required L5 for external publication" % supported)
        if artistic != "approved":
            blockers.append("artistic validation is %s (required approved for external publication)" % artistic)
        if in_game != "pass":
            blockers.append("in-game validation is %s (required pass for external publication)" % in_game)
    else:
        # Maturity is reported only; never required for local/dev/fp_internal.
        if declared != "unclassified" and declared != supported:
            warnings.append("declared maturity %s differs from supported %s" % (declared, supported))
        elif level_reasons:
            warnings.extend(level_reasons)

    # 5. Publication authorisation (external only; fp_internal no longer requires it).
    if external:
        scope = set(publication.get("scope") or [])
        if publication.get("status") != "authorized":
            blockers.append("publication authorisation is %s" % publication.get("status"))
        elif "external_publication" not in scope:
            blockers.append("publication authorisation does not cover external_publication")
        if not publication.get("by") or not publication.get("date"):
            blockers.append("publication authorisation lacks approver or date")

    # 6. Provenance completeness + AI disclosure + voice rights (external only).
    if external:
        if origin == "unknown":
            blockers.append("origin unknown: provenance incomplete and disclosure cannot be derived")
        if (p.get("tool") or {}).get("id") in (None, "", "unknown"):
            blockers.append("tool unknown: provenance incomplete")
        bucket = disclosure.get("bucket", "unknown")
        if origin in AI_ORIGINS:
            if bucket in ("none", "unknown"):
                blockers.append("AI origin %s without a disclosure bucket" % origin)
            elif bucket == "live_generated" and not disclosure.get("guardrails_ref"):
                blockers.append("live_generated disclosure lacks guardrails_ref")
        elif bucket == "unknown":
            blockers.append("disclosure bucket unknown")
        category = rec.get("category") or p.get("category") or ""
        if category == "audio_voice" or str(asset_id).startswith("voice"):
            vr = p.get("voice_rights")
            if not vr:
                blockers.append("voice asset without voice_rights")
            else:
                if not vr.get("contract_ref") or vr.get("tts_allowed") is not True:
                    blockers.append("voice_rights incomplete (contract_ref / tts_allowed)")
                if vr.get("source") not in ("actor_contract", "stock_licence"):
                    blockers.append("voice source %r not cleared" % vr.get("source"))

    decision = "block" if blockers else ("warn" if warnings else "pass")
    return {
        "asset_id": asset_id,
        "profile": profile,
        "decision": decision,
        "declared_maturity": declared,
        "effective_maturity": supported,
        "origin": origin,
        "licence_status": lic_status,
        "disclosure_bucket": disclosure.get("bucket", "unknown"),
        "blockers": blockers,
        "warnings": warnings,
    }


def evaluate(records: list[dict], profile: str) -> dict:
    results = [evaluate_asset(r, profile) for r in records]
    return {
        "profile": profile,
        "overall": "block" if any(r["decision"] == "block" for r in results) else "pass",
        "blocked": [r["asset_id"] for r in results if r["decision"] == "block"],
        "warned": [r["asset_id"] for r in results if r["decision"] == "warn"],
        "results": results,
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("usage: publication_gate.py <profile> <records.json>  (records: list or single object)")
        return 2
    profile, path = argv[0], Path(argv[1])
    data = json.loads(path.read_text(encoding="utf-8"))
    records = data if isinstance(data, list) else [data]
    report = evaluate(records, profile)
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 1 if report["overall"] == "block" else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
