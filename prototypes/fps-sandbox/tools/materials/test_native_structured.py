"""Small deterministic tests; full native 2K integration is an opt-in probe."""
import unittest
from unittest.mock import patch
import numpy as np
from prepare_native_structured import compute, valid_extent, dependency_hashes

class NativeStructuredTests(unittest.TestCase):
    def test_partition_invariance(self):
        rng=np.random.default_rng(42)
        image=rng.random((64,64,3),dtype=np.float32)
        for mid,base in (("brick_red",{"recipe":"aged_brick_v1","seed":17321,"relief_m":.012}),
                         ("cobble_stone",{"recipe":"cobble_v2","seed":28719,"relief_m":.018})):
            with self.subTest(mid=mid), patch("prepare_native_structured.SIZE",64):
                a=compute(image,mid,base,.4,7)
                b=compute(image,mid,base,.4,32)
                for name in a:
                    np.testing.assert_array_equal(a[name],b[name])
                self.assertEqual(a["height16.png"].dtype,np.uint16)
                self.assertFalse(a["orm.png"][...,2].any())

    def test_density_and_input_gate(self):
        base={"recipe":"cobble_v2","seed":28719,"relief_m":.018}
        with self.assertRaisesRegex(ValueError,"density"):
            compute(np.zeros((512,512,3),np.float32),"cobble_stone",base,1.6)
        for x in (True,None,float("nan"),float("inf"),.39,1.61):
            self.assertFalse(valid_extent(x))
        self.assertIn("structured_pavers.py",dependency_hashes("cobble_stone"))

if __name__=="__main__":unittest.main()
