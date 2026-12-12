"""Synthetic map-level regression tests; never write production candidates."""
import json
import unittest

import numpy as np

from prepare_generated_plaster import linear, quantize, srgb
from refine_rgb_perceptual import PROFILES, refine, metrics, _lowpass, _delta


def fixture(n=256, saturated=False):
    x, y = np.meshgrid(np.arange(n) / n, np.arange(n) / n)
    # Broad grid plus fine directional grain. The latter is deliberately
    # much higher in frequency, with independently known Fourier bins.
    broad = .035 * np.cos(2 * np.pi * 3 * x) + .025 * np.cos(2 * np.pi * 2 * y)
    grain = .018 * np.sin(2 * np.pi * 60 * y) + .009 * np.cos(2 * np.pi * 48 * x)
    lum = .30 + broad + grain
    rgb = lum[:, :, None] * np.array([1.10, 1., .85])
    if saturated:
        rgb = np.clip(rgb * 3.2, 0., 1.)
    a = quantize(srgb(rgb))
    normal = np.empty_like(a)
    normal[:] = [128, 128, 255]
    orm = np.empty_like(a)
    orm[:] = [255, 160, 0]
    return {"albedo.png": a, "normal.png": normal, "orm.png": orm,
            "height16.png": np.full((n, n), 32768, np.uint16),
            "depth.png": np.full((n, n), 127, np.uint8)}


def amplitude(a, y, x):
    return abs(np.fft.fft2(a)[y, x]) / a.size


class RefineTests(unittest.TestCase):
    def test_all_profiles_reduce_bands_preserve_grain_and_parent(self):
        maps = fixture()
        frozen = {k: v.copy() for k, v in maps.items()}
        for mid in PROFILES:
            with self.subTest(mid=mid):
                out = refine(mid, maps)
                again = refine(mid, maps)
                self.assertTrue(all(np.array_equal(out[k], again[k]) for k in maps))
                self.assertTrue(all(np.array_equal(maps[k], frozen[k]) for k in maps))
                self.assertTrue(all(not np.shares_memory(maps[k], out[k]) for k in maps))
                report = metrics(mid, maps, out)
                self.assertTrue(report["geometry_orm_unchanged"])
                self.assertTrue(report["albedo_changed"])
                self.assertTrue(report["seam_gate_after"])
                self.assertLess(report["low_frequency_cv_after"], .90 * report["low_frequency_cv_before"])
                self.assertLess(report["max_mean_linear_rgb_drift"], .001)
                self.assertLessEqual(report["max_luminance_delta"], report["absolute_luminance_bound"] + .005)
                # FFT verifies both axis-aligned bands reduced, fine directional
                # amplitudes and phase preserved to quantization accuracy.
                a, b = [linear(m["albedo.png"].astype(np.float64) / 255)[:, :, 1] for m in (maps, out)]
                for fy, fx in ((0, 3), (2, 0)):
                    self.assertLess(amplitude(b, fy, fx), .90 * amplitude(a, fy, fx))
                for fy, fx in ((60, 0), (0, 48)):
                    fa, fb = np.fft.fft2(a)[fy, fx], np.fft.fft2(b)[fy, fx]
                    self.assertLess(abs(fb - fa) / abs(fa), .07)
                json.dumps(report, allow_nan=False)

    def test_periodic_filter_and_delta_have_no_phase_shift(self):
        rgb = linear(fixture()["albedo.png"].astype(np.float64) / 255)
        shifts = (29, -71)
        a, _ = _delta(rgb, *PROFILES["carbon_composite"])
        b, _ = _delta(np.roll(rgb, shifts, axis=(0, 1)), *PROFILES["carbon_composite"])
        np.testing.assert_allclose(b, np.roll(a, shifts, axis=(0, 1)), atol=1e-10)
        np.testing.assert_allclose(_lowpass(np.ones((128, 128)), .025), 1., atol=1e-12)

    def test_gamut_and_mean_constraint(self):
        rgb = linear(fixture(saturated=True)["albedo.png"].astype(np.float64) / 255)
        delta, chroma = _delta(rgb, *PROFILES["aluminum_painted"])
        result = rgb + delta[:, :, None] * chroma
        self.assertGreaterEqual(result.min(), -1e-10)
        self.assertLessEqual(result.max(), 1. + 1e-10)
        np.testing.assert_allclose(result.mean(axis=(0, 1)), rgb.mean(axis=(0, 1)), atol=1e-8)

    def test_flat_input_identity_and_no_nan(self):
        maps = fixture(64)
        for value in (0, 128, 255):
            maps["albedo.png"].fill(value)
            out = refine("steel_plate", maps)
            self.assertTrue(np.array_equal(out["albedo.png"], maps["albedo.png"]))
            json.dumps(metrics("steel_plate", maps, out), allow_nan=False)

    def test_invalid_inputs_and_bad_seam_rejected(self):
        maps = fixture(128)
        with self.assertRaises(ValueError):
            refine("asphalt_road", maps)
        with self.assertRaises(ValueError):
            refine("steel_plate", {"albedo.png": maps["albedo.png"]})
        maps["albedo.png"].fill(100)
        maps["albedo.png"][:, 0] = 220
        with self.assertRaises(ValueError):
            refine("steel_plate", maps)


if __name__ == "__main__":
    unittest.main()
