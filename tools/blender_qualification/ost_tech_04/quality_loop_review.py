#!/usr/bin/env python3
"""Quality Loop 0.2 — independent review, blind A/B adjudication and rounds registry (22/12/2026).

Additive evolution of the existing Quality Loop (no framework, stdlib only, no paid API, no
Hermes/POSIX dependency). It formalises the mechanisms proven in EXP-ASSET-01 and adapts them
from `kvnloo/dream-loop` (MIT, commit fcce4865) into the existing procedure:

  * three usage levels (deterministic only / targeted fresh critique / reinforced blind A/B);
  * anonymised packet builder: order 1 [A=parent, B=candidate], order 2 [A=candidate, B=parent],
    plus a byte-identical parent-vs-parent null pair; the mapping key stays OUTSIDE the judge folder;
  * adjudication: a candidate is promoted only if it wins at least one order, never loses in the
    other, the null pair is a tie (judge calibrated) and the result is not driven by position;
  * append-only rounds ledger (rounds.jsonl), explicit CURRENT pointer, best candidate kept on
    every rejection, stop/strategy-change after two consecutive non-gains, iteration cap;
  * three separate decisions stay separate: technical gates (quality_loop_gate.py), blind brief
    fidelity (here), human validation (never automatic).

Exit codes: ACCEPT -> 0, any other adjudication -> 2, invalid input -> 1.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from quality_loop_gate import validate_contract  # noqa: E402

LEVELS = {
    "deterministic": {
        "label": "Contrôles déterministes seuls",
        "use_for": "tâches simples ou non visuelles (structure, compilation, dimensions, budget)",
        "judge_orders": 0, "null_pair": False, "max_judge_images": 0,
        "tools": ["quality_loop_gate.py prefilter", "quality_loop_gate.py godot-check", "checks métier"],
    },
    "targeted": {
        "label": "Critique indépendante ciblée",
        "use_for": "tâches visuelles courantes : 1 juge à contexte neuf, 1 ordre, 2 à 3 images maximum",
        "judge_orders": 1, "null_pair": False, "max_judge_images": 3,
        "tools": ["quality_loop_gate.py prefilter", "quality_loop_review.py packet/adjudicate"],
    },
    "critical": {
        "label": "Comparaison A/B renforcée",
        "use_for": "productions importantes ou ambiguës : 2 ordres inversés + paire nulle (3 juges frais au plus, pas 9 par asset)",
        "judge_orders": 2, "null_pair": True, "max_judge_images": 3,
        "tools": ["quality_loop_gate.py prefilter", "quality_loop_review.py packet/adjudicate"],
    },
}
DEFAULT_LEVEL = "targeted"
MAX_ITERATIONS_DEFAULT = 3

JUDGE_PROMPT = """# Blind A/B judge packet

You are an independent reviewer. You see two anonymised candidate images (A and B) and the
frozen reference image (TARGET) if provided. You do not know how the images were produced, which
one is older or newer, or which method was used. A and B may be strictly identical: a tie is a
valid and useful answer. Do not reward novelty by default.

