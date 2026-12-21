#!/usr/bin/env python3
"""Fixture tests for quality_loop_gate.py (no heavy dependency, local captures optional)."""
from __future__ import annotations

import json
from pathlib import Path
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
from quality_loop_gate import THRESHOLDS, godot_check_only, prefilter, validate_contract

HERE = Path(__file__).resolve().parent


def main() -> int:
    failures = []
    contract = json.loads((HERE / "quality_loop_contract.example.json").read_text(encoding="utf-8"))
    if validate_contract(contract):
        failures.append("example contract rejected")
    bad = dict(contract)
    bad["visual_criteria"] = []
    bad["max_iterations"] = 9
    if not validate_contract(bad):
        failures.append("bad contract accepted")

    candidate = None
    cap = Path(r"..\..\..\..\Ostravon-forestry-exp-for01a2\exp_ost_env01\captures")
    results = {}
    # Synthetic images (Pillow) always available
    import numpy as np
    from PIL import Image
    with tempfile.TemporaryDirectory() as td:
        t = Path(td)
        rng = np.random.default_rng(7)
        base = rng.integers(110, 190, size=(120, 160, 3), dtype=np.uint8)
        Image.fromarray(base).save(t / "ref.png")
        Image.fromarray(base).save(t / "same.png")
        changed = base.copy()
        changed[20:70, 30:100] = 20
        Image.fromarray(changed).save(t / "changed.png")
        Image.fromarray(np.zeros_like(base)).save(t / "dark.png")
        Image.fromarray(base[:60]).save(t / "small.png")
        results["identical_to_best"] = prefilter(str(t / "same.png"), str(t / "ref.png"), str(t / "ref.png"), {})
        results["changed_candidate"] = prefilter(str(t / "changed.png"), str(t / "ref.png"), str(t / "ref.png"), {})
        results["budget_iterations"] = prefilter(str(t / "changed.png"), str(t / "ref.png"), str(t / "ref.png"),
                                                {"iterations_used": THRESHOLDS["max_iterations"]})
        results["two_failures"] = prefilter(str(t / "changed.png"), str(t / "ref.png"), str(t / "ref.png"),
                                            {"consecutive_failures": 2})
        results["dark_rejected"] = prefilter(str(t / "dark.png"), str(t / "ref.png"), str(t / "ref.png"), {})
        results["size_rejected"] = prefilter(str(t / "small.png"), str(t / "ref.png"), str(t / "ref.png"), {})
    expected = {"identical_to_best": "STOP_NO_CHANGE", "changed_candidate": "ESCALATE_TO_CRITIC",
                "budget_iterations": "STOP_BUDGET", "two_failures": "STOP_BUDGET",
                "dark_rejected": "REJECT_TECHNICAL", "size_rejected": "REJECT_TECHNICAL"}
    for name, exp in expected.items():
        if results[name]["verdict"] != exp:
            failures.append("%s expected %s got %s" % (name, exp, results[name]["verdict"]))

    godot = r"C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
    project = Path(r"C:\Users\scott\AppData\Local\Temp\opencode\ost-qualif\p2_base")
    if Path(godot).is_file() and (project / "labs" / "construction_compare_ost_tech_02.gd").is_file():
        check = godot_check_only(project, godot, ["labs/construction_compare_ost_tech_02.gd"])
        results["godot_check_only"] = check
        if check["verdict"] != "GODOT_CHECK_OK":
            failures.append("godot check-only failed: %r" % check)
    else:
        results["godot_check_only"] = {"verdict": "SKIPPED", "reason": "godot or project copy absent"}

    print(json.dumps(results, ensure_ascii=False, indent=2)[:1800])
    print("FAILURES:", len(failures), failures[:4])
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
