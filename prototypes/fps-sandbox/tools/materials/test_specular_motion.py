import unittest
import numpy as np
from compare_specular_motion import downsample, rms

class SpecularMotionTest(unittest.TestCase):
    def test_constant(self):
        for v in (0,64,128,255):
            np.testing.assert_allclose(downsample(np.full((4,4,3),v,np.uint8)),v,atol=.0001)
    def test_linear_average(self):
        a=np.zeros((2,2,3),np.uint8);a[0]=255
        np.testing.assert_allclose(downsample(a),187.516,atol=.01)
    def test_bad_shape(self):
        with self.assertRaises(ValueError):downsample(np.zeros((3,4,3)))
    def test_rms(self):
        self.assertAlmostEqual(rms(np.array([-3,4])),np.sqrt(12.5))

if __name__=="__main__":unittest.main()
