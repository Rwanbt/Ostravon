#!/usr/bin/env python3
"""Offline broadband and octave-band impulse diagnostics, not ISO certification."""

import argparse
import json
import math
import struct
from array import array
from pathlib import Path
from functools import lru_cache

from acoustic_spectrum import binaural_diagnostics, octave_filter, octave_responses, stereo_energy

BIN_SECONDS = 0.01
TAIL_SECONDS = 0.5
MIN_FIT_POINTS = 8
MIN_R_SQUARED = 0.95
NOISE_MARGIN_DB = 15.0


def energy_db(ratio):
    return 10.0 * math.log10(ratio) if ratio > 0 else None


def exact_int(value, name):
    # Godot JSON round-trips numbers as floats. Accept only exact integer
    # values; never round sample counts or accept booleans as numbers.
    if type(value) not in (int, float) or not math.isfinite(value) or int(value) != value:
        raise ValueError(f"Invalid integer field: {name}")
    return int(value)


def read_stereo_samples(path, expected_frames):
    expected_frames = exact_int(expected_frames, "frame count")
    if expected_frames <= 0:
        raise ValueError(f"Invalid frame count: {path.name}")
    if path.stat().st_size != expected_frames * 8:
        raise ValueError(f"Frame count mismatch: {path.name}")
    left_samples, right_samples = array("d"), array("d")
    left_energy = right_energy = peak = 0.0
    for left, right in struct.iter_unpack("<ff", path.read_bytes()):
        if not math.isfinite(left) or not math.isfinite(right):
            raise ValueError(f"Non-finite sample: {path.name}")
        left_energy += left * left
        right_energy += right * right
        left_samples.append(left)
        right_samples.append(right)
        peak = max(peak, abs(left), abs(right))
    return left_samples, right_samples, left_energy, right_energy, peak


def read_stereo(path, expected_frames):
    left, right, left_energy, right_energy, peak = read_stereo_samples(path, expected_frames)
    return stereo_energy(left, right), left_energy, right_energy, peak


def decay_curve(energy, rate, total):
    width = max(1, round(rate * BIN_SECONDS))
    bins = [sum(energy[start:start + width]) for start in range(0, len(energy), width)]
    cumulative = 0.0
    points = []
    for index in range(len(bins) - 1, -1, -1):
        cumulative += bins[index]
        if cumulative > 0.0:
            points.append((index * width / rate, energy_db(cumulative / total)))
    return list(reversed(points))


def fit_decay(points, high_db, low_db, noise_bound_db):
    if noise_bound_db is not None and noise_bound_db > low_db - NOISE_MARGIN_DB:
        return {"valid": False, "reason": "insufficient_noise_margin_or_unsettled_tail"}
    selected = [(time, db) for time, db in points if low_db <= db <= high_db + 1e-8]
    if len(selected) < MIN_FIT_POINTS or points[-1][1] > low_db:
        return {"valid": False, "reason": "insufficient_decay_samples_or_window"}
    if selected[0][1] < high_db - 2 or selected[-1][1] > low_db + 2:
        return {"valid": False, "reason": "decay_interval_not_resolved"}
    count = len(selected)
    mean_time = sum(time for time, _ in selected) / count
    mean_db = sum(db for _, db in selected) / count
    variance = sum((time - mean_time) ** 2 for time, _ in selected)
    slope = sum((time - mean_time) * (db - mean_db) for time, db in selected) / variance
    residual = sum((db - mean_db - slope * (time - mean_time)) ** 2 for time, db in selected)
    variation = sum((db - mean_db) ** 2 for _, db in selected)
    r_squared = 1.0 - residual / variation if variation else 0.0
    if slope >= 0.0 or r_squared < MIN_R_SQUARED:
        return {"valid": False, "reason": "nonlinear_decay", "r_squared": r_squared}
    return {"valid": True, "extrapolated_decay_seconds": -60.0 / slope,
            "fit_range_db": [high_db, low_db], "slope_db_per_second": slope,
            "r_squared": r_squared, "fit_points": count}


