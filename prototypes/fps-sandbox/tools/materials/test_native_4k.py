import unittest
from unittest.mock import patch
import numpy as np
import prepare_native_structured as native
from prepare_native_4k import compute, seam_metrics_bounded
from original_pbr import seam_metrics

class Native4KTests(unittest.TestCase):
    def test_histogram_exactness(self):
        rng=np.random.default_rng(42)
        for a in (rng.integers(0,256,(67,71,3),dtype=np.uint8),
                  np.zeros((33,35),np.uint8),rng.integers(0,2,(67,71),dtype=np.uint8)):
            ref=seam_metrics(a.astype(np.float64)/255)
            for rows in (1,7,64):
                actual=seam_metrics_bounded(a,rows)
                for axis in ref:
                    for key,v in ref[axis].items():
                        if v is None:self.assertIsNone(actual[axis][key])
                        else:self.assertAlmostEqual(v,actual[axis][key],places=10)

    def test_banded_maps(self):
        image=np.random.default_rng(42).random((64,64,3),dtype=np.float32)
        base={"recipe":"cobble_v2","seed":28719,"relief_m":.018}
        with patch("prepare_native_structured.SIZE",64):
            ref=native.compute(image,"cobble_stone",base,.4,32)
        for rows in (7,32):
            a=compute(image,"cobble_stone",base,.4,size=64,rows=rows)
            for name in ref:np.testing.assert_array_equal(a[name],ref[name])

    def test_density_rejected(self):
        with self.assertRaisesRegex(ValueError,"density"):
            compute(np.zeros((768,768,3),np.float32),"brick_red",{},.4)

if __name__=="__main__":unittest.main()
