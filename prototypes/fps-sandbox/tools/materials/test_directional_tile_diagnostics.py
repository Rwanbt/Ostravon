"""Synthetic diagnostics; no files or production candidates modified."""
import json
import unittest

import numpy as np

from directional_tile_diagnostics import axis_metrics, broad_metrics, diagnose_map


class DirectionalDiagnosticsTests(unittest.TestCase):
    def setUp(self):
        n = 128
        self.x, self.y = np.meshgrid(np.arange(n) / n, np.arange(n) / n)
        self.weave = .5 + .08 * np.cos(2*np.pi*16*(self.x+self.y)) \
            + .06 * np.sin(2*np.pi*12*(self.x-self.y))

    def test_seamless_directional_weave(self):
        a = self.weave
        for axis in (0, 1):
            m = axis_metrics(a, axis)
            self.assertLess(m["jump_rms"]["edge_over_p95"], 1.15)
            self.assertGreater(m["strips_px"]["4"]["local_gradient_rms"]["edge_over_median"], .8)
        self.assertLess(broad_metrics(a)["lowpass_sigma_tile"]["0.025"]["std"], .005)

    def test_broad_grid_vs_narrow_seam(self):
        grid = self.weave + .12 * np.cos(2*np.pi*2*self.x) + .1 * np.cos(2*np.pi*3*self.y)
        b = broad_metrics(grid)["lowpass_sigma_tile"]["0.025"]
        self.assertGreater(b["axis_band_std"]["x"], .06)
        self.assertGreater(b["axis_band_std"]["y"], .05)
        # Grid is periodic, and therefore does not cause a wrap outlier.
        for axis in (0, 1):
            self.assertLess(axis_metrics(grid, axis)["jump_rms"]["edge_over_p95"], 1.15)
        # A phase shift at wrap adds localized discontinuity without broad shading.
        phase = self.weave.copy()
        phase[:, :3] = np.roll(phase, 3, axis=0)[:, :3]
        self.assertGreater(axis_metrics(phase, 1)["jump_rms"]["edge_over_median"], 1.4)
        self.assertLess(broad_metrics(phase)["lowpass_sigma_tile"]["0.025"]["std"], .01)

    def test_mips_color_data_normal_and_finite_json(self):
        rgb = np.repeat(np.rint(self.weave[:, :, None]*255).astype(np.uint8), 3, axis=2)
        orm = rgb.copy()
        orm[:, :, 2] = 0
        normal = np.empty_like(rgb)
        normal[:, :, 0] = np.rint(128+30*np.sin(2*np.pi*16*self.x)).astype(np.uint8)
        normal[:, :, 1] = 128
        normal[:, :, 2] = 255
        for name, image in (("albedo.png", rgb), ("orm.png", orm), ("normal.png", normal)):
            before = image.copy()
            data = diagnose_map(name, image)
            self.assertEqual(list(data["mips"]), ["1", "2", "4", "8"])
            self.assertTrue(np.array_equal(before, image))
            json.dumps(data, allow_nan=False)
            if name == "orm.png":
                flat = data["mips"]["1"]["channels"]["metallic"]
                self.assertIsNone(flat["axes"]["x"]["jump_rms"]["edge_over_median"])
                self.assertEqual(flat["axes"]["x"]["jump_rms"]["edge"], 0.)
            if name == "normal.png":
                length = data["mips"]["8"]["channels"]["normal_resultant_length"]["broad"]["mean"]
                self.assertLess(length, .995)
                self.assertGreater(length, .9)

    def test_reject_invalid_array(self):
        with self.assertRaises(ValueError):
            diagnose_map("albedo.png", self.weave)


if __name__ == "__main__":
    unittest.main()