def crossing_time(points, threshold):
    for (first_time, first_db), (second_time, second_db) in zip(points, points[1:]):
        if first_db >= threshold >= second_db and second_db < first_db:
            fraction = (threshold - first_db) / (second_db - first_db)
            return first_time + fraction * (second_time - first_time)
    return None


def measured_sixty_db(points, noise_bound_db):
    fit = fit_decay(points, -5, -65, noise_bound_db)
    if not fit["valid"]:
        return fit
    start, stop = crossing_time(points, -5), crossing_time(points, -65)
    if start is None or stop is None:
        return {"valid": False, "reason": "sixty_db_crossings_not_resolved"}
    return {**fit, "measured_60db_interval_seconds": stop - start}


def measure_decay(energy, rate, baseline_power):
    if rate <= 0 or len(energy) < rate * TAIL_SECONDS:
        raise ValueError("Response is too short or sample rate invalid")
    peak = max(energy)
    threshold = max(peak * 1e-6, baseline_power * 100.0)
    onset = next((index for index, value in enumerate(energy) if value > threshold), None)
    if onset is None:
        return {"signal_valid": False, "reason": "no_distinguishable_signal", "decay": {}}
    active = energy[onset:]
    total = sum(active)
    tail_frames = min(len(active), max(1, round(rate * TAIL_SECONDS)))
    tail_power = sum(active[-tail_frames:]) / tail_frames
    # Do not extrapolate into a noise-dominated or still-decaying capture.
    noise_bound_db = energy_db(max(baseline_power, tail_power) * len(active) / total)
    points = decay_curve(active, rate, total)
    fits = {label: fit_decay(points, high, low, noise_bound_db)
            for label, high, low in (("EDT", 0, -10), ("T20", -5, -25), ("T30", -5, -35))}
    fits["T60"] = measured_sixty_db(points, noise_bound_db)
    early_frames = round(rate * 0.05)
    return {"signal_valid": True, "onset_frame_in_capture": onset,
            "onset_seconds_in_capture": onset / rate,
            "early_50ms_energy_fraction": sum(active[:early_frames]) / total,
            "baseline_power_per_stereo_frame": baseline_power, "tail_power_per_stereo_frame": tail_power,
            "noise_bound_relative_energy_db": noise_bound_db, "decay": fits}


def analyze(directory):
    metadata = json.loads((directory / "metadata.json").read_text(encoding="utf-8"))
    for field in ("schema_version", "discarded_frames", "sample_rate_hz", "baseline_frames", "response_frames",
                  "stimulus_frames", "stimulus_offset_frames", "stimulus_amplitude_s16"):
        metadata[field] = exact_int(metadata[field], field)
    if (metadata["schema_version"] != 1 or metadata.get("sample_format") != "f32le_interleaved_stereo"
            or metadata["discarded_frames"] < 0):
        raise ValueError("Unsupported capture schema, format or discarded frame count")
    rate = metadata["sample_rate_hz"]
    if not 8000 <= rate <= 192000:
        raise ValueError("Unsupported sample rate")
    if not 0 < metadata["response_frames"] <= rate * 32 or not 0 < metadata["baseline_frames"] <= rate * 3:
        raise ValueError("Unexpected capture duration")
    if metadata.get("stimulus_format") != "s16le_mono":
        raise ValueError("Unsupported stimulus format")
    stimulus = (directory / "stimulus.s16le").read_bytes()
    nonzero = [(index, value) for index, (value,) in enumerate(struct.iter_unpack("<h", stimulus)) if value]
    if (len(stimulus) != metadata["stimulus_frames"] * 2
            or nonzero != [(metadata["stimulus_offset_frames"], metadata["stimulus_amplitude_s16"])]):
        raise ValueError("Stimulus differs from declared unit impulse")
    integrity_reasons = []
    if metadata["discarded_frames"]:
        integrity_reasons.append("discarded_capture_frames")
    if metadata["baseline_frames"] < rate * 0.5:
        integrity_reasons.append("baseline_shorter_than_0_5s")
    if abs(metadata["response_frames"] / rate - metadata["requested_capture_seconds"]) > 0.25:
        integrity_reasons.append("response_duration_mismatch")
    if metadata.get("valid") is False:
        integrity_reasons.append("backend_declared_invalid")
    baseline_l, baseline_r, _, _, baseline_peak = read_stereo_samples(
        directory / "baseline.f32le", metadata["baseline_frames"])
    response_l, response_r, left, right, peak = read_stereo_samples(
        directory / "response.f32le", metadata["response_frames"])
    baseline = stereo_energy(baseline_l, baseline_r)
    response = stereo_energy(response_l, response_r)
    noise_power = sum(baseline) / len(baseline)
    result = measure_decay(response, rate, noise_power)
    result["binaural"] = binaural_diagnostics(response_l, response_r, rate,
        result.get("onset_frame_in_capture"), noise_power)
    result["octaves"] = analyze_octaves(response_l, response_r, baseline_l, baseline_r, rate)
    if peak >= 1.0:
        integrity_reasons.append("over_full_scale")
    if integrity_reasons:
        invalidate_timing(result, "capture_integrity_failed")
        for band in result["octaves"].values():
            invalidate_timing(band, "capture_integrity_failed")
    result["capture_integrity"] = {"valid": not integrity_reasons, "reasons": integrity_reasons}
    result["analysis_valid"] = not integrity_reasons and result["signal_valid"]
    result["backend_settings"] = metadata.get("backend_settings", {})
    result.update({"schema_version": 1, "backend": metadata["backend"], "scenario": metadata["geometry"]["scenario"],
                   "mode": metadata["mode_label"], "capture_bus": metadata["capture_bus"],
                   "sample_rate_hz": rate, "duration_seconds": len(response) / rate,
                   "peak": peak, "baseline_peak": baseline_peak, "left_energy": left, "right_energy": right,
                   "left_over_right_db": energy_db(left / right) if right > 0.0 else None,
                   "over_full_scale": peak >= 1.0})
    return result


