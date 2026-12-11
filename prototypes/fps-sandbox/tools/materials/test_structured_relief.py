import unittest
import numpy as np
from structured_relief import geometry, compute, SPECS
from original_pbr import quantize, normal_from_height

class StructuredReliefTests(unittest.TestCase):
    def test_periodicity_signed_coordinates(self):
        rng=np.random.default_rng(42)
        u,v=rng.uniform(-2,2,(2,32,31))
        for mid in SPECS:
            a=geometry(mid,u,v)
            for x,y in ((1,0),(0,-1),(-2,2)):
                b=geometry(mid,u+x,v+y)
                for c,d in zip(a,b):
                    np.testing.assert_allclose(c,d,atol=2e-6,rtol=0)

    def test_joint_corridor_and_diversity(self):
        for mid,(cols,rows,px,py,relief,seed) in SPECS.items():
            r,c=np.meshgrid(np.arange(rows),np.arange(cols))
            # Exact vertical cell boundaries at row centres, including the stagger.
            v=(r+.5)/rows if mid=="brick_red" else r/rows
            u=(c-(r%2)*.5-(.25 if mid=="cobble_stone" else 0))/cols
            _,h,_,_,s,_=geometry(mid,u,v)
            self.assertTrue((s==0).all())
            # At the centres the masonry exists and elevations vary.
            _,h,_,_,s,_=geometry(mid,u+.5/cols,v)
            self.assertTrue((s==1).all())
            self.assertGreater(float(h.std()*relief),.0004)

    def test_partition_and_pbr(self):
        for mid in SPECS:
            a,b=compute(mid,128,rows=7),compute(mid,128,rows=64)
            for k in a:np.testing.assert_array_equal(a[k],b[k])
            h=a["height16.png"].astype(np.float32)/65535
            np.testing.assert_array_equal(a["depth.png"],quantize(1-h))
            np.testing.assert_array_equal(a["normal.png"],quantize(normal_from_height(h,[1.6,1.6],SPECS[mid][4])*.5+.5))
            self.assertFalse(a["orm.png"][...,2].any())
        with self.assertRaises(ValueError):compute("brick_red",128,strength=2)

if __name__=="__main__":unittest.main()
