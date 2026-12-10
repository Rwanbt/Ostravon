import cmath
import math
import unittest

import voice_stimulus as vs


def magnitude_at(samples, frequency_hz):
    step = cmath.exp(-2j * math.pi * frequency_hz / vs.SAMPLE_RATE_HZ)
    acc, w = 0j, 1 + 0j
    for s in samples:
        acc += s * w
        w *= step
    return abs(acc)


class VoiceStimulusTest(unittest.TestCase):
    def test_Generate_SameSeed_IsBitIdentical(self):
        a = vs.to_pcm16(vs.generate(7, vs.SPEAKERS["mid"], 1.0, True))
        b = vs.to_pcm16(vs.generate(7, vs.SPEAKERS["mid"], 1.0, True))
        self.assertEqual(a, b)

    def test_Generate_DifferentSeedOrSpeaker_Differs(self):
        base = vs.to_pcm16(vs.generate(7, vs.SPEAKERS["mid"], 1.0, True))
        self.assertNotEqual(base, vs.to_pcm16(vs.generate(8, vs.SPEAKERS["mid"], 1.0, True)))
        self.assertNotEqual(base, vs.to_pcm16(vs.generate(7, vs.SPEAKERS["high"], 1.0, True)))

    def test_Generate_FormatDurationAndLevel_AreExact(self):
        samples = vs.generate(1, vs.SPEAKERS["low"], 2.5, True)
        info = vs.describe(samples, vs.to_pcm16(samples))
        self.assertEqual(info["frames"], 2.5 * vs.SAMPLE_RATE_HZ)
        self.assertAlmostEqual(info["peak"], vs.PEAK_LIMIT)
        self.assertEqual(info["clipped_samples"], 0)
        self.assertGreater(info["rms"], 0.01)

    def test_Generate_Intermittent_HasMorePauses(self):
        continuous = vs.generate(3, vs.SPEAKERS["mid"], 5.0, True)
        intermittent = vs.generate(3, vs.SPEAKERS["mid"], 5.0, False)
        ratio = lambda s: vs.describe(s, b"")["silent_window_ratio"]
        self.assertGreater(ratio(intermittent), ratio(continuous) + 0.05)

    def test_Generate_Voiced_HasHarmonicAtF0(self):
        speaker = vs.SPEAKERS["low"]
        samples = vs.generate(5, speaker, 1.0, True)
        window = samples[2000:2000 + 4800]
        at_f0 = magnitude_at(window, speaker.f0_hz)
        off_harmonic = magnitude_at(window, speaker.f0_hz * 1.5)
        self.assertGreater(at_f0, 2 * off_harmonic)

    def test_Generate_GoldenSeed_MatchesPinnedSha256(self):
        golden = {"low": "c5c7169ba80257f7b2093bf1e54e243e49b5f7e16e816e9c9e364dd5d4bbacc8",
                  "mid": "7df14176db74f15af421b63db962385a04ff38d2292a2ccd20047aba174b1947",
                  "high": "8847009e97396cde6ad8f669a73a50fdf32be3e964d8deff647b43bb64f32a5e"}
        for name, expected in golden.items():
            pcm = vs.to_pcm16(vs.generate(2026, vs.SPEAKERS[name], 2.0, True))
            self.assertEqual(vs.describe([1.0], pcm)["sha256"], expected, name)


if __name__ == "__main__":
    unittest.main()
