#!/usr/bin/env python3
"""Deterministic synthetic speech-like stimuli for voice-channel benchmarks.

Never uses real recordings: a glottal pulse train (voiced) or seeded noise
(unvoiced) is shaped by a cascade of formant resonators, with syllable
envelopes and pauses. Same seed and speaker => identical PCM and SHA-256.
"""
import argparse
from dataclasses import dataclass
import hashlib
import json
import math
from pathlib import Path
import random
import struct
import sys

SAMPLE_RATE_HZ = 48_000
PEAK_LIMIT = 0.5  # -6 dBFS headroom; generated audio must never clip
VOWEL_FORMANTS_HZ = {  # (F1, F2, F3) adult averages, Peterson & Barney 1952
    "a": (730, 1090, 2440), "i": (270, 2290, 3010), "u": (300, 870, 2240),
    "e": (530, 1840, 2480), "o": (570, 840, 2410),
}
FORMANT_BANDWIDTHS_HZ = (80, 100, 120)


@dataclass(frozen=True)
class Speaker:
    """Controlled inter-speaker variation."""
    name: str
    f0_hz: float
    formant_scale: float
    rate_syllables_per_s: float


SPEAKERS = {
    "low": Speaker("low", 110.0, 0.92, 4.0),
    "mid": Speaker("mid", 160.0, 1.00, 4.5),
    "high": Speaker("high", 220.0, 1.12, 5.0),
}


class Resonator:
    """Two-pole formant resonator (Klatt 1980)."""

    def __init__(self, frequency_hz: float, bandwidth_hz: float):
        r = math.exp(-math.pi * bandwidth_hz / SAMPLE_RATE_HZ)
        self.b = 2 * r * math.cos(2 * math.pi * frequency_hz / SAMPLE_RATE_HZ)
        self.c = -r * r
        self.a = 1 - self.b - self.c
        self.y1 = self.y2 = 0.0

    def process(self, x: float) -> float:
        y = self.a * x + self.b * self.y1 + self.c * self.y2
        self.y2, self.y1 = self.y1, y
        return y


def _syllable(rng: random.Random, speaker: Speaker, voiced: bool, frames: int) -> list[float]:
    vowel = rng.choice(sorted(VOWEL_FORMANTS_HZ))
    resonators = [Resonator(f * speaker.formant_scale, bw)
                  for f, bw in zip(VOWEL_FORMANTS_HZ[vowel], FORMANT_BANDWIDTHS_HZ)]
    jitter = 1.0 + rng.uniform(-0.05, 0.05)
    phase = 0.0
    out = []
    attack, release = int(0.02 * SAMPLE_RATE_HZ), int(0.04 * SAMPLE_RATE_HZ)
    for n in range(frames):
        if voiced:
            # Falling intonation over the syllable gives harmonics a realistic glide.
            f0 = speaker.f0_hz * jitter * (1.05 - 0.1 * n / frames)
            phase += f0 / SAMPLE_RATE_HZ
            excitation = 1.0 if phase >= 1.0 else 0.0
            phase -= int(phase)
        else:
            excitation = rng.uniform(-0.3, 0.3)
        y = excitation
        for resonator in resonators:
            y = resonator.process(y)
        envelope = min(1.0, n / attack, (frames - n) / release)
        out.append(y * envelope)
    return out


def generate(seed: int, speaker: Speaker, seconds: float, continuous: bool) -> list[float]:
    """continuous=False inserts 150-600 ms pauses (intermittent push-to-talk style)."""
    rng = random.Random(f"{seed}:{speaker.name}")
    total = int(seconds * SAMPLE_RATE_HZ)
    samples: list[float] = []
    syllable_frames = int(SAMPLE_RATE_HZ / speaker.rate_syllables_per_s)
    while len(samples) < total:
        samples += _syllable(rng, speaker, rng.random() < 0.8, syllable_frames)
        if not continuous and rng.random() < 0.3:
            samples += [0.0] * int(rng.uniform(0.15, 0.6) * SAMPLE_RATE_HZ)
    samples = samples[:total]
    peak = max((abs(s) for s in samples), default=0.0)
    if peak == 0.0:
        raise ValueError("Generated stimulus is silent")
    return [s * PEAK_LIMIT / peak for s in samples]


def to_pcm16(samples: list[float]) -> bytes:
    return struct.pack(f"<{len(samples)}h", *(round(s * 32767) for s in samples))


def describe(samples: list[float], pcm: bytes) -> dict:
    voiced_window = int(0.02 * SAMPLE_RATE_HZ)
    silent = sum(1 for i in range(0, len(samples), voiced_window)
                 if max(map(abs, samples[i:i + voiced_window]), default=0.0) < 1e-4)
    return {"sample_rate_hz": SAMPLE_RATE_HZ, "frames": len(samples), "format": "pcm_s16le_mono",
            "peak": max(map(abs, samples)), "rms": math.sqrt(math.fsum(s * s for s in samples) / len(samples)),
            "clipped_samples": sum(1 for s in samples if abs(s) >= 1.0),
            "silent_window_ratio": silent / math.ceil(len(samples) / voiced_window),
            "sha256": hashlib.sha256(pcm).hexdigest()}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--speaker", choices=sorted(SPEAKERS), required=True)
    parser.add_argument("--seconds", type=float, default=10.0)
    parser.add_argument("--intermittent", action="store_true")
    parser.add_argument("--out", type=Path, required=True, help="PCM16 output; a .json manifest is written beside it")
    args = parser.parse_args()
    if not 0.1 <= args.seconds <= 600 or args.out.exists():
        parser.error("seconds must be in [0.1, 600] and output must not exist")
    samples = generate(args.seed, SPEAKERS[args.speaker], args.seconds, not args.intermittent)
    pcm = to_pcm16(samples)
    args.out.write_bytes(pcm)
    manifest = {"schema_version": 1, "seed": args.seed, "speaker": args.speaker,
                "continuous": not args.intermittent, **describe(samples, pcm)}
    args.out.with_suffix(".json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(json.dumps(manifest))
    return 0


if __name__ == "__main__":
    sys.exit(main())
