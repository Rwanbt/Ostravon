import math
import struct
import tempfile
import unittest
from array import array
from pathlib import Path

from acoustic_metrics import measure_decay, read_stereo


class AcousticMetricsTest(unittest.TestCase):
    RATE = 1000

    def exponential(self, seconds=4.0, decay=1.2, noise=0.0):
        return array("d", (10 ** (-6 * index / self.RATE / decay) + noise
                           for index in range(round(seconds * self.RATE))))

    def test_known_decay(self):
        result = measure_decay(self.exponential(), self.RATE, 0)
        for fit in result["decay"].values():
            self.assertTrue(fit["valid"], fit)
            self.assertAlmostEqual(fit["extrapolated_decay_seconds"], 1.2, places=2)

    def test_silence(self):
        self.assertFalse(measure_decay(array("d", [0.0] * self.RATE), self.RATE, 0)["signal_valid"])

    def test_single_dry_impulse_has_no_valid_decay(self):
        energy = array("d", [0.0] * self.RATE)
        energy[100] = 1.0
        result = measure_decay(energy, self.RATE, 0)
        self.assertEqual(result["onset_frame_in_capture"], 100)
        self.assertEqual(result["early_50ms_energy_fraction"], 1.0)
        self.assertFalse(any(fit["valid"] for fit in result["decay"].values()))

    def test_truncated_decay(self):
        result = measure_decay(self.exponential(seconds=0.6, decay=4.0), self.RATE, 0)
        self.assertFalse(result["decay"]["T20"]["valid"])
        self.assertFalse(result["decay"]["T30"]["valid"])

    def test_noise_floor_rejects_long_estimate(self):
        result = measure_decay(self.exponential(noise=0.001), self.RATE, 0.001)
        self.assertFalse(result["decay"]["T30"]["valid"])

    def test_raw_validation(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "response.f32le"
            path.write_bytes(struct.pack("<ff", 0.5, -0.25))
            energy, left, right, peak = read_stereo(path, 1)
            self.assertEqual(energy[0], left + right)
            self.assertEqual(peak, 0.5)
            with self.assertRaises(ValueError):
                read_stereo(path, 2)
            path.write_bytes(struct.pack("<ff", math.nan, 0))
            with self.assertRaises(ValueError):
                read_stereo(path, 1)


if __name__ == "__main__":
    unittest.main()
