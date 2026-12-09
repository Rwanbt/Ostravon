#!/usr/bin/env python3
"""Run isolated real-time load cases and record process-wide CPU/RSS separately."""

import argparse
import json
import os
import shutil
import sys
import subprocess
import tempfile
from pathlib import Path

from acoustic_campaign import PROJECT, run_command, write_json

COUNTS = (8, 16, 32, 64, 128)
WORKLOADS = ("staggered", "burst", "continuous_direct")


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
        except (ValueError, subprocess.SubprocessError) as error:
            failure = str(error)
    report_path = target / "report.json"
    report = json.loads(report_path.read_text(encoding="utf-8")) if report_path.exists() else {
        "schema_version": 1, "backend": "gdscript_a3_reference", "workload": workload, "sources": count,
        "scene": scene, "valid": False, "invalid_reasons": ["engine_did_not_write_report"]}
    if failure:
        report["valid"] = False
        report["runner_failure"] = failure
    report["host_loadavg_start"] = load_start
    report["host_loadavg_end"] = list(os.getloadavg()) if hasattr(os, "getloadavg") else None
    if gnu_time and process_time.exists():
        elapsed, user, kernel, rss = process_time.read_text().splitlines()[-1].replace(",", ".").split()
        report["whole_process"] = {"valid": True, "wall_seconds": float(elapsed), "user_cpu_seconds": float(user),
                                   "kernel_cpu_seconds": float(kernel), "peak_rss_bytes": int(rss) * 1024,
                                   "scope": "startup+warmup+measurement+shutdown; all threads"}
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
