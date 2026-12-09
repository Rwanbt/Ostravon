#!/usr/bin/env python3
"""Capture the reference and replay its actual fixtures with isolated backend drivers."""

import argparse
import hashlib
import json
import os
import subprocess
import tempfile
from pathlib import Path

from acoustic_metrics import analyze

PROJECT = Path(__file__).resolve().parents[2]
# IDs remain stable for A/B analysis; durations include tails, not just shots.
CASES = (
    ("00-field-front", 0, 3, 0, {}),
    ("00-field-left", 0, 3, 0, {"side": -1}),
    ("00-field-right", 0, 3, 0, {"side": 1}),
    ("00-field-far", 0, 3, 0, {"distance-index": 4}),
    ("01-facade", 1, 4, 4, {}),
    ("02-reflection", 2, 4, 4, {}),
    ("03-corner", 3, 4, 4, {}),
    ("04-door-open", 4, 4, 4, {"door": "open"}),
    ("04-door-closed", 4, 4, 4, {"door": "closed"}),
    ("05-room-closed", 5, 12, 4, {"door": "closed"}),
    ("05-room-open", 5, 12, 4, {"door": "open"}),
    ("06-warehouse", 6, 12, 4, {}),
    ("07-tunnel", 7, 12, 4, {}),
    ("08-absorbent", 8, 12, 4, {}),
    ("09-rotated", 9, 12, 4, {"door": "closed", "listener-yaw": 37}),
    ("10-l-corridor", 10, 4, 4, {}),
    ("11-narrow-closed", 11, 4, 4, {"door-fraction": 0}),
    ("11-narrow-partial", 11, 4, 4, {"door-fraction": 0.4}),
    ("11-narrow-open", 11, 4, 4, {"door-fraction": 1}),
    ("12-above", 12, 3, 0, {}),
    ("13-below", 13, 3, 0, {}),
    ("14-rear", 14, 3, 0, {}),
)


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False, allow_nan=False) + "\n", encoding="utf-8")


def run_command(command, log, timeout, user_home):
    env = os.environ.copy()
    for key in ("XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "APPDATA", "LOCALAPPDATA"):
        location = user_home / key
        location.mkdir()
        env[key] = str(location)
    with log.open("wb") as handle:
        subprocess.run(command, env=env, stdout=handle, stderr=subprocess.STDOUT, check=True, timeout=timeout)
    content = log.read_text(encoding="utf-8", errors="replace")
    if "SCRIPT ERROR" in content or any(line.startswith("ERROR:") for line in content.splitlines()):
        raise ValueError(f"Engine error in {log}")


def reference_capture(godot, output, case):
    name, scene, seconds, mode, overrides = case
    target = output / name
    target.mkdir()
    with tempfile.TemporaryDirectory(prefix="ostravon-acoustic-") as temporary:
        command = [godot, "--headless", "--audio-driver", "Dummy", "--max-fps", "60", "--path", str(PROJECT),
                   "--script", "res://tests/acoustic_impulse_probe.gd", "--", f"--out={target}",
                   f"--scene={scene}", f"--seconds={seconds}", f"--mode={mode}"]
        command.extend(f"--{key}={value}" for key, value in overrides.items())
        run_command(command, output / f"{name}.log", seconds + 45, Path(temporary))
    return target


def replay_capture(adapter, output, reference):
    """Driver boundary: actual reference geometry/stimulus are inputs, not inferred labels."""
    target = output / reference.name
    target.mkdir()
    with tempfile.TemporaryDirectory(prefix="ostravon-native-") as temporary:
        run_command([*adapter, "--reference", str(reference), "--out", str(target)],
                    output / f"{reference.name}.log", 180, Path(temporary))
    verify_replay(reference, target)
    return target


def verify_replay(reference, target):
    expected = json.loads((reference / "metadata.json").read_text(encoding="utf-8"))
    observed = json.loads((target / "metadata.json").read_text(encoding="utf-8"))
    if observed["backend"] == expected["backend"]:
        raise ValueError("Replay must identify its actual backend")
    for field in ("fixtures", "source_m", "listener_m", "listener_forward", "listener_up", "sample_rate_hz",
                  "stimulus_format", "stimulus_frames", "stimulus_offset_frames", "stimulus_amplitude_s16",
                  "requested_capture_seconds"):
        if observed.get(field) != expected[field]:
            raise ValueError(f"Non-comparable replay metadata: {field}")
    if (target / "stimulus.s16le").read_bytes() != (reference / "stimulus.s16le").read_bytes():
        raise ValueError("Replay stimulus differs from reference")
    if observed.get("capture_bus") != expected["capture_bus"] and not observed.get("backend_settings", {}).get("capture_stage"):
        raise ValueError("Different capture bus requires explicit native capture stage")
    if not observed.get("backend_settings"):
        raise ValueError("Replay must identify backend settings and gain mapping")


def selected_cases(names):
    chosen = [case for case in CASES if not names or case[0] in names]
    if names and len(chosen) != len(set(names)):
        raise ValueError("Unknown case name")
    return chosen


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--case", action="append", default=[])
    parser.add_argument("--reference", type=Path, help="Existing reference campaign directory")
    parser.add_argument("--adapter", nargs=argparse.REMAINDER, help="Native driver executable and fixed arguments (last option)")
    args = parser.parse_args()
    try:
        if bool(args.reference) != bool(args.adapter):
            raise ValueError("Replay requires both --reference and --adapter")
        output = args.out.resolve()
        output.mkdir(parents=True, exist_ok=False)
        reports = []
        for case in selected_cases(args.case):
            name = case[0]
            captured = (replay_capture(args.adapter, output, args.reference.resolve() / name)
                        if args.reference else reference_capture(args.godot, output, case))
            metrics = analyze(captured)
            metrics["case_id"] = name
            metrics["capture_metadata_sha256"] = hashlib.sha256((captured / "metadata.json").read_bytes()).hexdigest()
            write_json(output / f"{name}.metrics.json", metrics)
            reports.append(metrics)
            print(f"CAPTURE {name}: valid={metrics['analysis_valid']}, signal={metrics['signal_valid']}, peak={metrics['peak']:.7g}", flush=True)
        write_json(output / "campaign.json", {"schema_version": 1, "cases": reports})
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        parser.exit(1, f"Campaign stopped: {error}\n")


if __name__ == "__main__":
    main()
