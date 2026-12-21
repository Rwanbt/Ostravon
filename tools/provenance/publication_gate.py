#!/usr/bin/env python3
"""Publication gate prototype for Provenance V3 records (stdlib only).

Profiles, from permissive to strict:
- local_experiment    : never blocks; reports only.
- dev_build           : blocks only on declared-blocking licences; declared placeholders
                        authorised for dev are allowed; unknown values are warnings.
- fp_internal         : non-placeholder assets need supported level >= L4, known/allowed
                        licence, technical+artistic+in_game validations passing and
                        publication authorisation scope including fp_internal.
- external_publication: supported level L5, full validations, publication authorisation for
                        external_publication, AI origin requires a disclosure bucket, voice
                        assets require voice_rights, placeholders never allowed.

Nothing here is wired into CI. Unknown = fail-closed for fp_internal/external only.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from provenance_v3 import (
    LICENCE_STATUSES,
    MATURITY_LEVELS,
    PROFILES,
    effective_level,
    migrate_v2_to_v3,
    structural_errors,
)

AI_ORIGINS = {"ai_generated", "ai_generated_human_edited", "human_with_ai_assist", "mixed"}
BLOCKING_LICENCES = {"incompatible", "insufficient"}
UNKNOWN_LICENCES = {"unknown", "to_verify", "experimental_only"}

REQUIRED_LEVEL = {
    "local_experiment": None,
    "dev_build": None,
    "fp_internal": "L4",
    "external_publication": "L5",
}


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
    lic_status = ((p.get("licence") or {}).get("status")) or "unknown"
    placeholder = p.get("placeholder") or {}
    is_placeholder = placeholder.get("is_placeholder")
    authorised_for = set(placeholder.get("authorized_for") or [])
    declared = p.get("maturity", "unclassified")
    supported, level_reasons = effective_level(p)
    origin = p.get("origin", "unknown")
    disclosure = p.get("disclosure") or {}
    publication = (p.get("validations") or {}).get("publication") or {}
    v = p.get("validations") or {}

    if errs:
        (warnings if profile in ("local_experiment", "dev_build") else blockers).extend(errs)

    strict = profile in ("fp_internal", "external_publication")

    # 1. Placeholders
    if is_placeholder is True:
        if profile == "local_experiment":
            pass
        elif profile == "dev_build":
            if profile not in authorised_for:
                warnings.append("placeholder not explicitly authorised_for dev_build")
        else:
            if profile not in authorised_for:
                blockers.append("placeholder asset is not authorised for %s" % profile)
    elif is_placeholder is None:
        (blockers if strict else warnings).append("placeholder status unknown")

    # 2. Licence
    if lic_status in BLOCKING_LICENCES:
        if profile != "local_experiment":
            blockers.append("licence status %s is blocking" % lic_status)
    elif lic_status == "attribution_required":
        if not (p.get("licence") or {}).get("notes") and not (p.get("licence") or {}).get("refs"):
            (blockers if strict else warnings).append("attribution required but no attribution note/ref recorded")
    elif lic_status in UNKNOWN_LICENCES:
        if profile != "local_experiment":
            (blockers if strict else warnings).append("licence status %s is not cleared" % lic_status)

    # 3. Maturity and independent validations
    need = REQUIRED_LEVEL[profile]
    order = {m: i for i, m in enumerate(MATURITY_LEVELS)}
    if need is not None and is_placeholder is not True:
        if order.get(supported, 0) < order[need]:
            blockers.append("effective maturity %s < required %s for %s" % (supported, need, profile))
    if level_reasons:
        (blockers if strict else warnings).extend(level_reasons)
    if declared != "unclassified" and declared != supported:
        warnings.append("declared maturity %s differs from supported %s" % (declared, supported))

    if strict:
        for name in ("technical", "artistic", "in_game"):
            st = (v.get(name) or {}).get("status", "unknown")
            ok = st in ("pass", "approved")
            if not ok:
                blockers.append("validation %s is %s" % (name, st))

    # 4. Publication authorisation
    pub_scope = set(publication.get("scope") or [])
    if profile == "external_publication":
        if publication.get("status") != "authorized":
            blockers.append("publication authorisation is %s" % publication.get("status"))
        elif "external_publication" not in pub_scope:
            blockers.append("publication authorisation does not cover external_publication")
        if not publication.get("by") or not publication.get("date"):
            blockers.append("publication authorisation lacks approver or date")
    elif profile == "fp_internal":
        if publication.get("status") != "authorized" or "fp_internal" not in pub_scope:
            blockers.append("no publication authorisation covering fp_internal")

    # 5. AI disclosure (only matters for external publication)
    bucket = disclosure.get("bucket", "unknown")
    external = profile == "external_publication"
    if external and origin in AI_ORIGINS:
        if bucket in ("none", "unknown"):
            blockers.append("AI origin %s without a disclosure bucket" % origin)
        if bucket == "live_generated" and not disclosure.get("guardrails_ref"):
            blockers.append("live_generated disclosure lacks guardrails_ref")
    elif external and origin == "unknown":
        blockers.append("origin unknown: cannot derive disclosure")

    # 6. Voice rights (external publication only)
    cat = rec.get("category") or (p.get("category")) or ""
    if external and (cat == "audio_voice" or str(asset_id).startswith("voice")):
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
        "disclosure_bucket": bucket,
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
    if len(argv) != 3:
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
