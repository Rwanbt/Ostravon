#!/usr/bin/env python3
"""Run controlled eight-source OMG CPU comparisons, preserving failed cases."""
import argparse
import json
from pathlib import Path
import subprocess
import sys


REDUCED = ("--quality", "0", "--rays", "128", "--bounces", "2", "--late-rays", "16")
RUNG_ZERO = ("--render-budget", "0")
CASES = {
    "full-r1": (),
    "full-r0": RUNG_ZERO,
    "reduced-r0": REDUCED + RUNG_ZERO,
    "reduced-v65-r0": REDUCED + RUNG_ZERO + ("--engine-version", "v65"),
    "reduced-no-diffraction-r0": REDUCED + RUNG_ZERO + ("--no-diffraction",),
    "reduced-v65-no-diffraction-r0": REDUCED + RUNG_ZERO + ("--engine-version", "v65", "--no-diffraction"),
    "reduced-v3-r0": REDUCED + RUNG_ZERO + ("--engine-version", "v3"),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", required=True, type=Path)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    out = args.out.resolve()
    if not out.is_dir() or any(out.iterdir()):
        parser.error("Output must be an existing empty directory")
    common = [sys.executable, str(Path(__file__).with_name("capture.py")),
              "--reference", str(args.reference.resolve()), "--godot", str(args.godot.resolve()),
              "--sources", "8", "--warmup", "1", "--seconds", "3", "--native-record", "--verbose"]
    results = []
    for name, options in CASES.items():
        folder = out / name
        folder.mkdir()
        command = common + ["--out", str(folder), *options]
        with (out / f"{name}.log").open("w") as log:
            result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, check=False)
        results.append({"case": name, "command": command, "exit_code": result.returncode})
        (out / "campaign.json").write_text(json.dumps(results, indent=2) + "\n")
        print(f"{name}: exit={result.returncode}", flush=True)
    return int(any(row["exit_code"] != 0 for row in results))


if __name__ == "__main__":
    sys.exit(main())
