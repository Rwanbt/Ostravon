import json
import unittest

import numpy as np

from directional_albedo_review import refine, lowpass
from prepare_generated_plaster import srgb, quantize


class DirectionalReviewTests(unittest.TestCase):
    def test_band_and_envelope_removal_preserves_carrier(self):
        n=256
        x,y=np.meshgrid(np.arange(n)/n,np.arange(n)/n)
        carrier=.025*np.sin(2*np.pi*60*(x+y))+.018*np.cos(2*np.pi*54*y)
        luma=.22+.009*np.cos(2*np.pi*4*x)+.008*np.sin(2*np.pi*18*y)
        luma+=carrier*(1+.12*np.cos(2*np.pi*3*y))
        a=quantize(srgb(luma[:,:,None]*np.array([1.05,1.,.9])))
        parent=a.copy()
        result,details=refine(a)
        again,_=refine(a)
        m=details["metrics"]
        self.assertTrue(np.array_equal(a,parent))
        self.assertTrue(np.array_equal(result,again))
        self.assertLess(m["broad_std_after"],.5*m["broad_std_before"])
        self.assertLess(m["medium_std_after"],.6*m["medium_std_before"])
        self.assertLess(m["envelope_cv_after"],m["envelope_cv_before"])
        self.assertGreater(m["fine_correlation"],.98)
        self.assertAlmostEqual(m["fine_rms_ratio"],1.,delta=.1)
        json.dumps(details,allow_nan=False)

    def test_spectral_filter_no_carrier_leakage_or_shift(self):
        x,y=np.meshgrid(np.arange(128)/128,np.arange(128)/128)
        broad=np.cos(2*np.pi*4*x)
        carrier=np.sin(2*np.pi*48*y)
        np.testing.assert_allclose(lowpass(broad+carrier,20,32),broad,atol=1e-12)
        shifted=np.roll(broad+carrier,(17,21),axis=(0,1))
        np.testing.assert_allclose(lowpass(shifted,20,32),np.roll(broad,(17,21),axis=(0,1)),atol=1e-12)

    def test_reject_flat_and_bad_seam(self):
        a=np.full((128,128,3),80,np.uint8)
        with self.assertRaises(ValueError):
            refine(a)
        a[:,0]=255
        with self.assertRaises(ValueError):
            refine(a)


if __name__=="__main__":
    unittest.main()
