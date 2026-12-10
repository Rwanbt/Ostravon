import math
import unittest
from array import array

from acoustic_spectrum import octave_filter, binaural_diagnostics, octave_responses
from acoustic_metrics import measure_decay, exact_int, filter_decay_floor


class AcousticSpectrumTest(unittest.TestCase):
    RATE = 8000

    def tone(self, frequency):
        return array("d", (math.sin(2 * math.pi * frequency * i / self.RATE)
                           for i in range(self.RATE)))

    def test_band_isolation(self):
        near = octave_filter(self.tone(500), self.RATE, 500)
        low = octave_filter(self.tone(62.5), self.RATE, 500)
        high = octave_filter(self.tone(3000), self.RATE, 500)
        power = lambda values: sum(v * v for v in values[1000:])
        self.assertGreater(power(near), power(low) * 100)
        self.assertGreater(power(near), power(high) * 100)

    def test_above_nyquist_invalid(self):
        samples = array("d", [0.0] * 800)
        bands = dict(octave_responses(samples, samples, samples, samples, self.RATE))
        self.assertIsNone(bands[4000])
        self.assertIsNone(bands[8000])

    def test_stereo_lag(self):
        left = array("d", [0.0] * 500)
        right = array("d", [0.0] * 500)
        left[100], right[103] = 1.0, 0.5
        report = binaural_diagnostics(left, right, self.RATE, 100, 0)
        self.assertTrue(report["valid"], report)
        self.assertEqual(report["itd_right_minus_left_seconds"], 3 / self.RATE)
        self.assertAlmostEqual(report["early_ild_left_over_right_db"], 6.0206, places=4)

    def test_one_ear_unmeasurable(self):
        left = array("d", [0.0] * 500)
        right = array("d", left)
        left[100] = 1.0
        self.assertFalse(binaural_diagnostics(left, right, self.RATE, 100, 0)["valid"])

    def test_60db_measured_when_valid(self):
        rate = 1000
        energy = array("d", (10 ** (-6 * i / rate / 1.2) for i in range(4000)))
        report = measure_decay(energy, rate, 0)["decay"]["T60"]
        self.assertTrue(report["valid"], report)
        self.assertAlmostEqual(report["measured_60db_interval_seconds"], 1.2, places=2)

    def test_60db_requires_dynamic_range(self):
        rate = 1000
        energy = array("d", (10 ** (-6 * i / rate / 1.2) + 1e-7 for i in range(4000)))
        self.assertFalse(measure_decay(energy, rate, 1e-7)["decay"]["T60"]["valid"])

    def test_exact_json_integer(self):
        self.assertEqual(exact_int(44100.0, "rate"), 44100)
        for invalid in (44100.2, True, float("nan"), "44100"):
            with self.assertRaises(ValueError):
                exact_int(invalid, "rate")

    def test_causal_filter_floor(self):
        self.assertGreaterEqual(filter_decay_floor(self.RATE, 125), 0.1)
