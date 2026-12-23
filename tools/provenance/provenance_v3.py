#!/usr/bin/env python3
"""Provenance V3 — backward-compatible extension of Asset Factory provenance.json (v1/v2).

Rules:
- v2 top-level keys are preserved untouched.
- New information lives under "provenance".
- Unknown information stays explicitly unknown: nothing is inferred from templates,
  filenames or validation reports during migration.
- No maturity level is assigned automatically ("unclassified").
Stdlib only. Not wired into any CI or production pipeline.
"""
from __future__ import annotations

import copy
import datetime as _dt
import json
import sys
from pathlib import Path

PROVENANCE_V3 = "provenance_v3"

ORIGINS = (
    "human_original",
    "human_with_ai_assist",
    "ai_generated_human_edited",
    "ai_generated",
    "licensed_third_party",
    "mixed",
    "unknown",
)
LICENCE_STATUSES = (
    "compatible",
    "attribution_required",
    "to_verify",
    "experimental_only",
    "incompatible",
    "insufficient",
    "unknown",
)
VALIDATION_STATUSES = ("unknown", "pending", "pass", "fail", "approved", "rejected")
MATURITY_LEVELS = ("unclassified", "L0", "L1", "L2", "L3", "L4", "L5")
DISCLOSURE_BUCKETS = ("unknown", "none", "pre_generated", "live_generated", "marketing")
PROFILES = ("local_experiment", "dev_build", "fp_internal", "external_publication")


def _unknown_validation() -> dict:
    return {"status": "unknown", "by": None, "date": None, "ref": None, "notes": None}


def default_provenance() -> dict:
    return {
        "origin": "unknown",
        "tool": {"id": "unknown", "version": None, "workflow_ref": None, "workflow_sha256": None},
        "models": [],  # [{"id","version","role","licence_ref"}]
        "licence": {"status": "unknown", "refs": [], "notes": None},
        "inputs": [],  # [{"kind","ref","sha256"}]
        "human_modifications": [],  # [{"actor","date","description","before_sha256","after_sha256"}]
        "maturity": "unclassified",
        "validations": {
            "technical": _unknown_validation(),
            "artistic": _unknown_validation(),
            "in_game": _unknown_validation(),
            "publication": {
                "status": "unknown",
                "scope": [],
                "by": None,
                "date": None,
                "conditions": None,
            },
        },
        "disclosure": {"bucket": "unknown", "note": None, "guardrails_ref": None},
        "placeholder": {"is_placeholder": None, "authorized_for": []},
        "voice_rights": None,
        "history": [],
        "unknowns": [],
    }


def migrate_v2_to_v3(record: dict, actor: str = "migration-tool") -> dict:
    """Convert a v1/v2 provenance record into v3 without inventing information."""
    if not isinstance(record, dict):
        raise TypeError("record must be a dict")
    src_version = int(record.get("schema_version", 1))
    if src_version >= 3:
        return copy.deepcopy(record)

    out = copy.deepcopy(record)
    out["schema_version"] = 3
    out.setdefault("version", "unknown")
    prov = default_provenance()
    # Information genuinely present in v2 is carried by keeping top-level keys.
    # Nothing is inferred from "template" or "sha256" lists.
    prov["unknowns"] = [
        "origin",
        "tool.id",
        "tool.version",
        "models",
        "licence.status",
        "human_modifications",
        "maturity",
        "validations.technical",
        "validations.artistic",
        "validations.in_game",
        "validations.publication",
        "disclosure.bucket",
        "placeholder.is_placeholder",
    ]
    today = _dt.date.today().isoformat()
    prov["history"] = [
        {
            "date": today,
            "actor": actor,
            "event": "migrated_v%d_to_v3" % src_version,
            "from": "schema_version=%d" % src_version,
            "to": "schema_version=3",
            "note": "top-level v2 fields preserved; unknown provenance fields left unknown",
        }
    ]
    out["provenance"] = prov
    return out


def effective_level(prov: dict) -> tuple[str, list[str]]:
    """Highest maturity level supported by explicit validations.

    Returns (level, reasons). Never higher than the declared level and never
    inferred beyond recorded validations (fail-closed).
    """
    reasons: list[str] = []
    declared = prov.get("maturity", "unclassified")
    v = prov.get("validations", {}) or {}
    tech = (v.get("technical") or {}).get("status")
    art = (v.get("artistic") or {}).get("status")
    ing = (v.get("in_game") or {}).get("status")
    pub = v.get("publication") or {}
    pub_scope = set(pub.get("scope") or [])
    supported = "unclassified"
    # L0 (placeholder) and L1 (prototype) require no technical/artistic validation.
    if declared in ("L0", "L1"):
        supported = declared
    if tech == "pass":
        supported = "L2"
    if supported == "L2" and art == "approved":
        supported = "L3"
    if supported == "L3" and ing == "pass":
        supported = "L4"
    if supported == "L4" and pub.get("status") == "authorized" and "external_publication" in pub_scope:
        supported = "L5"
    if declared in MATURITY_LEVELS and declared != "unclassified":
        order = {m: i for i, m in enumerate(MATURITY_LEVELS)}
        if order.get(declared, 0) > order.get(supported, 0):
            reasons.append(
                "declared maturity %s exceeds supported level %s (technical=%s artistic=%s in_game=%s publication=%s)"
                % (declared, supported, tech, art, ing, pub.get("status"))
            )
            return supported, reasons
    return supported, reasons


def structural_errors(record: dict) -> list[str]:
    errs: list[str] = []
    if not isinstance(record, dict):
        return ["record is not an object"]
    if not record.get("asset_id"):
        errs.append("missing asset_id")
    if record.get("schema_version") != 3 or "provenance" not in record:
        return errs + ["not a v3 record (legacy v1/v2 must be migrated first)"]
    p = record["provenance"]
    if p.get("origin") not in ORIGINS:
        errs.append("invalid origin: %r" % p.get("origin"))
    if p.get("maturity") not in MATURITY_LEVELS:
        errs.append("invalid maturity: %r" % p.get("maturity"))
    if (p.get("licence") or {}).get("status") not in LICENCE_STATUSES:
        errs.append("invalid licence.status")
    if (p.get("disclosure") or {}).get("bucket") not in DISCLOSURE_BUCKETS:
        errs.append("invalid disclosure.bucket")
    for name in ("technical", "artistic", "in_game"):
        st = ((p.get("validations") or {}).get(name) or {}).get("status")
        if st not in VALIDATION_STATUSES:
            errs.append("invalid validations.%s.status: %r" % (name, st))
    return errs


def _cli(argv: list[str]) -> int:
    if len(argv) != 3 or argv[0] != "migrate":
        print("usage: provenance_v3.py migrate <v2-input.json> <v3-output.json>")
        return 2
    src, dst = Path(argv[1]), Path(argv[2])
    data = json.loads(src.read_text(encoding="utf-8"))
    out = migrate_v2_to_v3(data)
    dst.write_text(json.dumps(out, ensure_ascii=False, indent=2), encoding="utf-8")
    print("migrated %s -> %s (maturity=unclassified, unknowns=%d)" % (src, dst, len(out["provenance"]["unknowns"])))
    return 0


if __name__ == "__main__":
    raise SystemExit(_cli(sys.argv[1:]))
