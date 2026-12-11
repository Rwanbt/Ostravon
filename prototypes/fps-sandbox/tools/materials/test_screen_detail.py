import unittest
import numpy as np
from compare_screen_detail import compare,contrast

class ScreenDetailTests(unittest.TestCase):
    def test_constant_identity(self):
        a=np.full((20,30,3),128,np.uint8)
        m=contrast(a)
        self.assertAlmostEqual(m["rms_luma"],0.,places=6)
        self.assertEqual(m["gradient_x_rms"],0.)
        self.assertEqual(compare(a,a)["linear_luma_rmse"],0.)

    def test_direction_and_difference(self):
        a=np.repeat(np.tile((np.arange(30)%2*255).astype(np.uint8),(20,1))[...,None],3,axis=-1)
        m=contrast(a)
        self.assertGreater(m["gradient_x_rms"],.9)
        self.assertEqual(m["gradient_y_rms"],0.)
        self.assertGreater(compare(a,255-a)["linear_luma_rmse"],.9)
        with self.assertRaises(ValueError):compare(a,a[:2])

if __name__=="__main__":unittest.main()
