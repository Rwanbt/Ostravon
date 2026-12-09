#!/usr/bin/env python3
"""Run isolated real-time load cases and record process-wide CPU/RSS separately."""

import argparse
import json
import math
import os
import shutil
import sys
import subprocess
import tempfile
from pathlib import Path

from acoustic_campaign import PROJECT, run_command, write_json

COUNTS = (8, 16, 32, 64, 128)
WORKLOADS = ("staggered", "burst", "continuous_direct")


def read_process_time(path):
    """Return only a complete, finite GNU time record; never invent CPU data."""
    try:
        rows = path.read_text(encoding="utf-8").splitlines()
        fields = rows[-1].replace(",", ".").split()
        if len(fields) != 4:
            raise ValueError("Expected four GNU time fields")
        elapsed, user, kernel = (float(field) for field in fields[:3])
        if not all(math.isfinite(value) and value >= 0 for value in (elapsed, user, kernel)):
            raise ValueError("Invalid GNU time duration")
        if not fields[3].isdigit():
            raise ValueError("Invalid GNU time resident set size")
        return {"valid": True, "wall_seconds": elapsed, "user_cpu_seconds": user,
                "kernel_cpu_seconds": kernel, "peak_rss_bytes": int(fields[3]) * 1024,
                "scope": "startup+warmup+measurement+shutdown; all threads"}
    except (OSError, UnicodeError, ValueError, IndexError) as error:
        return {"valid": False, "reason": f"Invalid GNU time record: {error}"}


def run_load(godot, output, count, workload, scene, warmup, seconds):
    target = output / f"{workload}-{count}"
    target.mkdir()
    command = [godot, "--headless", "--audio-driver", "Dummy", "--max-fps", "60", "--path", str(PROJECT),
               "--script", "res://tests/acoustic_reference_load_probe.gd", "--", f"--out={target}",
               f"--sources={count}", f"--scene={scene}", f"--warmup={warmup}", f"--seconds={seconds}",
               f"--workload={workload}"]
    # GNU time captures one child process, including startup/shutdown. It is not
    # the isolated audio thread or only the steady-state measurement interval.
    process_time = output / f"{target.name}.time"
    gnu_time = shutil.which("time") if sys.platform.startswith("linux") else None
    if gnu_time:
        command = [gnu_time, "-f", "%e %U %S %M", "-o", str(process_time), *command]
    load_start = list(os.getloadavg()) if hasattr(os, "getloadavg") else None
    with tempfile.TemporaryDirectory(prefix="ostravon-load-") as temporary:
        failure = None
        try:
            run_command(command, output / f"{target.name}.log", warmup + seconds + 60, Path(temporary))
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            failure = str(error)
    report_path = target / "report.json"
    try:
        report = json.loads(report_path.read_text(encoding="utf-8"))
        if not isinstance(report, dict) or type(report.get("valid")) is not bool:
            raise ValueError("Invalid engine report schema")
    except (OSError, UnicodeError, ValueError) as error:
        if report_path.exists():
            # Keep the original payload for inspection instead of replacing
            # malformed native evidence with the runner's failure summary.
            report_path.rename(target / "report.invalid-original.json")
        report = {"schema_version": 1, "backend": "gdscript_a3_reference", "workload": workload,
                  "sources": count, "scene": scene, "valid": False,
                  "invalid_reasons": ["missing_or_malformed_engine_report"],
                  "report_error": str(error)}
    if failure:
        report["valid"] = False
        report["runner_failure"] = failure
    report["host_loadavg_start"] = load_start
    report["host_loadavg_end"] = list(os.getloadavg()) if hasattr(os, "getloadavg") else None
    if gnu_time:
        report["whole_process"] = read_process_time(process_time)
    else:
        report["whole_process"] = {"valid": False, "reason": "GNU time not available on host"}
    write_json(target / "report.json", report)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--sources", nargs="+", type=int, choices=COUNTS, default=list(COUNTS))
    parser.add_argument("--workload", nargs="+", choices=WORKLOADS, default=["staggered"])
    parser.add_argument("--scene", type=int, choices=(0, 6), default=6)
    parser.add_argument("--warmup", type=int, default=10)
    parser.add_argument("--seconds", type=int, default=30)
    args = parser.parse_args()
    output = args.out.resolve()
    try:
        output.mkdir(parents=True, exist_ok=False)
        reports = []
        for workload in args.workload:
            for count in args.sources:
                report = run_load(args.godot, output, count, workload, args.scene, args.warmup, args.seconds)
                reports.append(report)
                print(f"LOAD {workload} {count}: valid={report['valid']} events={report.get('events_submitted')} "
                      f"peak={report.get('audio', {}).get('peak')} active_dry={report.get('max_active_dry_sampled')}", flush=True)
        write_json(output / "benchmark.json", {"schema_version": 1, "reports": reports})
        if not all(report["valid"] for report in reports):
            parser.exit(2, "Completed with invalid measurements; see benchmark.json\n")
    except (OSError, ValueError, KeyError) as error:
        parser.exit(1, f"Load benchmark stopped: {error}\n")


if __name__ == "__main__":
    main()
