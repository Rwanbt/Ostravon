import tempfile
import unittest
from pathlib import Path
import numpy as np
from PIL import Image
from prepare_generated_pavers import (ROOT, BASE_MAPS, BASE_SOURCE, SIZE,
    base_contract, compose, prepare, sample_stone, sha)
from structured_pavers import layout


class GeneratedPaverTests(unittest.TestCase):
    def test_patch_periodic_across_signed_tile_boundaries(self):
        swatch=np.random.default_rng(42).random((512,512,3),dtype=np.float32)
        u,v=np.meshgrid(np.linspace(-.97,.97,37),np.linspace(-.96,.96,31))
        a=sample_stone(swatch,*layout(u,v),.8)
        for dx,dy in ((1,0),(0,1),(-1,0),(0,-1),(2,-3)):
            b=sample_stone(swatch,*layout(u+dx,v+dy),.8)
            self.assertTrue(np.allclose(a,b,atol=1e-8))
        with self.assertRaises(ValueError):
            sample_stone(swatch,*layout(u,v),float("nan"))

    def test_candidate_preserves_all_geometry_and_mortar(self):
        source,runtime,base=base_contract(ROOT)
        original_hashes={p:sha(p) for p in [source/"manifest.json",runtime/"albedo.png",
            *(runtime/n for n in BASE_MAPS),*(source/n for n in BASE_SOURCE)]}
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            rng=np.random.default_rng(91)
            im=np.rint(rng.uniform(.25,.65,(512,512,3))*255).astype(np.uint8)
            Image.fromarray(im).save(root/"original.png")
            m=prepare(root/"original.png",root/"candidate","synthetic fixture","test only")
            dest=root/"candidate"
            self.assertEqual(m["base_recipe"],"cobble_v2")
            self.assertEqual(m["status"],"candidate")
            for n in BASE_MAPS:
                self.assertEqual(sha(dest/n),sha(runtime/n))
            for n in BASE_SOURCE:
                self.assertEqual(sha(dest/n),sha(source/n))
            with Image.open(source/"mask.png") as mask, Image.open(runtime/"albedo.png") as old, Image.open(dest/"albedo.png") as new:
                zero=np.asarray(mask)==0
                a,b=np.asarray(old),np.asarray(new)
                self.assertTrue(np.array_equal(a[zero],b[zero]))
                self.assertTrue(np.any(a[~zero]!=b[~zero]))
            self.assertEqual(sha(dest/"original.png"),sha(root/"original.png"))
            self.assertTrue(m["provisional_seam_gate"],m["metrics"])
            with self.assertRaises(ValueError):
                prepare(root/"original.png",dest,"test","test")
            self.assertEqual(original_hashes,{p:sha(p) for p in original_hashes})

    def test_invalid_input_rejected(self):
        with self.assertRaises(ValueError):
            compose(np.zeros((512,512,3)),np.zeros((32,32,3)),np.zeros((32,32)))
        with self.assertRaises(ValueError):
            compose(np.full((512,512,3),np.nan),np.zeros((SIZE,SIZE,3)),np.zeros((SIZE,SIZE)))


if __name__=="__main__":
    unittest.main()
