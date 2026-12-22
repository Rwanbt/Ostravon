#!/usr/bin/env python3
"""OpenCode orchestration consumption guard (Quality Loop / EXP-ASSET-01, 22/12/2026).

Checks a configurable per-mission token budget BEFORE launching a new iteration or critique,
blocks the launch when the remaining budget no longer covers the next step, preserves the best
candidate + evidence and writes an actionable stop report.

Honest measurement semantics:
  * measured   — tokens_input + tokens_output read from the local OpenCode SQLite store
                 (root sessions + descendant subagent sessions when telemetry allows);
  * estimated  — tokens_per_step estimate when telemetry is unavailable but a step count is given;
  * unknown    — neither available: the gate fails closed (no launch) unless explicitly configured.
  * tokens_cache_read, tokens_cache_write and the reported financial cost are reported separately
    and NEVER counted as raw token consumption: cached tokens, Go quota and money are different
    quantities.
  * Interruption is guaranteed BETWEEN steps only: the guard cannot abort an in-flight model
    generation by itself. Mid-generation interruption requires the orchestration layer to call
    session.interrupt (OpenCode tool/API); this module only prepares the decision and the report.

Exit codes: 0 allowed / reported, 2 launch denied or stop required, 1 invalid input.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sqlite3
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

DEFAULT_DB = "~/.local/share/opencode/opencode.db"
DEFAULT_THRESHOLDS = {"alert": 0.60, "prepare_stop": 0.85, "stop": 1.00}
DEFAULT_RESERVE_TOKENS = 6000
DEFAULT_TOKENS_PER_STEP = 4000


def _now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def _iso(ms):
    return datetime.fromtimestamp(ms / 1000, timezone.utc).isoformat(timespec="seconds") if ms else None


def _sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load_json(path) -> dict:
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def normalize_config(raw: dict) -> dict:
    thresholds = {**DEFAULT_THRESHOLDS, **raw.get("thresholds", {})}
    if not (0 < thresholds["alert"] <= thresholds["prepare_stop"] <= thresholds["stop"]):
        raise ValueError("thresholds must satisfy 0 < alert <= prepare_stop <= stop")
    budget = raw.get("token_budget")
    if type(budget) is not int or budget <= 0:
        raise ValueError("token_budget must be a positive integer")
    sessions = raw.get("session_ids") or ([raw["session_id"]] if raw.get("session_id") else [])
    if not isinstance(sessions, list) or not all(isinstance(s, str) and s for s in sessions):
        raise ValueError("session_ids must be a list of session ids")
    return {
        "mission": raw.get("mission", "unnamed-mission"),
        "session_ids": sessions,
        "token_budget": budget,
        "thresholds": thresholds,
        "include_subagents": bool(raw.get("include_subagents", True)),
        "db_path": raw.get("db_path") or os.path.expanduser(DEFAULT_DB),
        "next_step_reserve_tokens": int(raw.get("next_step_reserve_tokens", DEFAULT_RESERVE_TOKENS)),
        "estimated_tokens_per_step": int(raw.get("estimated_tokens_per_step", DEFAULT_TOKENS_PER_STEP)),
        "fail_closed_on_unknown": bool(raw.get("fail_closed_on_unknown", True)),
        "best_candidate_hint": raw.get("best_candidate"),
    }


def read_opencode_usage(db_path: str, session_ids: list[str], include_subagents: bool = True) -> dict:
    """Read-only telemetry from the local OpenCode session store (session_v2 table)."""
    path = Path(db_path).expanduser()
    if not path.is_file():
        return {"status": "unavailable", "reason": f"session store not found: {path}"}
    try:
        connection = sqlite3.connect(f"file:{path.as_posix()}?mode=ro", uri=True, timeout=5)
    except sqlite3.Error as error:
        return {"status": "unavailable", "reason": f"sqlite open failed: {error}"}
    try:
        conversation = connection.cursor()
        found: list[str] = []
        frontier = list(session_ids)
        seen: set[str] = set()
        detail: list[dict] = []
        totals = {"tokens_input": 0, "tokens_output": 0, "tokens_reasoning": 0, "tokens_cache_read": 0,
                  "tokens_cache_write": 0, "cost_usd_reported": 0.0}
        while frontier:
            placeholders = ",".join("?" for _ in frontier)
            rows = conversation.execute(
                f"select id,parent_id,tokens_input,tokens_output,tokens_reasoning,tokens_cache_read,tokens_cache_write,cost,time_created,time_idle "
                f"from session_v2 where id in ({placeholders})", frontier).fetchall()
            frontier = []
            if not rows:
                break
            for row in rows:
                sid = row[0]
                if sid in seen:
                    continue
                seen.add(sid)
                if sid in session_ids:
                    found.append(sid)
                totals["tokens_input"] += row[2] or 0
                totals["tokens_output"] += row[3] or 0
                totals["tokens_reasoning"] += row[4] or 0
                totals["tokens_cache_read"] += row[5] or 0
                totals["tokens_cache_write"] += row[6] or 0
                totals["cost_usd_reported"] += row[7] or 0.0
                detail.append({"id": sid, "parent_id": row[1], "tokens_input": row[2] or 0, "tokens_output": row[3] or 0,
                               "tokens_reasoning": row[4] or 0, "tokens_cache_read": row[5] or 0,
                               "created": _iso(row[8]), "idle": _iso(row[9])})
                if include_subagents:
                    children = conversation.execute("select id from session_v2 where parent_id=?", (sid,)).fetchall()
                    frontier.extend(child[0] for child in children)
    except sqlite3.Error as error:
        return {"status": "unavailable", "reason": f"sqlite read failed: {error}"}
    finally:
        connection.close()
    if not found:
        return {"status": "unavailable", "reason": "none of the configured session ids exist in the local session store"}
    totals["tokens_input_plus_output"] = totals["tokens_input"] + totals["tokens_output"]
    return {"status": "measured", "source": "opencode_local_sqlite", "subagents_included": include_subagents,
            "session_count": len(detail), "root_sessions_found": found, "missing_root_sessions": [s for s in session_ids if s not in found],
            "sessions": detail, **totals}


def evaluate(raw_config: dict, usage_override: dict | None = None, step_count: int | None = None) -> dict:
    config = normalize_config(raw_config)
    if usage_override is not None:
        tokens = usage_override.get("tokens_input_plus_output")
        if tokens is None:
            tokens = (usage_override.get("tokens_input") or 0) + (usage_override.get("tokens_output") or 0)
        telemetry = {"status": "measured_external", "source": usage_override.get("source", "override"), "tokens_input_plus_output": tokens}
        measurement, tokens_used = "measured", int(tokens)
    else:
        telemetry = read_opencode_usage(config["db_path"], config["session_ids"], config["include_subagents"])
        if telemetry["status"] == "measured":
            measurement, tokens_used = "measured", int(telemetry["tokens_input_plus_output"])
        elif step_count is not None:
            measurement = "estimated"
            tokens_used = int(step_count) * config["estimated_tokens_per_step"]
        else:
            measurement, tokens_used = "unknown", None
    budget = config["token_budget"]
    thresholds = config["thresholds"]
    reserve = config["next_step_reserve_tokens"]
    result = {
        "schema_version": 1, "mission": config["mission"], "evaluated_at": _now(), "telemetry": telemetry,
        "measurement": measurement, "budget_tokens": budget, "thresholds": thresholds,
        "next_step_reserve_tokens": reserve, "tokens_used": tokens_used,
        "tokens_input": telemetry.get("tokens_input") if measurement == "measured" and "tokens_input" in telemetry else None,
        "tokens_output": telemetry.get("tokens_output") if measurement == "measured" and "tokens_output" in telemetry else None,
        "tokens_cache_read_reported_separately": telemetry.get("tokens_cache_read"),
        "cost_usd_reported_separately": telemetry.get("cost_usd_reported"),
        "notes": {"counted": "raw tokens_input + tokens_output (root sessions + subagents when available)",
                  "not_counted": ["tokens_cache_read / tokens_cache_write", "reported financial cost", "Go quota consumption (not derivable from local telemetry)"],
                  "interruption_scope": "between_steps_only", "mid_generation_interrupt_guaranteed": False},
    }
    if tokens_used is None:
        result.update({"state": "TELEMETRY_UNAVAILABLE", "ratio": None, "remaining_tokens": None,
                       "allow_launch": not config["fail_closed_on_unknown"],
                       "reason": "telemetry_unavailable_and_no_estimate" if config["fail_closed_on_unknown"] else "telemetry_unavailable_allowed_by_config",
                       "action": "do_not_launch_next_iteration" if config["fail_closed_on_unknown"] else "continue_with_caution"})
        return result
    ratio = tokens_used / float(budget)
    remaining = budget - tokens_used
    if ratio >= thresholds["stop"]:
        state, allow, reason, action = "STOP", False, "budget_stop_threshold_reached", "stop_and_preserve"
    elif ratio >= thresholds["prepare_stop"]:
        state, allow, reason, action = "PREPARE_STOP", False, "budget_prepare_stop_threshold_reached", "prepare_stop_preserve_best"
    elif remaining < reserve:
        state, allow, reason, action = "ALERT", False, "insufficient_remaining_budget_for_next_step", "prepare_stop_preserve_best"
    elif ratio >= thresholds["alert"]:
        state, allow, reason, action = "ALERT", True, "budget_alert_threshold_reached_launch_still_allowed", "continue_with_alert"
    else:
        state, allow, reason, action = "OK", True, "within_budget", "continue"
    result.update({"state": state, "ratio": round(ratio, 4), "remaining_tokens": remaining, "allow_launch": allow,
                   "reason": reason, "action": action})
    return result


def attempt_interrupt(session_ids: list[str], command: str | None = None) -> dict:
    """Attempt an explicit interruption through a configured transport; never pretends it succeeded."""
    if not session_ids:
        return {"interrupted": False, "reason": "no_session_ids", "sessions": []}
    if command:
        outcomes = []
        for sid in session_ids:
            argv = command.replace("{session_id}", sid)
            try:
                done = subprocess.run(argv, shell=True, capture_output=True, text=True, timeout=60)
                outcomes.append({"session_id": sid, "exit_code": done.returncode, "interrupted": done.returncode == 0,
                                 "stdout_tail": (done.stdout or "").strip()[-200:], "stderr_tail": (done.stderr or "").strip()[-200:]})
            except (OSError, subprocess.TimeoutExpired) as error:
                outcomes.append({"session_id": sid, "interrupted": False, "error": str(error)})
        return {"transport": "configured_command", "interrupted": all(o.get("interrupted") for o in outcomes), "sessions": outcomes}
    return {"transport": "none_configured", "interrupted": False,
            "reason": "no_interrupt_transport_configured",
            "manual_action": "the orchestrator must call session.interrupt(session_id) through the OpenCode tool/API; the guard only decides and reports",
            "sessions": [{"session_id": sid, "interrupted": False} for sid in session_ids]}


def build_stop_report(evaluation: dict, loop_dir: Path | None = None, best_candidate: str | None = None) -> dict:
    """Actionable stop report; read-only hashing of the preserved best candidate and loop records."""
    pointer = None
    evidence: list[dict] = []
    ledger_lines = None
    if loop_dir is not None and (loop_dir / "CURRENT.json").is_file():
        pointer = load_json(loop_dir / "CURRENT.json")
        best_candidate = pointer.get("current") or best_candidate
        for name in ("CURRENT.json", "rounds.jsonl", "contract.json", "target.json"):
            path = loop_dir / name
            if path.is_file():
                evidence.append({"path": str(path), "sha256": _sha(path), "bytes": path.stat().st_size})
        if (loop_dir / "rounds.jsonl").is_file():
            ledger_lines = sum(1 for line in (loop_dir / "rounds.jsonl").read_text(encoding="utf-8").splitlines() if line.strip())
    if best_candidate and Path(best_candidate).is_file():
        candidate_path = Path(best_candidate)
        evidence.append({"path": str(candidate_path), "sha256": _sha(candidate_path), "bytes": candidate_path.stat().st_size, "role": "best_candidate"})
    return {
        "schema_version": 1, "report_type": "consumption_stop_report", "generated_at": _now(),
        "mission": evaluation.get("mission"), "state": evaluation.get("state"), "action": evaluation.get("action"),
        "reason": evaluation.get("reason"), "measurement": evaluation.get("measurement"),
        "tokens_used": evaluation.get("tokens_used"), "budget_tokens": evaluation.get("budget_tokens"),
        "ratio": evaluation.get("ratio"), "remaining_tokens": evaluation.get("remaining_tokens"),
        "thresholds": evaluation.get("thresholds"), "telemetry": evaluation.get("telemetry"),
        "notes": evaluation.get("notes"),
        "best_candidate_preserved": best_candidate if (best_candidate and Path(best_candidate).is_file()) else None,
        "loop_pointer": pointer, "rounds_recorded": ledger_lines, "preserved_evidence": evidence,
        "interruption": {"scope": "between_steps_only", "mid_generation_interrupt_guaranteed": False,
                         "how_to_interrupt": "call session.interrupt(session_id) via the OpenCode orchestration; this report changes no file and launches nothing"},
        "next_actions": ([evaluation.get("action", "review")] + (["do not launch new critique or production iteration"] if not evaluation.get("allow_launch", False) else [])),
    }


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="OpenCode consumption guard for Quality Loop iterations")
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("evaluate", "gate", "stop-report"):
        command = sub.add_parser(name)
        command.add_argument("--budget", type=Path, required=True, help="mission budget JSON (token_budget, session_ids, thresholds...)")
        command.add_argument("--usage", type=Path, default=None, help="optional measured usage override JSON {tokens_input_plus_output, source}")
        command.add_argument("--steps", type=int, default=None, help="observed step count for an explicit estimate when telemetry is unavailable")
        command.add_argument("--loop-dir", type=Path, default=None)
        command.add_argument("--out", type=Path, default=None)
    p_int = sub.add_parser("interrupt")
    p_int.add_argument("--sessions", nargs="+", required=True)
    p_int.add_argument("--command", dest="transport", default=None, help="optional transport template containing {session_id}")
    args = parser.parse_args(argv)
    try:
        if args.command == "interrupt":
            outcome = attempt_interrupt(args.sessions, args.transport)
            print(json.dumps(outcome, ensure_ascii=False, indent=2))
            return 0 if outcome.get("interrupted") else 2
        raw = load_json(args.budget)
        usage = load_json(args.usage) if args.usage else None
        evaluation = evaluate(raw, usage, args.steps)
        if args.command == "stop-report":
            report = build_stop_report(evaluation, args.loop_dir, raw.get("best_candidate"))
            if args.out:
                args.out.parent.mkdir(parents=True, exist_ok=True)
                args.out.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            print(json.dumps(report, ensure_ascii=False, indent=2))
            return 0 if evaluation.get("allow_launch") else 2
        if args.out:
            args.out.parent.mkdir(parents=True, exist_ok=True)
            args.out.write_text(json.dumps(evaluation, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(evaluation, ensure_ascii=False, indent=2))
        return 0 if evaluation.get("allow_launch") else 2
    except (OSError, ValueError, KeyError, json.JSONDecodeError) as error:
        print(json.dumps({"error": str(error)}, ensure_ascii=False), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
