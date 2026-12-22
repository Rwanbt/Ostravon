#!/usr/bin/env python3
"""Fixture tests for quality_loop_review.py (blind packets, adjudication, registry, stop rules)."""
from __future__ import annotations

import json
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import quality_loop_review as qlr  # noqa: E402
from quality_loop_gate import validate_contract  # noqa: E402

FAILURES: list[str] = []


def expect(condition: bool, label: str) -> None:
    if not condition:
        FAILURES.append(label)


def contract(max_iterations: int = 3) -> dict:
    return {
        "loop_id": "fixture-loop", "goal": "fixture", "visual_criteria": ["critere A", "critere B"],
        "technical_invariants": ["dimensions"], "acceptance_rule": "visible gain, no regression",
        "max_iterations": max_iterations, "attempt_strategy_change_after_failures": 2, "human_validator": "humain",
    }


def make_images(root: Path) -> tuple[Path, Path, Path]:
    target, parent, candidate = root / "target.png", root / "parent.png", root / "candidate.png"
    target.write_bytes(b"TARGET-frozen")
    parent.write_bytes(b"PARENT-v1")
    candidate.write_bytes(b"CANDIDATE-v2")
    return target, parent, candidate


def new_loop(root: Path, max_iterations: int = 3) -> Path:
    loop = root / f"loop-{max_iterations}"
    contract_path = root / "contract.json"
    contract_path.write_text(json.dumps(contract(max_iterations)), encoding="utf-8")
    target, _, _ = make_images(root)
    state = qlr.init_loop(loop, contract_path, target)
    expect(state["current"] is None and state["iterations_used"] == 0, "init state")
    return loop


def sub_loop(root: Path, name: str, max_iterations: int = 3) -> Path:
    base = root / name
    base.mkdir(parents=True, exist_ok=True)
    return new_loop(base, max_iterations)


