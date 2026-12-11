"""Contract tests for the review-only generated-image pipeline."""
import tempfile
import unittest
from pathlib import Path
import numpy as np
from PIL import Image
from prepare_generated_plaster import (build_maps, overlap_axis, wrap_blur,
    prepare, sha, seam_metrics, normal_from_height)
from original_pbr import normal_from_height as previous_normal


class GeneratedPlasterTests(unittest.TestCase):
    def fixture(self):
        return np.random.default_rng(42).uniform(.3,.7,(160,160,3)).astype(np.float32)

    def test_overlap_uses_contiguous_source(self):
        a=np.arange(160,dtype=np.float32)
        out=overlap_axis(a,128,0)
        self.assertEqual(out[0],a[128])
        self.assertEqual(out[-1],a[127])
        self.assertEqual(out[31],a[31])
        self.assertEqual(out.shape,(128,))

    def test_periodic_filter(self):
        a=np.random.default_rng(1).random((128,128)).astype(np.float32)
        self.assertTrue(np.allclose(wrap_blur(np.roll(a,5,0),6),np.roll(wrap_blur(a,6),5,0)))
        self.assertTrue(np.allclose(wrap_blur(np.ones((128,128),np.float32),6),1))

    def test_maps_repeatable_and_coherent(self):
        a=self.fixture();original=a.copy()
        maps=build_maps(a,128);again=build_maps(a,128)
        self.assertTrue(np.array_equal(a,original))
        self.assertEqual(set(maps),{'albedo.png','normal.png','orm.png','height16.png','depth.png'})
        for name,val in maps.items():
            self.assertTrue(np.array_equal(val,again[name]),name)
            self.assertEqual(val.shape[:2],(128,128))
        self.assertEqual(maps['height16.png'].dtype,np.uint16)
        self.assertFalse(maps['orm.png'][:,:,2].any())
        self.assertGreaterEqual(maps['orm.png'][:,:,1].min(),int(.70*255))
        h=maps['height16.png'].astype(np.float32)/65535
        n=maps['normal.png'].astype(np.float32)/255*2-1
        self.assertTrue(np.allclose(normal_from_height(h,2,.004),previous_normal(h,[2,2],.004)))
        self.assertTrue(np.allclose(np.linalg.norm(n,axis=-1),1,atol=.008))

    def test_invalid_inputs(self):
        for a in (np.zeros((128,128,3)),np.zeros((160,160,4)),np.full((160,160,3),np.nan),
                  np.zeros((160,150,3))):
            with self.assertRaises(ValueError):
                build_maps(a,128)
        for relief in (-1, float('nan'), .1):
            with self.assertRaises(ValueError):
                build_maps(self.fixture(),128,2,relief)

    def test_immutable_candidate_and_hashes(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);src=root/'source.png'
            Image.fromarray(np.rint(self.fixture()*255).astype(np.uint8)).save(src)
            dest=root/'candidate';original=sha(src)
            m=prepare(src,dest,'synthetic test','fixture only',128)
            self.assertEqual(m['status'],'candidate')
            self.assertEqual(sha(src),original)
            self.assertEqual(m['source_sha256'],original)
            self.assertEqual(sha(dest/'original.png'),original)
            for name,digest in m['files'].items():
                self.assertEqual(sha(dest/name),digest)
            with self.assertRaises(ValueError):
                prepare(src,dest,'test','fixture',128)

    def test_bad_image_modes_and_provenance(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);src=root/'bad.png'
            Image.new('RGBA',(160,160)).save(src)
            with self.assertRaises(ValueError):
                prepare(src,root/'candidate','test','fixture',128)
            self.assertFalse((root/'candidate').exists())


if __name__=='__main__':
    unittest.main()
