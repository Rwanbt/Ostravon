#!/usr/bin/env python3
"""Verify load PCM against the recorded Nexus report, preserving screening failures."""

import argparse
import json
import math
from pathlib import Path

from verify_capture import load_stereo


def verify(directory: Path) -> bool:
    report = json.loads((directory / "report.json").read_text(encoding="utf-8"))
    audio = report["audio"]
    frames = int(audio["frames"])
    rate = int(audio["rate_hz"])
    if frames <= 0 or rate <= 0 or report["elapsed_usec"] <= 0:
        raise ValueError("Invalid duration")
    left, right, peak_left, peak_right = load_stereo(directory / "response.f32le", frames)
    # Older retained screening reports accumulated energy in a float32 Vector2.
    # This numerical comparison allowance does not affect the screening criteria.
    energy_tolerance = 1e-9 if audio.get("energy_accumulator") == "float64" else 5e-5
    for actual, recorded in ((left, audio["left_energy"]), (right, audio["right_energy"])):
        if not math.isclose(actual, recorded, rel_tol=energy_tolerance, abs_tol=1e-12):
            raise ValueError("Recorded audio metrics disagree with PCM")
    if not math.isclose(max(peak_left, peak_right), audio["peak"], rel_tol=1e-9, abs_tol=1e-12):
        raise ValueError("Recorded peak disagrees with PCM")
    clock_error = frames / rate - report["elapsed_usec"] / 1e6
    if not math.isclose(clock_error, audio["capture_clock_minus_wall_s"], abs_tol=1e-8):
        raise ValueError("Recorded capture clock disagrees with duration")
    count = report["sources"]
    expected_events = count * report["requested_measure_seconds"]
    if report["expected_events"] != expected_events or len(report["positions_m"]) != count:
        raise ValueError("Invalid requested source or event count")
    reasons = []
    if not 0 < max(peak_left, peak_right) < 1:
        reasons.append("silent_or_clipped")
    if audio["discarded_frames"] != 0:
        reasons.append("capture_discarded")
    if (report["events_submitted"] != expected_events or report["observed_mix_sources"] != count
            or report["not_playing_after_submit"] != 0):
        reasons.append("source_or_event_count_mismatch")
    if abs(clock_error) >= 0.4:
        reasons.append("capture_clock_differs_from_wall_time")
    if report["invalid_reasons"] != reasons or report["valid"] != (not reasons):
        raise ValueError("Declared screening validity contradicts measurements")
    print(f"{directory}: PCM verified; screening {'PASS' if not reasons else 'FAIL'} ({', '.join(reasons)})")
    return not reasons


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directories", nargs="+", type=Path)
    args = parser.parse_args()
    all_valid = True
    for directory in args.directories:
        all_valid = verify(directory) and all_valid
    return 0 if all_valid else 2


if __name__ == "__main__":
    raise SystemExit(main())
