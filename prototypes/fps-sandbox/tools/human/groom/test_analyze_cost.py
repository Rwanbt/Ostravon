"""Small reproducible checks for the paired cost analysis."""
import unittest
from analyze_cost import analyze, quantile

class CostAnalysisTest(unittest.TestCase):
    def manifest(self):
        visible = {"gpu_ms": [2, 3, 4, 5], "primitives": [10] * 4}
        hidden = {"gpu_ms": [1, 1, 2, 2], "primitives": [1] * 4}
        pair = {"visible": visible, "hidden": hidden, "delta_p50_ms": 2}
        return {"samples": 4, "repeats": 2, "cases": [{"id": "test", "pairs": [pair, pair]}]}

    def test_nearest_rank(self):
        self.assertEqual(quantile([4, 1, 3, 2], .5), 2)
        self.assertEqual(quantile([4, 1, 3, 2], .95), 4)

    def test_paired_summary(self):
        row = analyze(self.manifest())[0]
        self.assertEqual(row["paired_delta_median_ms"], 2)
        self.assertEqual(row["samples_per_state"], 8)
        self.assertEqual(row["visible_primitives_median"], 10)

    def test_reject_incomplete(self):
        manifest = self.manifest()
        manifest["samples"] = 5
        with self.assertRaises(ValueError):
            analyze(manifest)

    def test_reject_mismatch(self):
        manifest = self.manifest()
        manifest["cases"][0]["pairs"][0]["delta_p50_ms"] = 0
        with self.assertRaises(ValueError):
            analyze(manifest)

if __name__ == "__main__":
    unittest.main()
