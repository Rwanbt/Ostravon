"""Small deterministic tests; real 1K source qualified separately."""
import unittest
import numpy as np
from prepare_organic_rgb import compute, PROFILES, quantize, normal_from_height

class OrganicRGBTests(unittest.TestCase):
    def setUp(self):
        self.rgb=np.random.default_rng(42).uniform(.25,.65,(160,160,3)).astype(np.float32)
    def test_profiles_repeatable_coherent_and_distinct(self):
        original=self.rgb.copy()
        for mid,(tile,relief,lo,hi,_) in PROFILES.items():
            a=compute(mid,self.rgb,128)
            b=compute(mid,self.rgb,128)
            self.assertTrue(all(np.array_equal(a[k],b[k]) for k in a))
            h=a["height16.png"].astype(np.float32)/65535
            self.assertTrue(np.array_equal(a["depth.png"],quantize(1-h)))
            self.assertTrue(np.array_equal(a["normal.png"],quantize(normal_from_height(h,tile,relief)*.5+.5)))
            self.assertFalse(a["orm.png"][:,:,2].any())
            self.assertGreaterEqual(a["orm.png"][:,:,1].min(),round(lo*255))
            self.assertLessEqual(a["orm.png"][:,:,1].max(),round(hi*255))
        self.assertTrue(np.array_equal(self.rgb,original))
        self.assertFalse(np.array_equal(compute("concrete_smooth",self.rgb,128)["normal.png"],
            compute("concrete_rough",self.rgb,128)["normal.png"]))
    def test_invalid_source(self):
        for x in [np.zeros((128,128,3)),np.zeros((160,160,4)),np.full((160,160,3),np.nan)]:
            with self.assertRaises(ValueError): compute("concrete_smooth",x,128)

if __name__=="__main__": unittest.main()