Rubric (score each image from the reference's point of view):
- Form / composition: 0-3
- Materials / surface response: 0-3
- Lighting / colour: 0-3
- Details: 0-1

Return exactly this JSON object and nothing else:
{"preference": "A" | "B" | "tie", "scores": {"A": 0-10, "B": 0-10}, "gaps": ["short actionable gaps"]}

Rules: judge only the images provided; never read other files; never infer method identity.
"""


def _now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def _sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _json_arg(value: str):
    path = Path(value)
    if path.is_file():
        return json.loads(path.read_text(encoding="utf-8-sig"))
    return json.loads(value)


def _write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def init_loop(loop_dir: Path, contract_path: Path, target_path: Path) -> dict:
    contract = json.loads(contract_path.read_text(encoding="utf-8-sig"))
    errors = validate_contract(contract)
    if errors:
        raise ValueError("invalid contract: " + "; ".join(errors))
    if not target_path.is_file():
        raise ValueError(f"missing target: {target_path}")
    state_path = loop_dir / "CURRENT.json"
    if state_path.exists():
        return json.loads(state_path.read_text(encoding="utf-8"))
    loop_dir.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(contract_path, loop_dir / "contract.json")
    _write_json(loop_dir / "target.json", {"name": target_path.name, "sha256": _sha(target_path)})
    (loop_dir / "rounds.jsonl").write_text("", encoding="utf-8")
    state = {
        "loop_id": contract.get("loop_id", loop_dir.name), "schema_version": 1, "created_at": _now(),
        "current": None, "iterations_used": 0, "max_iterations": int(contract.get("max_iterations", MAX_ITERATIONS_DEFAULT)),
        "consecutive_non_gains": 0, "strategy_change_required": False, "stopped": False, "stop_reason": None,
        "history": [],
    }
    _write_json(state_path, state)
    return state


def load_state(loop_dir: Path) -> dict:
    return json.loads((loop_dir / "CURRENT.json").read_text(encoding="utf-8"))


def build_packet(loop_dir: Path, round_id: int, target: Path, parent: Path, candidate: Path, change_class: str) -> dict:
    """Creates anonymised judge folders; the key mapping stays in the round directory, outside judge/."""
    if load_state(loop_dir)["stopped"]:
        raise ValueError("loop is stopped; no new judge packet may be created")
    for label, path in (("target", target), ("parent", parent), ("candidate", candidate)):
        if not path.is_file():
            raise ValueError(f"missing {label} image: {path}")
    round_dir = loop_dir / "rounds" / f"r{round_id}"
    if round_dir.exists():
        raise FileExistsError(f"round directory already exists: {round_dir}")
    judge = round_dir / "judge"
    layouts = {
        "order1": (parent, candidate),  # A = parent, B = candidate
        "order2": (candidate, parent),  # A = candidate, B = parent
        "null": (parent, parent),       # byte-identical parent vs parent
    }
    key = {"round": round_id, "created_at": _now(), "change_class": change_class,
           "target": {"path": str(target), "sha256": _sha(target)},
           "parent": {"path": str(parent), "sha256": _sha(parent)},
           "candidate": {"path": str(candidate), "sha256": _sha(candidate)},
           "orders": {"order1": {"A": "parent", "B": "candidate"}, "order2": {"A": "candidate", "B": "parent"},
                      "null": {"A": "parent", "B": "parent"}},
           "files": {}}
    for order, (image_a, image_b) in layouts.items():
        folder = judge / order
        folder.mkdir(parents=True)
        if order != "null":
            shutil.copyfile(target, folder / "TARGET.png")
        shutil.copyfile(image_a, folder / "A.png")
        shutil.copyfile(image_b, folder / "B.png")
        (folder / "INSTRUCTIONS.md").write_text(JUDGE_PROMPT, encoding="utf-8")
        key["files"][order] = {name: _sha(folder / name) for name in sorted(p.name for p in folder.iterdir() if p.suffix == ".png")}
    _write_json(round_dir / "key.json", key)
    return {"round_dir": str(round_dir), "judge_dir": str(judge), "orders": {k: str(judge / k) for k in layouts}}


def adjudicate(loop_dir: Path, round_id: int, order1: dict, order2: dict, null_pair: dict | None = None) -> dict:
    round_dir = loop_dir / "rounds" / f"r{round_id}"
    key = json.loads((round_dir / "key.json").read_text(encoding="utf-8"))
    state = load_state(loop_dir)
    for label, verdict in (("order1", order1), ("order2", order2)):
        if verdict.get("preference") not in ("A", "B", "tie"):
            raise ValueError(f"{label}: preference must be A, B or tie")

    def physical(order: str, preference: str) -> str:
        if preference == "tie":
            return "tie"
        return key["orders"][order][preference]

    outcomes = {"order1": physical("order1", order1["preference"]), "order2": physical("order2", order2["preference"])}
    wins = sum(1 for value in outcomes.values() if value == "candidate")
    losses = sum(1 for value in outcomes.values() if value == "parent")
    ties = sum(1 for value in outcomes.values() if value == "tie")
    same_letter = order1["preference"] == order2["preference"] and order1["preference"] != "tie"
    null_ok = null_pair is None or null_pair.get("preference") == "tie"

    if not null_ok:
        decision, reason = "REJECT_JUDGE_UNRELIABLE", "null_pair_not_tie"
    elif same_letter:
        decision, reason = "REJECT_POSITION_BIAS", "both_orders_preferred_the_same_position"
    elif wins >= 1 and losses == 0:
        decision, reason = "ACCEPT", "candidate_wins_without_regression"
    elif wins == 0 and losses == 0:
        decision, reason = "REJECT_NO_GAIN", "both_orders_tie"
    elif wins > 0 and losses > 0:
        decision, reason = "REJECT_INCONSISTENT", "orders_disagree"
    else:
        decision, reason = "REJECT_REGRESSION", "candidate_loses_at_least_one_order"

    accepted = decision == "ACCEPT"
    state["iterations_used"] = int(state.get("iterations_used", 0)) + 1
    state["consecutive_non_gains"] = 0 if accepted else int(state.get("consecutive_non_gains", 0)) + 1
    if accepted:
        state["current"] = key["candidate"]["path"]
        state["current_sha256"] = key["candidate"]["sha256"]
    state["strategy_change_required"] = state["consecutive_non_gains"] >= 2
    cap_reached = state["iterations_used"] >= int(state.get("max_iterations", MAX_ITERATIONS_DEFAULT))
    state["stopped"] = bool(state["strategy_change_required"] or cap_reached)
    state["stop_reason"] = "two_consecutive_non_gains" if state["strategy_change_required"] else ("max_iterations_reached" if cap_reached else None)
    record = {
        "round": round_id, "adjudicated_at": _now(), "change_class": key.get("change_class"),
        "decision": decision, "reason": reason, "outcomes": outcomes,
        "preferences": {"order1": order1["preference"], "order2": order2["preference"], "null": None if null_pair is None else null_pair.get("preference")},
        "wins": wins, "losses": losses, "ties": ties, "position_bias": bool(same_letter), "judge_calibrated": bool(null_ok),
        "candidate_sha256": key["candidate"]["sha256"], "parent_sha256": key["parent"]["sha256"],
        "current_after": state["current"], "iterations_used": state["iterations_used"],
        "consecutive_non_gains": state["consecutive_non_gains"],
        "strategy_change_required": state["strategy_change_required"], "stopped": state["stopped"], "stop_reason": state["stop_reason"],
        "human_validation": "not_automatic",
    }
    with (loop_dir / "rounds.jsonl").open("a", encoding="utf-8") as ledger:
        ledger.write(json.dumps(record, ensure_ascii=False) + "\n")
    state.setdefault("history", []).append({"round": round_id, "decision": decision, "current_after": state["current"]})
    _write_json(loop_dir / "CURRENT.json", state)
    return record


def stop_check(loop_dir: Path, consumption: dict | None = None) -> dict:
    state = load_state(loop_dir)
    reasons = []
    if state.get("strategy_change_required"):
        reasons.append("two_consecutive_non_gains")
    if int(state.get("iterations_used", 0)) >= int(state.get("max_iterations", MAX_ITERATIONS_DEFAULT)):
        reasons.append("max_iterations_reached")
    if consumption is not None and consumption.get("allow_launch") is False:
        reasons.append("consumption_budget:" + str(consumption.get("state", "unknown")))
    return {"loop_action": "STOP" if reasons else "CONTINUE", "reasons": reasons, "current": state.get("current"),
            "iterations_used": state.get("iterations_used"), "max_iterations": state.get("max_iterations"),
            "consecutive_non_gains": state.get("consecutive_non_gains"),
            "strategy_change_required": state.get("strategy_change_required"), "human_validation": "not_automatic"}


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Quality Loop 0.2 independent review and blind adjudication")
    sub = parser.add_subparsers(dest="command", required=True)
    p_init = sub.add_parser("init", help="validate the contract, freeze the target hash, create CURRENT.json")
    p_init.add_argument("--loop-dir", type=Path, required=True)
    p_init.add_argument("--contract", type=Path, required=True)
    p_init.add_argument("--target", type=Path, required=True)
    p_packet = sub.add_parser("packet", help="build anonymised judge folders (order1, order2, null pair)")
    p_packet.add_argument("--loop-dir", type=Path, required=True)
    p_packet.add_argument("--round", type=int, required=True)
    p_packet.add_argument("--target", type=Path, required=True)
    p_packet.add_argument("--parent", type=Path, required=True)
    p_packet.add_argument("--candidate", type=Path, required=True)
    p_packet.add_argument("--change-class", required=True)
    p_adj = sub.add_parser("adjudicate", help="apply the blind verdicts and update the rounds ledger")
    p_adj.add_argument("--loop-dir", type=Path, required=True)
    p_adj.add_argument("--round", type=int, required=True)
    p_adj.add_argument("--order1", required=True)
    p_adj.add_argument("--order2", required=True)
    p_adj.add_argument("--null", dest="null_pair", default=None)
    p_level = sub.add_parser("level", help="print the recommended usage level (deterministic|targeted|critical)")
    p_level.add_argument("--name", choices=sorted(LEVELS), default=DEFAULT_LEVEL)
    p_stop = sub.add_parser("stop-check", help="combine iteration/stagnation stop rules with an optional consumption gate")
    p_stop.add_argument("--loop-dir", type=Path, required=True)
    p_stop.add_argument("--consumption", default=None, help="consumption gate JSON output or file")
    args = parser.parse_args(argv)
    try:
        if args.command == "init":
            print(json.dumps(init_loop(args.loop_dir, args.contract, args.target), ensure_ascii=False, indent=2))
            return 0
        if args.command == "packet":
            print(json.dumps(build_packet(args.loop_dir, args.round, args.target, args.parent, args.candidate, args.change_class), ensure_ascii=False, indent=2))
            return 0
        if args.command == "adjudicate":
            record = adjudicate(args.loop_dir, args.round, _json_arg(args.order1), _json_arg(args.order2),
                                _json_arg(args.null_pair) if args.null_pair else None)
            print(json.dumps(record, ensure_ascii=False, indent=2))
            return 0 if record["decision"] == "ACCEPT" else 2
        if args.command == "level":
            print(json.dumps({"level": args.name, **LEVELS[args.name]}, ensure_ascii=False, indent=2))
            return 0
        consumption = _json_arg(args.consumption) if args.consumption else None
        result = stop_check(args.loop_dir, consumption)
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0 if result["loop_action"] == "CONTINUE" else 2
    except (OSError, ValueError, KeyError, json.JSONDecodeError) as error:
        print(json.dumps({"error": str(error)}, ensure_ascii=False), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
