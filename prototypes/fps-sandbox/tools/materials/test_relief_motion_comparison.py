import unittest
import numpy as np
from compare_relief_motion import paired_pixels, quantiles

class ReliefMotionComparisonTests(unittest.TestCase):
    def test_paired_pixels(self):
        a=np.zeros((2,2,3),np.uint8)
        b=a.copy();b[0,0]=[255,9,0]
        self.assertEqual(paired_pixels(a,a)["mean_abs_rgb_8bit"],0)
        self.assertEqual(paired_pixels(a,b)["fraction_pixels_any_channel_gt8"],.25)
        self.assertEqual(paired_pixels(b,a),paired_pixels(a,b))
        self.assertAlmostEqual(paired_pixels(a,b)["mean_abs_rgb_8bit"],22)
    def test_bounds_and_quantile(self):
        self.assertEqual(quantiles(range(1,101)),{"p50":50.,"p95":95.,"p99":99.,"max":100.})
        with self.assertRaises(ValueError):paired_pixels(np.zeros((1,1,3)),np.zeros((2,2,3)))
        with self.assertRaises(ValueError):quantiles([float("nan")])

if __name__=="__main__":unittest.main()