def invalidate_timing(report, reason):
    for key in list(report.get("decay", {})):
        report["decay"][key] = {"valid": False, "reason": reason}
    if "binaural" in report:
        report["binaural"]["valid"] = False
        report["binaural"]["itd_right_minus_left_seconds"] = None
        report["binaural"]["reason"] = reason


@lru_cache(maxsize=32)
def filter_decay_floor(rate, centre):
    # A causal filter rings even for a dry impulse; suppress room estimates
    # at or near the decay of the analysis filter itself.
    control = array("d", [1.0] + [0.0] * (rate - 1))
    filtered = octave_filter(control, rate, centre)
    energy = array("d", (sample * sample for sample in filtered))
    curve = decay_curve(energy, rate, sum(energy))
    first, last = crossing_time(curve, -5), crossing_time(curve, -65)
    return max(0.1, 3 * (last - first)) if first is not None and last is not None else 0.1


def analyze_octaves(left, right, baseline_l, baseline_r, rate):
    bands = {}
    for centre, data in octave_responses(left, right, baseline_l, baseline_r, rate):
        if data is None:
            bands[str(centre)] = {"valid": False, "reason": "band_above_nyquist"}
            continue
        filtered_l, filtered_r, noise_power = data
        energy = stereo_energy(filtered_l, filtered_r)
        result = measure_decay(energy, rate, noise_power)
        floor = filter_decay_floor(rate, centre)
        for name, fit in list(result.get("decay", {}).items()):
            if fit["valid"] and fit["extrapolated_decay_seconds"] <= floor:
                result["decay"][name] = {"valid": False, "reason": "analysis_filter_ringdown"}
        result["filter_decay_floor_seconds"] = floor
        energy_l = sum(value * value for value in filtered_l)
        energy_r = sum(value * value for value in filtered_r)
        result.update({"left_energy": energy_l, "right_energy": energy_r,
                       "left_over_right_db": energy_db(energy_l / energy_r) if energy_r > 0 else None})
        bands[str(centre)] = result
    return bands


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture_directory", type=Path)
    args = parser.parse_args()
    try:
        result = analyze(args.capture_directory)
    except (OSError, ValueError, KeyError, TypeError, struct.error) as error:
        parser.exit(1, f"Invalid acoustic capture: {error}\n")
    print(json.dumps(result, indent=2, ensure_ascii=False, allow_nan=False))


if __name__ == "__main__":
    main()
