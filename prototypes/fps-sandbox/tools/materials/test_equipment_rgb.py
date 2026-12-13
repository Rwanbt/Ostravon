import unittest
import numpy as np
from prepare_equipment_rgb import compute, PROFILES, quantize, normal_from_height

class EquipmentTests(unittest.TestCase):
    def setUp(self):
        self.rgb=np.random.default_rng(42).uniform(.3,.7,(160,160,3)).astype(np.float32)
    def test_material_response(self):
        before=self.rgb.copy()
        for mid,(tile,relief,pattern,lo,hi,policy) in PROFILES.items():
            maps=compute(mid,self.rgb,128)
            again=compute(mid,self.rgb,128)
            self.assertTrue(all(np.array_equal(maps[k],again[k]) for k in maps))
            self.assertEqual(maps["height16.png"].dtype,np.uint16)
            h=maps["height16.png"].astype(np.float32)/65535
            self.assertTrue(np.array_equal(maps["normal.png"],quantize(normal_from_height(h,tile,relief)*.5+.5)))
            self.assertTrue(np.array_equal(maps["depth.png"],quantize(1-h)))
            self.assertGreaterEqual(maps["orm.png"][:,:,1].min(),round(lo*255))
            self.assertLessEqual(maps["orm.png"][:,:,1].max(),round(hi*255))
            if policy!="oxidation_estimate":
                self.assertTrue(np.all(maps["orm.png"][:,:,2]==(255 if policy=="metal" else 0)))
        self.assertTrue(np.array_equal(before,self.rgb))
    def test_oxidation_estimate(self):
        rgb=np.full((160,160,3),.4,np.float32)
        rgb[:,60:100]=[.6,.25,.13]
        m=compute("steel_corroded",rgb,128)["orm.png"]
        self.assertEqual(m[:,110:120,2].min(),255)
        self.assertEqual(m[:,75:90,2].max(),0)
        self.assertLess(m[:,110:120,1].mean(),m[:,75:90,1].mean())

if __name__=="__main__": unittest.main()
