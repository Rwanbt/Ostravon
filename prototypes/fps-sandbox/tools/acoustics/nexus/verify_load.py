#!/usr/bin/env python3
"""Verify load PCM against the recorded Nexus report, preserving screening failures."""

import argparse
import json
import math
from pathlib import Path

from verify_capture import load_stereo

# WHY a floor and not the exact value: Nexus refreshes a player config every 15 frames on its
# own phase, so the released slot must keep its cost for at least 18 frames (0.3 s).
NEXUS_CONFIG_SETTLE_S = 0.3
# Fields load.gd has published since the scenario/overlap schema; older reports lack them.
DYNAMIC_SCHEMA = {"scenario", "overlap", "enabled_ceiling"}
DYNAMIC_SCENARIOS = ("agitated", "realistic")
# Defaults of nexus/load.gd: Budget.new(K, 3.0, 0.5, 0.25, NEXUS_CONFIG_SETTLE_S, K + overlap).
DYNAMIC_DEFAULTS = {"margin_db": 3.0, "hold_s": 0.5, "fade_s": 0.25}


def verify_ablation(report: dict) -> None:
    settings = report["backend_settings"]
    profile = settings.get("profile")
    if profile is None:  # Retained reports predating the controlled ablation.
        return
    if profile not in ("direct", "occlusion", "reflections", "full", "selective", "dynamic"):
        raise ValueError("Unknown ablation profile")
    direct_simulation = profile in ("occlusion", "full", "selective", "dynamic")
    reflections = profile in ("reflections", "full", "dynamic") or (
        profile == "selective" and settings["reflected_budget"] > 0)
    for key in ("occlusion_enabled", "transmission_enabled", "air_absorption_enabled"):
        if settings[key] is not direct_simulation:
            raise ValueError(f"{profile}: incorrect setting {key}")
    if (settings["reflections_enabled"] is not reflections or
            settings["listener_reverb_enabled"] or settings["listener_reverb_send"] or
            settings["pathing_enabled"] or not settings["direct_binaural"]):
        raise ValueError(f"{profile}: unexpected native processing configuration")
    observed = report["ablation_observed"]
    fields = ("reflection_source_peak", "realtime_reflection_source_peak", "reflection_pass_delta")
    if reflections:
        if settings["realtime_rays"] <= 0 or any(observed[key] <= 0 for key in fields):
            raise ValueError(f"{profile}: native reflection activity not observed")
    elif settings["realtime_rays"] != 0 or any(observed[key] != 0 for key in fields):
        raise ValueError(f"{profile}: reflections unexpectedly ran")
    if profile == "selective":
        count, budget = report["sources"], settings["reflected_budget"]
        if count not in (16, 32) or budget not in (0, 1, 2, 4, 8):
            raise ValueError("Invalid selective budget")
        if settings["reflected_indices"] != [slot * count // budget for slot in range(budget)]:
            raise ValueError("Unexpected static selection")
        for key in ("reflection_source", "realtime_reflection_source"):
            samples = observed[key + "_samples"]
            if not samples or min(samples) < 0 or max(samples) != budget:
                raise ValueError(f"{key}: observed native peak does not equal budget")
            if observed[key + "_peak"] != max(samples):
                raise ValueError(f"{key}: peak contradicts samples")
    if profile == "dynamic":
        dynamic = settings["dynamic_budget"]
        if not DYNAMIC_SCHEMA.issubset(dynamic):
            verify_legacy_dynamic(report, dynamic)
        else:
            verify_dynamic(report, settings, dynamic)


def verify_legacy_dynamic(report: dict, dynamic: dict) -> None:
    """Strict-budget reports recorded before the scenario/overlap schema.

    WHY keep this path strict: those runs either published no overlap flag or ran strict, so
    reading K+1 as legal there would accept evidence no one recorded.
    """
    budget = report["backend_settings"]["reflected_budget"]
    if dynamic["active_peak"] > budget or dynamic["active_peak"] <= 0:
        raise ValueError("Dynamic selection exceeded or never used its budget")
    samples = report["ablation_observed"]["reflection_source_samples"]
    # Native counters are sampled every 6 ticks, so a sample may trail the selector by frames.
    if not samples or max(samples) > budget:
        raise ValueError("Native reflection sources exceeded the strict budget")


def verify_dynamic(report: dict, settings: dict, dynamic: dict) -> None:
    budget = settings["reflected_budget"]
    overlap = dynamic["overlap"]
    if not isinstance(overlap, bool) or dynamic["scenario"] not in DYNAMIC_SCENARIOS:
        raise ValueError("Dynamic scenario or overlap flag is not a recorded value")
    if not budget <= dynamic["enabled_ceiling"] <= budget + int(overlap):
        raise ValueError("enabled_ceiling contradicts the budget and the overlap flag")
    for key, value in DYNAMIC_DEFAULTS.items():
        if dynamic[key] != value:
            raise ValueError(f"dynamic {key} differs from the selector default")
    # A shorter settle accepts a recorded run whose native count lags the released source.
    if dynamic["settle_s"] < NEXUS_CONFIG_SETTLE_S:
        raise ValueError("dynamic settle_s is below the Nexus config refresh bound")
    verify_dynamic_peaks(report, dynamic, dynamic["enabled_ceiling"])


def verify_dynamic_peaks(report: dict, dynamic: dict, ceiling: int) -> None:
    observed = report["ablation_observed"]
    if dynamic["active_peak"] > ceiling or dynamic["active_peak"] <= 0:
        raise ValueError("Dynamic selection exceeded or never used its budget")
    for key in ("reflection_source", "realtime_reflection_source"):
        samples = observed[key + "_samples"]
        if not samples or max(samples) > ceiling:
            raise ValueError(f"Native {key} samples exceeded the dynamic ceiling")
        if observed[key + "_peak"] != max(samples):
            raise ValueError(f"Native {key} peak contradicts its samples")


def verify_selective_wet(directory: Path, report: dict) -> None:
    if report["backend_settings"].get("profile") not in ("selective", "dynamic"):
        return
    wet = report["selective_wet"]
    frames = wet["frames"]
    if wet["rate_hz"] != report["audio"]["rate_hz"] or wet["discarded_frames"] != 0:
        raise ValueError("Wet rate or discarded-frame mismatch")
    if not 0 < wet["destination_index"] < wet["bus_index"] or not wet["preceding_effect_classes"]:
        raise ValueError("Invalid wet bus routing or missing native effect")
    left, right, peak_left, peak_right = load_stereo(directory / "wet-response.f32le", frames)
    peak = max(peak_left, peak_right)
    for actual, recorded in ((left, wet["left_energy"]), (right, wet["right_energy"]), (peak, wet["peak"])):
        if not math.isclose(actual, recorded, rel_tol=1e-9, abs_tol=1e-15):
            raise ValueError("Wet audio metrics disagree with PCM")
    if wet["signal_observed"] != (peak > 0) or wet["capture_present"] != (frames > 0):
        raise ValueError("Wet capture flags contradict PCM")
    budget = report["backend_settings"]["reflected_budget"]
    if (budget == 0 and peak != 0) or (budget > 0 and (frames <= 0 or not 0 < peak < 1)):
        raise ValueError("Unexpected wet signal for reflection budget")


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
    verify_ablation(report)
    verify_selective_wet(directory, report)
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