def main() -> int:
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        target, parent, candidate = make_images(root)

        # contract reuse: existing gate validator accepts the fixture contract
        expect(validate_contract(contract()) == [], "contract valid")

        loop = new_loop(root)
        packet = qlr.build_packet(loop, 1, target, parent, candidate, "FORM")
        judge = Path(packet["judge_dir"])
        key_path = loop / "rounds" / "r1" / "key.json"
        expect(key_path.is_file() and judge.is_dir() and "judge" not in key_path.parts[:key_path.parts.index("r1") + 1][-1:], "key outside judge")
        expect(not any("key" in p.name.lower() for p in judge.rglob("*") if p.is_file()), "no key file in judge folder")
        expect((judge / "order1" / "A.png").read_bytes() == parent.read_bytes(), "order1 A = parent")
        expect((judge / "order1" / "B.png").read_bytes() == candidate.read_bytes(), "order1 B = candidate")
        expect((judge / "order2" / "A.png").read_bytes() == candidate.read_bytes(), "order2 A = candidate")
        expect((judge / "order2" / "B.png").read_bytes() == parent.read_bytes(), "order2 B = parent")
        expect((judge / "null" / "A.png").read_bytes() == (judge / "null" / "B.png").read_bytes(), "null pair byte-identical")
        expect((judge / "order1" / "TARGET.png").read_bytes() == target.read_bytes(), "target copied")
        prompt = (judge / "order1" / "INSTRUCTIONS.md").read_text(encoding="utf-8")
        expect("identical" in prompt and "tie" in prompt and "Do not reward novelty" in prompt, "judge prompt neutral")
        expect(not any(word in prompt.lower() for word in ("kvnloo", "dream loop", "asset factory")), "no method identity in prompt")

        # 1) accept: candidate wins order1, ties order2, null tie -> promoted
        record = qlr.adjudicate(loop, 1, {"preference": "B"}, {"preference": "tie"}, {"preference": "tie"})
        expect(record["decision"] == "ACCEPT" and record["outcomes"] == {"order1": "candidate", "order2": "tie"}, "accept win+tie")
        state = qlr.load_state(loop)
        expect(state["current"] == str(candidate) and state["iterations_used"] == 1 and state["consecutive_non_gains"] == 0, "current promoted")
        expect(record["human_validation"] == "not_automatic", "human validation separate")
        expect(not (loop / "rounds" / "r1" / "key.json").read_text(encoding="utf-8").count("decision"), "key immutable")

        # 2) position bias: both orders choose "A" (order1 A=parent, order2 A=candidate) -> reject, current kept
        qlr.build_packet(loop, 2, target, parent, candidate, "MATERIAL")
        record = qlr.adjudicate(loop, 2, {"preference": "A"}, {"preference": "A"}, {"preference": "tie"})
        expect(record["decision"] == "REJECT_POSITION_BIAS" and record["position_bias"], "position bias detected (A/A)")
        state = qlr.load_state(loop)
        expect(state["current"] == str(candidate), "best kept after position bias")
        expect(state["consecutive_non_gains"] == 1 and not state["stopped"], "one non-gain recorded")
        # also B/B is position bias
        loop_b = sub_loop(root, "bb")
        qlr.build_packet(loop_b, 1, target, parent, candidate, "FORM")
        expect(qlr.adjudicate(loop_b, 1, {"preference": "B"}, {"preference": "B"}, {"preference": "tie"})["decision"] == "REJECT_POSITION_BIAS", "position bias detected (B/B)")

        # 3) null pair not tie -> judge unreliable, no promotion, no count as normal gain
        loop_null = sub_loop(root, "null")
        qlr.build_packet(loop_null, 1, target, parent, candidate, "FORM")
        record = qlr.adjudicate(loop_null, 1, {"preference": "B"}, {"preference": "B"}, {"preference": "A"})
        expect(record["decision"] == "REJECT_JUDGE_UNRELIABLE" and not qlr.load_state(loop_null)["current"], "null pair non-tie rejected")

        # 4) two consecutive non-gains -> stop / strategy change; current stays best
        qlr.build_packet(loop, 3, target, parent, candidate, "ALBEDO")
        record = qlr.adjudicate(loop, 3, {"preference": "tie"}, {"preference": "tie"}, {"preference": "tie"})
        expect(record["decision"] == "REJECT_NO_GAIN" and record["reason"] == "both_orders_tie", "tie/tie is a non-gain")
        state = qlr.load_state(loop)
        expect(state["consecutive_non_gains"] == 2 and state["strategy_change_required"] and state["stopped"], "two non-gains stop")
        expect(state["stop_reason"] == "two_consecutive_non_gains" and state["current"] == str(candidate), "stop reason + best kept")
        expect(qlr.stop_check(loop)["loop_action"] == "STOP", "stop-check stops")
        try:
            qlr.build_packet(loop, 4, target, parent, candidate, "FORM")
            expect(False, "packet after stop must fail")
        except ValueError:
            pass

        # 5) regression: loses one order, ties the other
        loop_reg = sub_loop(root, "reg")
        qlr.build_packet(loop_reg, 1, target, parent, candidate, "FORM")
        record = qlr.adjudicate(loop_reg, 1, {"preference": "A"}, {"preference": "tie"}, {"preference": "tie"})
        expect(record["decision"] == "REJECT_REGRESSION" and qlr.load_state(loop_reg)["current"] is None, "regression rejected")

        # 6) double win accepted, iteration cap stops cleanly, stop-check combines consumption veto
        loop_cap = sub_loop(root, "cap", 2)
        qlr.build_packet(loop_cap, 1, target, parent, candidate, "FORM")
        expect(qlr.adjudicate(loop_cap, 1, {"preference": "B"}, {"preference": "A"}, {"preference": "tie"})["decision"] == "ACCEPT", "double win accepted")
        qlr.build_packet(loop_cap, 2, target, parent, candidate, "FORM")
        record = qlr.adjudicate(loop_cap, 2, {"preference": "B"}, {"preference": "A"}, {"preference": "tie"})
        expect(record["decision"] == "ACCEPT" and record["stopped"] and record["stop_reason"] == "max_iterations_reached", "iteration cap stop")
        loop_c = sub_loop(root, "cons")
        qlr.build_packet(loop_c, 1, target, parent, candidate, "FORM")
        qlr.adjudicate(loop_c, 1, {"preference": "B"}, {"preference": "tie"}, {"preference": "tie"})
        combined = qlr.stop_check(loop_c, {"allow_launch": False, "state": "PREPARE_STOP"})
        expect(combined["loop_action"] == "STOP" and "consumption_budget:PREPARE_STOP" in combined["reasons"], "consumption veto in stop-check")
        # ledger is append-only, one line per adjudicated round
        expect(len((loop / "rounds.jsonl").read_text(encoding="utf-8").strip().splitlines()) == 3, "rounds ledger append-only")
        expect(len(list((loop / "rounds" / "r1" / "judge").rglob("*.png"))) == 8, "packet image count (order1/2 target+A+B, null A+B)")

        # 7) usage levels: never nine judges per asset by default
        expect(qlr.LEVELS["deterministic"]["judge_orders"] == 0, "deterministic level")
        expect(qlr.LEVELS["targeted"]["judge_orders"] == 1 and not qlr.LEVELS["targeted"]["null_pair"], "targeted level")
        expect(qlr.LEVELS["critical"]["judge_orders"] == 2 and qlr.LEVELS["critical"]["null_pair"], "critical level")

        # 8) CLI exit codes on a fresh loop
        loop_cli = sub_loop(root, "cli")
        expect(qlr.main(["packet", "--loop-dir", str(loop_cli), "--round", "1", "--target", str(target), "--parent", str(parent),
                         "--candidate", str(candidate), "--change-class", "FORM"]) == 0, "cli packet")
        code = qlr.main(["adjudicate", "--loop-dir", str(loop_cli), "--round", "1", "--order1", '{"preference":"tie"}',
                         "--order2", '{"preference":"tie"}', "--null", '{"preference":"tie"}'])
        expect(code == 2, "cli reject exit code 2")
        print(f"quality_loop_review tests: {len(FAILURES)} failures", FAILURES[:6])
    return 1 if FAILURES else 0


if __name__ == "__main__":
    raise SystemExit(main())
