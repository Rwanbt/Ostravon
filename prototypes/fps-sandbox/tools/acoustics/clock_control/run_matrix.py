#!/usr/bin/env python3
"""Run the Godot clock-control matrix and verify every report against its exported PCM.

Dummy-driver runs prove numerical properties only, never hardware latency or perceived quality.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import subprocess
import sys

COUNTS = (0, 8, 16, 32, 64, 128)
DRIFT_LIMIT_S = 0.4  # historical short-screening threshold; never relax it here
PROJECT = Path(__file__).resolve().parent


def verify(report_path: Path) -> list[str]:
    """Recompute frames, energy, peak and hash from the PCM independently of Godot."""
    report = json.loads(report_path.read_text())
    pcm_path = report_path.with_name(report["pcm_f32_stereo"])
    raw = pcm_path.read_bytes()
    problems = []
    if len(raw) % 8:
        return [f"PCM size {len(raw)} is not whole stereo float frames"]
    samples = struct.unpack(f"<{len(raw) // 4}f", raw)
    if len(samples) // 2 != report["frames"]:
        problems.append(f"frames {len(samples) // 2} != report {report['frames']}")
    if hashlib.sha256(raw).hexdigest() != report["pcm_sha256"]:
        problems.append("PCM sha256 mismatch")
    if not all(math.isfinite(value) for value in samples):
        problems.append("non-finite samples")
    energy = math.fsum(value * value for value in samples)
    peak = max((abs(value) for value in samples), default=0.0)
    if not math.isclose(energy, report["energy"], rel_tol=1e-4, abs_tol=1e-12):
        problems.append(f"energy {energy} != report {report['energy']}")
    if not math.isclose(peak, report["peak"], rel_tol=1e-6, abs_tol=1e-12):
        problems.append(f"peak {peak} != report {report['peak']}")
    drift = len(samples) / 2 / report["rate"] - report["elapsed_s"]
    if not math.isclose(drift, report["drift_s"], abs_tol=1e-6):
        problems.append("drift mismatch")
    expected_valid = (abs(drift) < DRIFT_LIMIT_S and report["discarded"] == 0
                      and report["events"] == report["sources"] * report["seconds"]
                      and (report["sources"] == 0 or 0.0 < peak < 1.0))
    if expected_valid != report["valid"]:
        problems.append(f"validity {report['valid']} disagrees with recomputation {expected_valid}")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--stimulus", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--seconds", type=int, default=3)
    parser.add_argument("--repeats", type=int, default=1)
    parser.add_argument("--modes", nargs="+", choices=("2d", "3d"), default=["2d", "3d"])
    parser.add_argument("--counts", nargs="+", type=int, choices=COUNTS, default=list(COUNTS))
    parser.add_argument("--driver", default="Dummy", help="Godot --audio-driver value")
    args = parser.parse_args()
    out = args.out.resolve()
    if out.exists() and any(out.iterdir()):
        parser.error("Output must be absent or empty")
    if not 1 <= args.seconds <= 300 or args.repeats < 1:
        parser.error("seconds must be in [1, 300] and repeats >= 1")
    out.mkdir(parents=True, exist_ok=True)
    rows = []
    for repeat in range(args.repeats):
        for mode in args.modes:
            for count in args.counts:
                name = f"{args.driver.lower()}-{mode}-{count}-r{repeat}"
                report = out / f"{name}.json"
                command = [str(args.godot), "--headless", "--audio-driver", args.driver, "--path", str(PROJECT),
                           "--script", "control.gd", "--", str(count), str(args.seconds),
                           str(args.stimulus.resolve()), str(report), mode]
                if args.driver != "Dummy":
                    command.remove("--headless")
                    command[1:1] = ["--display-driver", "headless"]
                with (out / f"{name}.log").open("w") as log:
                    result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, check=False,
                                            timeout=args.seconds + 60)
                row = {"case": name, "exit_code": result.returncode}
                if report.exists():
                    data = json.loads(report.read_text())
                    row.update(valid=data["valid"], drift_s=data["drift_s"], driver=data["driver"],
                               block=data["mix_block_frames"].get("p50"),
                               interval_us=data["mix_growth_interval_us"].get("p50"),
                               problems=verify(report))
                else:
                    row["problems"] = ["no report"]
                rows.append(row)
                print(json.dumps(row), flush=True)
    (out / "matrix.json").write_text(json.dumps(rows, indent=2) + "\n")
    return int(any(row["exit_code"] != 0 or row["problems"] for row in rows))


if __name__ == "__main__":
    sys.exit(main())
