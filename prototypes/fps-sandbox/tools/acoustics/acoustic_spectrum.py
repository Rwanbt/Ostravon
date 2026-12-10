"""Deterministic diagnostic octave filters and stereo timing (not IEC certification)."""

import math
from array import array

OCTAVE_CENTRES_HZ = (125, 250, 500, 1000, 2000, 4000, 8000)


def butterworth_section(samples, rate, cutoff, highpass):
    """One causal second-order Butterworth section, zero initial state."""
    omega = 2.0 * math.pi * cutoff / rate
    cosine = math.cos(omega)
    alpha = math.sin(omega) / math.sqrt(2.0)
    a0 = 1.0 + alpha
    a1 = -2.0 * cosine / a0
    a2 = (1.0 - alpha) / a0
    b0 = (1.0 + cosine if highpass else 1.0 - cosine) / (2.0 * a0)
    b1 = (-2.0 if highpass else 2.0) * b0
    state1 = state2 = 0.0
    output = array("d")
    append = output.append
    for sample in samples:
        value = b0 * sample + state1
        state1 = b1 * sample - a1 * value + state2
        state2 = b0 * sample - a2 * value
        append(value)
    return output


def octave_filter(samples, rate, centre):
    lower, upper = centre / math.sqrt(2.0), centre * math.sqrt(2.0)
    if upper >= rate * 0.5 or lower <= 0:
        raise ValueError("Octave outside supported sample-rate range")
    filtered = butterworth_section(samples, rate, lower, True)
    return butterworth_section(filtered, rate, upper, False)


def stereo_energy(left, right):
    return array("d", (l * l + r * r for l, r in zip(left, right, strict=True)))


def octave_responses(left, right, baseline_left, baseline_right, rate):
    """Yield independently filtered responses and noise, no zero-phase pre-ringing."""
    for centre in OCTAVE_CENTRES_HZ:
        if centre * math.sqrt(2.0) >= rate * 0.5:
            yield centre, None
            continue
        filtered_left = octave_filter(left, rate, centre)
        filtered_right = octave_filter(right, rate, centre)
        noise = stereo_energy(octave_filter(baseline_left, rate, centre),
                              octave_filter(baseline_right, rate, centre))
        yield centre, (filtered_left, filtered_right, sum(noise) / len(noise))


def binaural_diagnostics(left, right, rate, onset, noise_power):
    """Early interaural correlation; not a perceptual localization verdict."""
    if onset is None:
        return {"valid": False, "reason": "no_distinguishable_signal"}
    # Include a millisecond before first arrival and 10 ms after it. Use a fixed
    # overlapping interval for all lags so a short overlap cannot win by itself.
    lag_limit = max(1, round(rate * 0.001))
    start = max(lag_limit, onset - lag_limit)
    stop = min(len(left) - lag_limit, onset + round(rate * 0.01))
    if stop - start < 2 * lag_limit:
        return {"valid": False, "reason": "insufficient_early_window"}
    left_power = sum(value * value for value in left[start:stop])
    right_power = sum(value * value for value in right[start:stop])
    if min(left_power, right_power) <= max(1e-30, noise_power * (stop - start) * 100.0):
        return {"valid": False, "reason": "insufficient_both_ear_signal"}
    scores = []
    for lag in range(-lag_limit, lag_limit + 1):
        shifted = right[start + lag:stop + lag]
        shifted_power = sum(value * value for value in shifted)
        score = sum(a * b for a, b in zip(left[start:stop], shifted, strict=True))
        score = score / math.sqrt(left_power * shifted_power) if shifted_power > 0 else 0.0
        scores.append((score, lag))
    score, lag = max(scores)
    # Neighboring samples are one peak, not competing hypotheses. Reject
    # distinct comparable peaks, poor correlation, or a maximum at the edge.
    competing = max((value for value, index in scores if abs(index - lag) > 2), default=-1.0)
    valid = score >= 0.5 and abs(lag) < lag_limit and score - competing >= 0.02
    return {"valid": valid, "reason": None if valid else "ambiguous_correlation_peak",
            "itd_right_minus_left_seconds": lag / rate if valid else None,
            "early_ild_left_over_right_db": 10.0 * math.log10(left_power / right_power),
            "correlation_peak": score, "competing_peak": competing, "window_seconds": (stop - start) / rate}
