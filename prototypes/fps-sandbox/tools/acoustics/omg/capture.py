#!/usr/bin/env python3
"""Replay reference fixtures using an isolated OMG Audio Godot project."""
import argparse
import csv
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from audio_driver import DRIVERS, driver_options  # noqa: E402

ROOT = Path(__file__).resolve().parents[5]
BASE = ROOT / "build/audio-native-qualification/omg"
PIN = "4f8ff13e48fb9e96a59b0b1a607b9d33ac01a869"
BASELINE_LIBRARY = BASE / "target/release/libomg_godot.so"
# The pre-measured instrumented build (see INSTRUMENTATION.md); checked for the expected hash
# so an --instrumented run can never silently load the baseline extension instead.
INSTRUMENTED_LIBRARY = BASE / "target-instrumented/release/libomg_godot.so"
# WHY a second explicit range and not a wider default: a 300 s window holds a 30 s buffer's
# worth of PCM in RAM, so extending the ordinary screening range would change every caller's
# memory profile. Long windows must be asked for by name.
LONG_SECONDS_RANGE = (120, 600)


def validate_load_duration(warmup: int, seconds: int, long: bool) -> str | None:
    """Return a rejection message, or None when the load window is allowed."""
    if not 1 <= warmup <= 30:
        return "Invalid warmup"
    upper = LONG_SECONDS_RANGE[1] if long else 60
    lower = LONG_SECONDS_RANGE[0] if long else 2
    if not lower <= seconds <= upper:
        return f"Invalid load durations (long windows are {lower}-{upper} s)"
    return None


def callback_summary(out, rate, dropped):
    try:
        with (out / "native.wav.csv").open(newline="") as stream:
            rows = list(csv.DictReader(stream))
        frames = [int(row["frames"]) for row in rows]
        times = sorted(int(row["take_us"]) for row in rows)
        late = sum(int(row["late"]) for row in rows)
        wav = (out / "native.wav").read_bytes()
        # The pinned native recorder writes a fixed 44-byte IEEE-float header.
        header = struct.unpack_from("<4sI4s4sIHHIIHH4sI", wav)
        expected = (b"RIFF", len(wav) - 8, b"WAVE", b"fmt ", 16, 3, 2,
                    rate, rate * 8, 8, 32, b"data", len(wav) - 44)
        if header != expected or (len(wav) - 44) % 8:
            raise ValueError("Invalid native WAV header or payload size")
        if not times or any(frame <= 0 for frame in frames) or times[0] < 0:
            raise ValueError("Empty or invalid callback data")
        wav_frames = (len(wav) - 44) // 8
        if any(not math.isfinite(value) for (value,) in struct.iter_unpack("<f", wav[44:])):
            raise ValueError("Non-finite samples in native recording")
    except (OSError, KeyError, ValueError, struct.error) as error:
        return {"valid": False, "reason": str(error)}
    return {"valid": dropped == 0 and wav_frames == sum(frames), "callbacks": len(rows), "frames": sum(frames),
            "wav_frames": wav_frames,
            "dropped_recording_frames": dropped, "late_frames": late,
            "take_usec_mean": sum(times) / len(times),
            "take_usec_p95": times[math.ceil(0.95 * len(times)) - 1],
            "take_usec_max": times[-1],
            "takes_over_nominal_block_time": sum(int(row["take_us"]) >= frame * 1e6 / rate
                                                  for row, frame in zip(rows, frames)),
            "scope": "Native OutputReader.read including ring copy, lock wait and fallback render; excludes other Godot mix work"}


def select_library_sha256(library: Path) -> str:
    """Hash of an extension file: used both to admit the instrumented build and to record it."""
    return hashlib.sha256(library.read_bytes()).hexdigest()


