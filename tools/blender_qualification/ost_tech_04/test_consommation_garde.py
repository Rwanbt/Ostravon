#!/usr/bin/env python3
"""Fixture tests for consommation_garde.py (budgets, subagents, telemetry unavailable, stop report)."""
from __future__ import annotations

import json
import sqlite3
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import consommation_garde as cg  # noqa: E402

FAILURES: list[str] = []


def expect(condition: bool, label: str) -> None:
    if not condition:
        FAILURES.append(label)


def build_fake_db(path: Path) -> None:
    connection = sqlite3.connect(path)
    connection.execute(
        "create table session_v2 (id text primary key, parent_id text, tokens_input integer, tokens_output integer, "
        "tokens_reasoning integer, tokens_cache_read integer, tokens_cache_write integer, cost real, time_created integer, time_idle integer)")
    rows = [
        ("ses_root", None, 5000, 1000, 500, 900000, 0, 0.0, 1000, 2000),
        ("ses_child_1", "ses_root", 1500, 400, 100, 50000, 0, 0.0, 1100, 1900),
        ("ses_child_2", "ses_child_1", 500, 100, 20, 10000, 0, 0.0, 1200, 1800),
        ("ses_other", None, 999999, 999999, 0, 0, 0, 1.0, 1000, 2000),
    ]
    connection.executemany("insert into session_v2 values (?,?,?,?,?,?,?,?,?,?)", rows)
    connection.commit()
    connection.close()


def budget(db: Path, tokens: int, **extra) -> dict:
    return {"mission": "fixture", "session_ids": ["ses_root"], "token_budget": tokens, "db_path": str(db), **extra}


