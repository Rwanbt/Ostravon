import unittest
import numpy as np
from relief_rgb_micro import derive, AMPLITUDE

class MicroNormalTests(unittest.TestCase):
    def fixture(self,size):
        axis=np.arange(size,dtype=np.float32)/size
        u,v=np.meshgrid(axis,axis)
        tone=np.uint8(np.clip(128+35*np.sin(u*2*np.pi*120)*np.cos(v*2*np.pi*100),0,255))
        a=np.repeat(tone[...,None],3,axis=2)
        h=np.full((size,size),40000,np.uint16)
        mask=np.full((size,size),255,np.uint8)
        mask[:,size//2-8:size//2+8]=0
        n=np.full_like(a,128);n[...,2]=255
        return a,h,mask,n

    def test_periodic_support_and_bounds(self):
        for size in (1024,2048):
            a,h,m,n=self.fixture(size)
            delta,n2=derive("cobble_stone",a,h,m,n,.018)
            self.assertLessEqual(float(np.abs(delta).max()),AMPLITUDE["cobble_stone"]+1e-8)
            np.testing.assert_array_equal(n2[m!=255],n[m!=255])
            self.assertGreater(np.count_nonzero(delta),size)
            self.assertTrue(np.any(n2!=n))
            np.testing.assert_array_equal(derive("cobble_stone",a,h,m,n,.018)[1],n2)

    def test_zero_and_constant(self):
        a,h,m,n=self.fixture(1024)
        delta,n2=derive("brick_red",a,h,m,n,.012,0)
        self.assertFalse(delta.any())
        np.testing.assert_array_equal(n,n2)
        a.fill(128)
        delta,n2=derive("brick_red",a,h,m,n,.012)
        self.assertFalse(delta.any())
        np.testing.assert_array_equal(n,n2)

    def test_invalid_inputs(self):
        a,h,m,n=self.fixture(1024)
        for strength in (float("nan"),-1,2):
            with self.assertRaises(ValueError):
                derive("brick_red",a,h,m,n,.012,strength)
        with self.assertRaises(ValueError):
            derive("brick_red",a,h.astype(np.float32),m,n,.012)
        with self.assertRaises(ValueError):
            derive("brick_red",a,h,m,n,float("nan"))

if __name__=="__main__":unittest.main()
