#!/usr/bin/env python3
"""Independently verify isolated Nexus/Godot captured PCM and diagnostics."""

from __future__ import annotations

import argparse
import json
import math
import struct
import sys
from pathlib import Path


def load_stereo(path: Path, expected_frames: int) -> tuple[float, float, float, float]:
    raw = path.read_bytes()
    if len(raw) != expected_frames * 8:
        raise ValueError(f"{path.name}: expected {expected_frames * 8} bytes, got {len(raw)}")
    left_energy = 0.0
    right_energy = 0.0
    left_peak = 0.0
    right_peak = 0.0
    for left, right in struct.iter_unpack("<ff", raw):
        if not (math.isfinite(left) and math.isfinite(right)):
            raise ValueError(f"{path.name}: nonfinite audio sample")
        left_energy += left * left
        right_energy += right * right
        left_peak = max(left_peak, abs(left))
        right_peak = max(right_peak, abs(right))
    return left_energy, right_energy, left_peak, right_peak


def verify_wet(directory: Path, rate: int) -> tuple[float, float, float, float]:
    meta = json.loads((directory / "wet-metadata.json").read_text(encoding="utf-8"))
    if meta["sample_rate_hz"] != rate or meta["discarded_frames"] != 0:
        raise ValueError("Wet capture rate or discarded-frame mismatch")
    if not 0 < meta["destination_index"] < meta["bus_index"]:
        raise ValueError("Wet bus must be processed before its destination")
    if min(meta["baseline_frames"], meta["response_frames"]) <= 0:
        raise ValueError("Missing wet capture frames")
    baseline = load_stereo(directory / "wet-baseline.f32le", int(meta["baseline_frames"]))
    if max(baseline[2:]) > 1e-4:
        raise ValueError("Wet baseline contaminated by audio")
    return load_stereo(directory / "wet-response.f32le", int(meta["response_frames"]))


def verify(directory: Path) -> bool:
    meta = json.loads((directory / "metadata.json").read_text(encoding="utf-8"))
    required = {
        "schema_version": 1,
        "sample_format": "f32le_interleaved_stereo",
        "capture_bus": "Effects/pre_limiter",
        "stimulus_format": "s16le_mono",
    }
    for key, expected in required.items():
        if meta.get(key) != expected:
            raise ValueError(f"{key}: expected {expected!r}, got {meta.get(key)!r}")
    if int(meta["sample_rate_hz"]) < 8000:
        raise ValueError("Invalid sample rate")
    if int(meta.get("discarded_frames", -1)) != 0:
        raise ValueError("Dropped audio frames")
    baseline = load_stereo(directory / "baseline.f32le", int(meta["baseline_frames"]))
    response = load_stereo(directory / "response.f32le", int(meta["response_frames"]))
    for measured, recorded in zip(response[:2], meta["energy"]):
        if abs(measured - float(recorded)) > max(1e-9, abs(measured) * 2e-5):
            raise ValueError("Recorded energy does not match raw audio frames")
    stimulus = (directory / "stimulus.s16le").read_bytes()
    if len(stimulus) != int(meta["stimulus_frames"]) * 2:
        raise ValueError("Stimulus byte count mismatch")
    offset = int(meta["stimulus_offset_frames"])
    amplitude = int(meta["stimulus_amplitude_s16"])
    if not (0 <= offset < int(meta["stimulus_frames"])):
        raise ValueError("Stimulus offset out of bounds")
    if struct.unpack_from("<h", stimulus, offset * 2)[0] != amplitude:
        raise ValueError("Stimulus amplitude mismatch")
    active = response[0] > 1e-14 or response[1] > 1e-14
    mode = str(meta["capture_mode"])
    diag = meta.get("diagnostics", {})
    mix_calls = diag.get("mix_calls")
    if mode == "nexus" and (not isinstance(mix_calls, int) or mix_calls <= 0):
        active = False
    if baseline[2] > 1e-4 or baseline[3] > 1e-4:
        raise ValueError(f"Baseline contaminated by audio: {baseline[2:4]}")
    if bool(meta.get("valid")) != active:
        raise ValueError("Metadata validity contradicts captured audio and native diagnostics")
    if meta.get("backend_settings", {}).get("wet_bus"):
        wet = verify_wet(directory, int(meta["sample_rate_hz"]))
        print(f"{directory.name}: wet energy={sum(wet[:2]):.12g}")
    sample_count = int(meta["response_frames"])
    rms_l = math.sqrt(response[0] / sample_count)
    rms_r = math.sqrt(response[1] / sample_count)
    print(f"{directory.name}: {'VALID' if active else 'INVALID'} mode={mode} "
          f"rate={meta['sample_rate_hz']}Hz frames={sample_count} "
          f"RMS=({rms_l:.8f},{rms_r:.8f}) mix_calls={mix_calls}")
    return active


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directories", type=Path, nargs="+", help="Captures with metadata.json and raw audio")
    args = parser.parse_args()
    all_valid = True
    for directory in args.directories:
        try:
            all_valid = verify(directory) and all_valid
        except (OSError, KeyError, TypeError, ValueError, json.JSONDecodeError) as error:
            all_valid = False
            print(f"{directory}: INVALID ({error})", file=sys.stderr)
    return 0 if all_valid else 2


if __name__ == "__main__":
    raise SystemExit(main())