def select_library(instrumented: bool) -> Path:
    """Return the extension to mount, honouring the expected instrumented build identity."""
    if not instrumented:
        return BASELINE_LIBRARY
    if not INSTRUMENTED_LIBRARY.is_file():
        raise SystemExit(f"Instrumented library missing: {INSTRUMENTED_LIBRARY}")
    expected = {line.split()[0] for line in
                (BASE / "checksums-instrumented.txt").read_text().splitlines() if line.strip()}
    actual = select_library_sha256(INSTRUMENTED_LIBRARY)
    if actual not in expected:
        raise SystemExit(f"Instrumented library does not match its recorded checksum: {actual}")
    return INSTRUMENTED_LIBRARY


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--godot", type=Path, required=True,
                        help="Absolute path to the Godot executable (not a shell wrapper)")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--sources", type=int, choices=(8, 16, 32, 64, 128))
    mode.add_argument("--lifecycle", choices=("idle", "bus", "world-offline", "world-realtime", "world-stop"))
    parser.add_argument("--audio-driver", choices=DRIVERS, default="Dummy")
    parser.add_argument("--warmup", type=int, default=1)
    parser.add_argument("--seconds", type=int, default=3)
    parser.add_argument("--quality", type=int, choices=(-1, 0, 1, 2, 3), default=2)
    parser.add_argument("--render-budget", type=int, choices=(-1, 0, 1, 2, 3, 4), default=1)
    parser.add_argument("--rays", type=int, default=0)
    parser.add_argument("--bounces", type=int, default=0)
    parser.add_argument("--late-rays", type=int, default=0)
    parser.add_argument("--engine-version", choices=("v66", "v65", "v3"), default="v66")
    parser.add_argument("--no-diffraction", action="store_true")
    parser.add_argument("--no-portals", action="store_true")
    parser.add_argument("--native-record", action="store_true")
    parser.add_argument("--verbose", action="store_true")
    parser.add_argument("--compute", choices=("cpu", "gpu"), default="cpu")
    parser.add_argument("--long", action="store_true",
                        help=f"Allow the long-window range: --seconds {LONG_SECONDS_RANGE[0]}..{LONG_SECONDS_RANGE[1]}")
    parser.add_argument("--instrumented", action="store_true",
                        help="Load the instrumented extension and poll its counters once per second")
    parser.add_argument("--gpu-ready-seconds", type=int, default=0,
                        help="Separate bounded GPU readiness wait before workload warmup")
    args = parser.parse_args()
    if min(args.rays, args.bounces, args.late_rays) < 0:
        parser.error("Tracer overrides must be nonnegative (zero = tier default)")
    if not 0 <= args.gpu_ready_seconds <= 60 or (args.gpu_ready_seconds and args.compute != "gpu"):
        parser.error("GPU readiness wait must be 0..60 seconds and requires GPU compute")
    if not args.sources and (args.quality, args.render_budget, args.rays, args.bounces, args.late_rays, args.compute) != (2, 1, 0, 0, 0, "cpu"):
        parser.error("Budget/compute overrides are supported only by the load probe")
    if not args.sources and (args.engine_version != "v66" or args.no_diffraction or args.no_portals or args.native_record):
        parser.error("Engine switches are supported only by the load probe")
    reference, out = args.reference.resolve(), args.out.resolve()
    if not out.is_dir() or any(out.iterdir()):
        parser.error("Output must be an existing empty directory")
    source = BASE / "source"
    pin = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
    if pin != PIN:
        parser.error("Unexpected OMG commit")
    rate = int(json.loads((reference / "metadata.json").read_text())["sample_rate_hz"])
    library = select_library(args.instrumented)
    if not library.is_file():
        parser.error("Build native Linux library first")
    with tempfile.TemporaryDirectory(prefix="capture-", dir=BASE) as folder:
        project = Path(folder)
        (project / "bin").mkdir()
        (project / "home").mkdir()
        shutil.copy2(library, project / "bin/libomg_godot.so")
        script = "load.gd" if args.sources else "lifecycle.gd" if args.lifecycle else "capture.gd"
        shutil.copy2(Path(__file__).with_name(script), project)
        shutil.copy2(Path(__file__).with_name("shutdown.gd"), project)
        shutil.copy2(source / "demo/godot/omg_audio.gdextension", project)
        (project / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="OMG qualification"\n'
            f'[audio]\ndriver/mix_rate={rate}\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n'
        )
        (project / ".godot").mkdir()
        (project / ".godot/extension_list.cfg").write_text("res://omg_audio.gdextension\n")
        sandbox_audio, godot_audio = driver_options(args.audio_driver)
        cmd = ["bwrap", "--unshare-all", "--die-with-parent",
               "--ro-bind", "/usr", "/usr", "--symlink", "usr/lib", "/lib",
               "--symlink", "usr/lib64", "/lib64", "--symlink", "usr/bin", "/bin",
               "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp",
               "--ro-bind", str(args.godot.resolve()), "/godot",
               "--bind", str(project), "/project", "--ro-bind", str(reference), "/reference",
               "--bind", str(out), "/output", "--clearenv", "--setenv", "HOME", "/project/home",
               "--setenv", "PATH", "/usr/bin", *sandbox_audio, "--chdir", "/project",
               "/godot", *godot_audio, "--max-fps", "60",
               "--path", "/project", "-s", script, "--", "/reference", "/output"]
        if args.verbose:
            cmd.insert(cmd.index("/godot") + 1, "--verbose")
        if args.compute == "gpu":
            # Expose only GPU nodes, retaining the isolated HOME and network.
            mounts = ["--ro-bind", "/sys", "/sys"]
            devices = sorted(Path("/dev").glob("nvidia*")) + sorted(Path("/dev/dri").glob("renderD*"))
            if not devices:
                parser.error("No GPU device nodes available")
            for device in devices:
                if device.is_char_device():
                    mounts.extend(("--dev-bind", str(device), str(device)))
            cmd[cmd.index("--tmpfs"):cmd.index("--tmpfs")] = mounts
        if args.sources:
            duration_error = validate_load_duration(args.warmup, args.seconds, args.long)
            if duration_error:
                parser.error(duration_error)
            cmd.extend(map(str, (args.sources, args.warmup, args.seconds, args.quality,
                                 args.render_budget, args.rays, args.bounces, args.late_rays, args.compute,
                                 args.gpu_ready_seconds, args.engine_version,
                                 int(args.no_diffraction), int(args.no_portals), int(args.native_record))))
            # One extra positional argument: the polling switch is part of the script contract.
            cmd.append(f"{args.instrumented:d}")
            start_load = os.getloadavg()
            timing = out / "process.time"
            executable_index = cmd.index("/godot", cmd.index("--chdir") + 2)
            command = cmd[:executable_index] + ["/usr/bin/time", "-f", "%e %U %S %M",
                                               "-o", "/output/process.time"] + cmd[executable_index:]
            result = subprocess.run(command, check=False, timeout=args.warmup + args.seconds + args.gpu_ready_seconds + 60,
                                    env={"PATH": os.defpath})
            report_path = out / "report.json"
            if report_path.exists():
                report = json.loads(report_path.read_text())
                report["host_loadavg_start"] = start_load
                report["host_loadavg_end"] = os.getloadavg()
                report["host_concurrent_workload"] = True
                report["native_library"] = {"path": library.name, "sha256": select_library_sha256(library),
                                            "instrumented_requested": args.instrumented}
                report["runner_exit_code"] = result.returncode
                if args.native_record:
                    report["native_callback_timing"] = callback_summary(out, rate, report["native_recording_dropped_frames"])
                if timing.exists():
                    elapsed, user, kernel, rss = timing.read_text().splitlines()[-1].split()
                    report["whole_process"] = {"valid": True, "wall_seconds": float(elapsed),
                        "user_cpu_seconds": float(user), "kernel_cpu_seconds": float(kernel),
                        "peak_rss_bytes": int(rss) * 1024,
                        "scope": "startup+warmup+measurement+shutdown; all threads"}
                report_path.write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
            result.check_returncode()
            return
        if args.lifecycle:
            subprocess.run(cmd + [args.lifecycle], check=True, timeout=30, env={"PATH": os.defpath})
            return
        subprocess.run(cmd, check=True, timeout=100, env={"PATH": os.defpath})
        # Godot JSON round-trips integers as floats. Restore integer schema
        # fields only after validating their exact integral representation.
        metadata_path = out / "metadata.json"
        metadata = json.loads(metadata_path.read_text())
        for field in ("schema_version", "sample_rate_hz", "baseline_frames",
                      "response_frames", "discarded_frames", "stimulus_frames",
                      "stimulus_offset_frames", "stimulus_amplitude_s16"):
            value = metadata[field]
            if not isinstance(value, (int, float)) or int(value) != value:
                raise ValueError(f"Non-integral capture field: {field}")
            metadata[field] = int(value)
        metadata_path.write_text(json.dumps(metadata, indent=2, allow_nan=False) + "\n")


if __name__ == "__main__":
    main()
