#!/usr/bin/env python3
"""Compare only matching inputs; retain invalid/incomplete native captures as evidence."""

import argparse
import json
from pathlib import Path

from acoustic_campaign import CASES, verify_replay, write_json
from acoustic_metrics import analyze


def band_fractions(report):
    # The diagnostic filters overlap: normalize by their own total, not by
    # broadband energy. These are relative spectral fingerprints, not SPL.
    energies = {name: band.get("left_energy", 0) + band.get("right_energy", 0)
                for name, band in report["octaves"].items() if band.get("signal_valid")}
    total = sum(energies.values())
    return {name: value / total for name, value in energies.items()} if total > 0 else {}


def compare_case(reference, native):
    verify_replay(reference, native)
    ref, candidate = analyze(reference), analyze(native)
    matched = ref["analysis_valid"] and candidate["analysis_valid"]
    report = {"case_id": reference.name, "input_metadata_equal": True,
              "matched_valid_capture": matched, "reference": ref, "candidate": candidate,
              "absolute_level_calibrated": False,
              "reason": "source gain/distance laws and native limiter stages differ; compare shape and within-backend ratios"}
    if matched:
        report["shape"] = {"early_50ms_fraction_difference": candidate["early_50ms_energy_fraction"] - ref["early_50ms_energy_fraction"],
                           "reference_spectrum_fraction": band_fractions(ref),
                           "candidate_spectrum_fraction": band_fractions(candidate)}
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", required=True, type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    if args.out.exists():
        parser.error("Output already exists")
    reports = []
    for case, *_ in CASES:
        ref, native = args.reference / case, args.candidate / case
        try:
            if not (native / "metadata.json").is_file():
                result = {"case_id": case, "matched_valid_capture": False, "reason": "candidate_not_measured"}
            else:
                result = compare_case(ref, native)
        except (OSError, ValueError, KeyError, TypeError) as error:
            result = {"case_id": case, "matched_valid_capture": False, "reason": str(error)}
        reports.append(result)
        print(case, result["matched_valid_capture"], result.get("reason", ""), flush=True)
    write_json(args.out, {"schema_version": 1, "cases": reports})


if __name__ == "__main__":
    main()
