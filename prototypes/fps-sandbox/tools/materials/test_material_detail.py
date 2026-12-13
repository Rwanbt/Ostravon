import unittest
import numpy as np
from audit_material_detail import inspect, reduce_half, stats
from compare_import_detail import compare

class DetailTests(unittest.TestCase):
    def test_constant_and_density(self):
        a=np.full((64,64,3),128,np.uint8)
        m=inspect(a,2.0)
        self.assertEqual(m[0]["texels_per_m"],32.)
        self.assertEqual(m[1]["texels_per_m"],16.)
        self.assertEqual(m[0]["mm_per_texel"],31.25)
        self.assertEqual(m[0]["removed_detail_rms"],0.)
        self.assertEqual(m[0]["adjacent_rms_x"],0.)

    def test_high_frequency_control(self):
        x,y=np.meshgrid(np.arange(64),np.arange(64))
        a=np.repeat((((x+y)%2)*255).astype(np.uint8)[...,None],3,axis=-1)
        m=inspect(a,1.)
        self.assertGreater(m[0]["removed_detail_rms"],.4)
        self.assertEqual(m[1]["adjacent_rms_x"],0.)
        self.assertGreater(m[0]["p95_abs_laplacian"],1.)
        # A noisy checkerboard is not realistic: no quality score is emitted.
        self.assertNotIn("realism_score",m[0])

    def test_periodic_translation_and_invalid(self):
        a=np.random.default_rng(42).random((64,64)).astype(np.float32)
        self.assertAlmostEqual(stats(a)["adjacent_rms_x"],stats(np.roll(a,7,0))["adjacent_rms_x"],places=6)
        with self.assertRaises(ValueError):reduce_half(a[:63])
        with self.assertRaises(ValueError):inspect(np.zeros((64,64,3)),0)

    def test_import_compare(self):
        a=np.full((16,16,3),128,np.uint8)
        b=a.copy();b[...,2]=0
        self.assertAlmostEqual(compare(a,b,"normal")["normal_angle_deg"]["p95"],0.,places=5)
        self.assertEqual(compare(a,a,"albedo")["linear_luma_rmse"],0.)

if __name__=="__main__":unittest.main()
