#!/usr/bin/env python3
"""Replay A3.8 snapshots through the patched Nexus project in an isolated sandbox."""

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from audio_driver import DRIVERS, driver_options  # noqa: E402

ROOT = Path(__file__).resolve().parents[5]
BASE = ROOT / "build/audio-native-qualification/nexus"
# WHY a second explicit range and not a wider default: a 300 s window holds a 30 s buffer's
# worth of PCM in RAM, so extending the ordinary screening range would change every caller's
# memory profile. Long windows must be asked for by name.
LONG_SECONDS_RANGE = (120, 600)


def validate_duration(warmup: int, seconds: int, long: bool) -> str | None:
    """Return a rejection message, or None when the request lies within an allowed range."""
    if not 1 <= warmup <= 60:
        return "Invalid warmup"
    upper = LONG_SECONDS_RANGE[1] if long else 120
    lower = LONG_SECONDS_RANGE[0] if long else 1
    if not lower <= seconds <= upper:
        return f"Invalid screening duration (long windows are {lower}-{upper} s)"
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--godot", required=True, type=Path, help="Absolute native Godot executable")
    parser.add_argument("--tracer", choices=("default", "embree"), default="default")
    parser.add_argument("--static-snapshot", action="store_true", help="Diagnostic control; freeze dynamic fixtures as static")
    parser.add_argument("--reflection-type", type=int, choices=(0, 1, 2), default=0)
    parser.add_argument("--sources", type=int, choices=(8, 16, 32, 64, 128))
    parser.add_argument("--audio-driver", choices=DRIVERS, default="Dummy")
    parser.add_argument("--warmup", type=int, default=1)
    parser.add_argument("--seconds", type=int, default=3)
    parser.add_argument("--rays", type=int, choices=(8, 16, 32, 64, 128), default=128,
                        help="Realtime reflection ray count for load screening")
    parser.add_argument("--profile", choices=("direct", "occlusion", "reflections", "full", "selective", "dynamic"), default="full",
                        help="Load ablation: direct HRTF plus optional direct simulation and/or reflections")
    parser.add_argument("--reflected-sources", type=int, choices=(0, 1, 2, 4, 8),
                        help="Reflection budget for selective (static) or dynamic profiles (16 or 32 total sources)")
    parser.add_argument("--scenario", choices=("agitated", "realistic"), default="agitated")
    parser.add_argument("--overlap", action="store_true", help="Dynamic profile only: allow K+1 during handoffs")
    parser.add_argument("--long", action="store_true",
                        help=f"Allow the long-window range: --seconds {LONG_SECONDS_RANGE[0]}..{LONG_SECONDS_RANGE[1]}")
    args = parser.parse_args()
    reference, output = args.reference.resolve(), args.out.resolve()
    if not output.is_dir() or any(output.iterdir()):
        parser.error("Output must be an existing empty directory")
    duration_error = validate_duration(args.warmup, args.seconds, args.long)
    if duration_error:
        parser.error(duration_error)
    if args.sources and args.static_snapshot:
        parser.error("Static snapshot control is only available for impulse replay")
    if not args.sources and args.rays != 128:
        parser.error("--rays is only available for load screening")
    if not args.sources and args.profile != "full":
        parser.error("--profile is only available for load screening")
    if args.profile in ("direct", "occlusion") and args.rays != 128:
        parser.error("--rays has no effect when reflections are disabled")
    if args.profile in ("selective", "dynamic"):
        if args.sources not in (16, 32) or args.reflected_sources is None or args.reflection_type != 0:
            parser.error("Budgeted profiles require 16/32 sources, a reflection budget and convolution")
        if args.profile == "dynamic" and args.reflected_sources == 0:
            parser.error("Dynamic profile requires a non-zero budget")
    elif args.reflected_sources is not None:
        parser.error("--reflected-sources requires --profile selective or dynamic")
    if (args.overlap or args.scenario != "agitated") and args.profile != "dynamic":
        parser.error("--scenario/--overlap require --profile dynamic")
    try:
        with args.godot.open("rb") as executable:
            if executable.read(4) != b"\x7fELF":
                parser.error("--godot must point to the native Linux ELF binary, not a shell launcher")
    except OSError as error:
        parser.error(f"Cannot open Godot binary: {error}")
    prepared = BASE / "project-src-api44"
    if not (prepared / "project.godot").is_file():
        parser.error("Prepare the patched isolated Nexus project as described in README.md")
    with tempfile.TemporaryDirectory(prefix="replay-", dir=BASE) as folder:
        project = Path(folder)
        shutil.copytree(prepared, project, dirs_exist_ok=True)
        shutil.copy2(Path(__file__).with_name("nexus_probe.gd"), project)
        if args.sources:
            shutil.copy2(Path(__file__).with_name("load.gd"), project)
            shutil.copy2(Path(__file__).with_name("load_scenarios.gd"), project)
            shutil.copy2(Path(__file__).parent.parent / "reflection_budget.gd", project)
        sandbox_audio, godot_audio = driver_options(args.audio_driver)
        command = ["bwrap", "--unshare-all", "--die-with-parent", "--ro-bind", "/usr", "/usr",
                   "--symlink", "usr/lib", "/lib", "--symlink", "usr/lib64", "/lib64", "--symlink", "usr/bin", "/bin",
                   "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp",
                   "--ro-bind", str(args.godot.resolve()), "/godot", "--bind", str(project), "/project",
                   "--ro-bind", str(reference), "/reference", "--bind", str(output), "/output",
                   "--clearenv", "--setenv", "HOME", "/tmp", "--setenv", "PATH", "/usr/bin",
                   *sandbox_audio, "--chdir", "/project", "/godot", *godot_audio, "--max-fps", "60",
                   "--path", "/project", "-s", "res://load.gd" if args.sources else "res://nexus_probe.gd",
                   "--", "--out=/output", "--reference=/reference",
                   "--mode=nexus", "--direction=left", "--geometry=none", "--check-virtual=true",
                   f"--tracer={args.tracer}", f"--reflection-type={args.reflection_type}",
                   f"--static-snapshot={str(args.static_snapshot).lower()}"]
        if args.sources:
            command.extend([f"--sources={args.sources}", f"--warmup={args.warmup}", f"--seconds={args.seconds}",
                            f"--clock-ticks={os.sysconf('SC_CLK_TCK')}", f"--rays={args.rays}",
                            f"--profile={args.profile}"])
            if args.reflected_sources is not None:
                command.append(f"--reflected-sources={args.reflected_sources}")
            if args.profile == "dynamic":
                command.extend([f"--scenario={args.scenario}", f"--overlap={str(args.overlap).lower()}"])
        result = subprocess.run(command, timeout=max(100, 4 * (args.warmup + args.seconds)), env={"PATH": os.defpath})
        raise SystemExit(result.returncode if result.returncode >= 0 else 128 - result.returncode)


if __name__ == "__main__":
    main()