def main() -> int:
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        db = root / "opencode.db"
        build_fake_db(db)

        # 1) measured usage includes root + nested subagents, excludes unrelated sessions and cache/cost
        usage = cg.read_opencode_usage(str(db), ["ses_root"], include_subagents=True)
        expect(usage["status"] == "measured" and usage["tokens_input_plus_output"] == 6000 + 1900 + 600, "subagent tokens included")
        expect(usage["tokens_cache_read"] == 960000 and usage["cost_usd_reported"] == 0.0, "cache/cost reported separately")
        without = cg.read_opencode_usage(str(db), ["ses_root"], include_subagents=False)
        expect(without["tokens_input_plus_output"] == 6000, "subagents excluded when disabled")
        expect(cg.read_opencode_usage(str(db), ["ses_missing"])["status"] == "unavailable", "missing session -> unavailable")

        # 2) normal budget
        result = cg.evaluate(budget(db, 50000))
        expect(result["state"] == "OK" and result["allow_launch"] and result["measurement"] == "measured", "normal budget OK")
        expect(result["tokens_used"] == 8500 and abs(result["ratio"] - 0.17) < 1e-6, "measured tokens used")

        # 3) imminent overrun: alert still allows launch, prepare_stop refuses, insufficient reserve refuses
        alert = cg.evaluate(budget(db, 12500, next_step_reserve_tokens=3000))
        expect(alert["state"] == "ALERT" and alert["allow_launch"] and alert["remaining_tokens"] == 4000, "alert allows launch with reserve")
        prepare = cg.evaluate(budget(db, 9800, next_step_reserve_tokens=1000))
        expect(prepare["state"] == "PREPARE_STOP" and not prepare["allow_launch"] and prepare["action"] == "prepare_stop_preserve_best", "prepare_stop blocks launch")
        reserve = cg.evaluate(budget(db, 12000, next_step_reserve_tokens=5000))
        expect(reserve["state"] == "ALERT" and not reserve["allow_launch"] and reserve["reason"] == "insufficient_remaining_budget_for_next_step", "insufficient reserve blocks launch")

        # 4) effective overrun: STOP
        stop = cg.evaluate(budget(db, 8000))
        expect(stop["state"] == "STOP" and not stop["allow_launch"] and stop["action"] == "stop_and_preserve", "over budget stops")

        # 5) configurable thresholds (no universal 400k assumption)
        custom = cg.evaluate(budget(db, 10000, next_step_reserve_tokens=1000, thresholds={"alert": 0.9, "prepare_stop": 0.95, "stop": 1.0}))
        expect(custom["state"] == "OK" and custom["allow_launch"], "custom thresholds respected")

        # 6) telemetry unavailable: fail-closed unknown, or explicit estimate
        missing = cg.evaluate({"mission": "fixture", "session_ids": ["ses_root"], "token_budget": 50000, "db_path": str(root / "absent.db")})
        expect(missing["measurement"] == "unknown" and missing["state"] == "TELEMETRY_UNAVAILABLE" and not missing["allow_launch"], "telemetry unavailable fails closed")
        estimated = cg.evaluate({"mission": "fixture", "session_ids": ["ses_root"], "token_budget": 50000, "db_path": str(root / "absent.db")}, step_count=3)
        expect(estimated["measurement"] == "estimated" and estimated["tokens_used"] == 3 * cg.DEFAULT_TOKENS_PER_STEP, "explicit estimate flagged")

        # 7) external measured override
        override = cg.evaluate(budget(db, 10000), {"tokens_input_plus_output": 7000, "source": "orchestrator_export"})
        expect(override["measurement"] == "measured" and override["telemetry"]["status"] == "measured_external" and override["state"] == "ALERT", "override measured")

        # 8) interruption: no transport -> honest refusal; configured command transport -> works
        refused = cg.attempt_interrupt(["ses_root"])
        expect(not refused["interrupted"] and refused["reason"] == "no_interrupt_transport_configured" and "session.interrupt" in refused["manual_action"], "honest interrupt refusal")
        echoed = cg.attempt_interrupt(["ses_root"], command='cmd /c echo {session_id}')
        expect(echoed["interrupted"] is True and echoed["sessions"][0]["session_id"] == "ses_root", "configured interrupt transport")

        # 9) stop report preserves best candidate + loop ledger with hashes
        loop = root / "loop"
        loop.mkdir()
        candidate = root / "best.glb"
        candidate.write_bytes(b"BEST-CANDIDATE-BYTES")
        (loop / "CURRENT.json").write_text(json.dumps({"current": str(candidate), "iterations_used": 2, "consecutive_non_gains": 1}), encoding="utf-8")
        (loop / "rounds.jsonl").write_text('{"round":1}\n{"round":2}\n', encoding="utf-8")
        (loop / "contract.json").write_text("{}", encoding="utf-8")
        evaluation = cg.evaluate(budget(db, 8000))
        report = cg.build_stop_report(evaluation, loop_dir=loop)
        expect(report["state"] == "STOP" and report["best_candidate_preserved"] == str(candidate) and report["rounds_recorded"] == 2, "stop report pointers")
        expect(any(item.get("role") == "best_candidate" for item in report["preserved_evidence"]), "best candidate hashed in report")
        expect(report["interruption"]["scope"] == "between_steps_only" and not report["interruption"]["mid_generation_interrupt_guaranteed"], "interrupt scope honest")
        expect(candidate.read_bytes() == b"BEST-CANDIDATE-BYTES" and (loop / "CURRENT.json").is_file(), "preserved files untouched")

        # 10) CLI exit codes
        cfg = root / "budget.json"
        cfg.write_text(json.dumps(budget(db, 50000)), encoding="utf-8")
        expect(cg.main(["evaluate", "--budget", str(cfg)]) == 0, "cli evaluate ok")
        cfg_stop = root / "budget-stop.json"
        cfg_stop.write_text(json.dumps(budget(db, 8000)), encoding="utf-8")
        expect(cg.main(["gate", "--budget", str(cfg_stop)]) == 2, "cli gate denies with exit 2")
        out = root / "stop-report.json"
        expect(cg.main(["stop-report", "--budget", str(cfg_stop), "--loop-dir", str(loop), "--out", str(out)]) == 2 and out.is_file(), "cli stop report written")
        print(f"consommation_garde tests: {len(FAILURES)} failures", FAILURES[:6])
    return 1 if FAILURES else 0


if __name__ == "__main__":
    raise SystemExit(main())
