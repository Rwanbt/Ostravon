#!/usr/bin/env python3
"""Quality Loop V0.1 — deterministic guard-rails (evolution 0.2, 2026-12-21).

Evolved from the qualified prototype prefilter_gate.py. No framework, no LLM call,
no new lab: this module only adds zero-token checks to the existing Quality Loop.

It never declares artistic/human validation. It decides whether an iteration is
worth a bounded critique / captures or must stop:
  STOP_NO_CHANGE      candidate is perceptually identical to previous best/reference
  STOP_BUDGET         max iterations reached or two failures in a row
  STOP_STAGNATION     same change class failed twice; switch mechanism or ask human
  REJECT_TECHNICAL    invalid image (too dark / clipped / size mismatch)
  ESCALATE_TO_CRITIC  difference worth a bounded, optional human/AI review

A visible difference is NOT an improvement.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

THRESHOLDS = {
    "min_mean_luma": 12.0,
    "max_saturated_ratio": 0.35,
    "min_change_ratio_vs_best": 0.002,
    "min_change_ratio_vs_ref": 0.002,
    "max_iterations": 3,
    "max_consecutive_failures": 2,
}

REQUIRED_CRITERIA_FIELDS = ("goal", "visual_criteria", "technical_invariants", "acceptance_rule",
                            "max_iterations", "human_validator")


def validate_contract(contract: dict) -> list[str]:
    """Pre-intervention success contract: must be written before any cycle."""
    errors = []
    for field in REQUIRED_CRITERIA_FIELDS:
        value = contract.get(field)
        if value in (None, "", [], {}):
            errors.append("missing contract field: %s" % field)
    if not isinstance(contract.get("visual_criteria"), list) or len(contract.get("visual_criteria", [])) < 2:
        errors.append("visual_criteria must list at least two observable criteria")
    if not isinstance(contract.get("technical_invariants"), list) or not contract.get("technical_invariants"):
        errors.append("technical_invariants must list at least one non-regression check")
    budget = contract.get("max_iterations")
    if not isinstance(budget, int) or not (1 <= budget <= THRESHOLDS["max_iterations"]):
        errors.append("max_iterations must be an integer in 1..%d" % THRESHOLDS["max_iterations"])
    if contract.get("attempt_strategy_change_after_failures", 2) != 2:
        errors.append("attempt_strategy_change_after_failures must be 2")
    return errors


def initial_proof(path: str | Path) -> dict:
    """Hash the frozen reference/baseline used as initial proof of the loop."""
    p = Path(path)
    return {"path": p.name, "kind": "file" if p.is_file() else ("dir" if p.is_dir() else "missing"),
            "sha256": _sha(p) if p.is_file() else None}


def _sha(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def _load_rgb(path: str):
    import numpy as np
    from PIL import Image
    return np.asarray(Image.open(path).convert("RGB"), dtype=np.int16)


def prefilter(candidate_path: str, reference_path: str, best_path: str | None, state: dict | None = None) -> dict:
    import numpy as np
    state = state or {}
    reference = _load_rgb(reference_path)
    best = _load_rgb(best_path) if best_path else reference
    candidate = _load_rgb(candidate_path)
    checks: dict[str, object] = {}
    blockers: list[str] = []
    if candidate.shape != reference.shape or candidate.shape != best.shape:
        return {"verdict": "REJECT_TECHNICAL", "blockers": ["image_size_mismatch"],
                "checks": {"candidate": list(candidate.shape), "reference": list(reference.shape), "best": list(best.shape)}}

    gray = candidate.mean(axis=2)
    luma = float(gray.mean())
    saturated = float(((candidate <= 2).all(axis=2) | (candidate >= 253).all(axis=2)).mean())
    checks["candidate_sha256"] = hashlib.sha256(candidate.tobytes()).hexdigest()
    checks["best_sha256"] = hashlib.sha256(best.tobytes()).hexdigest()
    checks["mean_luma"] = round(luma, 3)
    checks["saturated_ratio"] = round(saturated, 4)
    if luma < THRESHOLDS["min_mean_luma"]:
        blockers.append("too_dark")
    if saturated > THRESHOLDS["max_saturated_ratio"]:
        blockers.append("overexposed_or_clipped")

    def change_ratio(a, b):
        d = np.abs(a - b).max(axis=2)
        return float((d > 8).mean()), float(d.mean())

    ch_best, mad_best = change_ratio(candidate, best)
    ch_ref, mad_ref = change_ratio(candidate, reference)
    checks["pixels_changed_vs_best"] = round(ch_best, 5)
    checks["pixels_changed_vs_reference"] = round(ch_ref, 5)
    checks["mean_abs_diff_vs_best"] = round(mad_best, 3)
    checks["mean_abs_diff_vs_reference"] = round(mad_ref, 3)

    iterations = int(state.get("iterations_used", 0))
    failures = int(state.get("consecutive_failures", 0))
    if iterations >= THRESHOLDS["max_iterations"]:
        return {"verdict": "STOP_BUDGET", "blockers": ["max_iterations_reached"], "checks": checks}
    if failures >= THRESHOLDS["max_consecutive_failures"]:
        return {"verdict": "STOP_BUDGET", "blockers": ["two_failures_stop_rule"], "checks": checks}
    if blockers:
        return {"verdict": "REJECT_TECHNICAL", "blockers": blockers, "checks": checks}
    if ch_best < THRESHOLDS["min_change_ratio_vs_best"] and ch_ref < THRESHOLDS["min_change_ratio_vs_ref"]:
        return {"verdict": "STOP_NO_CHANGE", "blockers": ["no_perceptible_change_vs_best_and_reference"], "checks": checks}
    if ch_best < THRESHOLDS["min_change_ratio_vs_best"]:
        return {"verdict": "STOP_NO_CHANGE", "blockers": ["no_perceptible_change_vs_previous_best"], "checks": checks}
    return {"verdict": "ESCALATE_TO_CRITIC", "blockers": [], "checks": checks}


def godot_check_only(project_root: str | Path, godot: str, scripts: list[str], timeout: int = 120) -> dict:
    """Deterministic Godot prefilter: --check-only on scripts + proof that no script changed."""
    root = Path(project_root)
    before = {s: _sha(root / s) if (root / s).is_file() else None for s in scripts}
    results = []
    for script in scripts:
        res_script = script.replace("\\", "/")
        cmd = [godot, "--headless", "--path", str(root), "--check-only", "--script", "res://" + res_script]
        try:
            done = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)
            results.append({"script": res_script, "exit": done.returncode, "ok": done.returncode == 0,
                            "stderr_tail": (done.stderr or "").strip()[-300:]})
        except (OSError, subprocess.TimeoutExpired) as error:
            results.append({"script": res_script, "exit": -1, "ok": False, "stderr_tail": str(error)})
    after = {s: _sha(root / s) if (root / s).is_file() else None for s in scripts}
    unchanged = before == after
    verdict = "GODOT_CHECK_OK" if all(r["ok"] for r in results) and unchanged else \
        ("GODOT_SCRIPT_MODIFIED_DURING_TESTS" if not unchanged else "GODOT_CHECK_FAILED")
    return {"verdict": verdict, "scripts_unchanged": unchanged, "results": results}


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Quality Loop V0.1 deterministic gate")
    sub = parser.add_subparsers(dest="command", required=True)
    pf = sub.add_parser("prefilter", help="Compare reference/best/candidate captures (zero token)")
    pf.add_argument("reference")
    pf.add_argument("best")
    pf.add_argument("candidate")
    pf.add_argument("--state", default="{}", help="JSON state: iterations_used, consecutive_failures")
    gc = sub.add_parser("godot-check", help="Godot --check-only prefilter with script-immutability proof")
    gc.add_argument("project_root")
    gc.add_argument("godot")
    gc.add_argument("scripts", nargs="+")
    ct = sub.add_parser("check-contract", help="Validate a pre-intervention success contract")
    ct.add_argument("contract")
    args = parser.parse_args(argv)
    if args.command == "prefilter":
        print(json.dumps(prefilter(args.candidate, args.reference, args.best, json.loads(args.state)), ensure_ascii=False, indent=2))
        return 0
    if args.command == "godot-check":
        out = godot_check_only(args.project_root, args.godot, args.scripts)
        print(json.dumps(out, ensure_ascii=False, indent=2))
        return 0 if out["verdict"] == "GODOT_CHECK_OK" else 1
    contract = json.loads(Path(args.contract).read_text(encoding="utf-8"))
    errors = validate_contract(contract)
    print(json.dumps({"ok": not errors, "errors": errors}, ensure_ascii=False))
    return 0 if not errors else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
