import json
import tempfile
import unittest
from pathlib import Path
import numpy as np
from PIL import Image
import prepare_generated_bricks as bricks
import prepare_generated_pavers as pavers
from structured_microdetail import prepare,validate,read,derive,DETAIL,AMPLITUDE_M


class MicrodetailTests(unittest.TestCase):
    def test_constant_signal_no_change(self):
        height=np.full((1024,1024),32768,np.uint16)
        mask=np.full(height.shape,255,np.uint8)
        normal=np.broadcast_to(np.array([128,128,255],np.uint8),(1024,1024,3)).copy()
        h,n=derive(np.full(normal.shape,128,np.uint8),height,mask,normal,.012,.0003)
        self.assertTrue(np.array_equal(h,height))
        self.assertTrue(np.array_equal(n,normal))

    def test_both_families_exact_geometry_and_bounded_detail(self):
        for recipe in (bricks,pavers):
            with self.subTest(id=recipe.BASE_ID), tempfile.TemporaryDirectory() as tmp:
                root=Path(tmp);src=root/"swatch.png";base=root/"base";dest=root/"micro"
                rng=np.random.default_rng(91)
                Image.fromarray(np.rint(rng.uniform(.25,.65,(512,512,3))*255).astype(np.uint8)).save(src)
                recipe.prepare(src,base,"synthetic test","test only")
                m=prepare(base,dest)
                self.assertTrue(m["provisional_seam_gate"],m["metrics"])
                self.assertEqual(validate(dest),m)
                for key in ("albedo.png","height16.png","mask.png","depth.png","orm.png"):
                    self.assertEqual(pavers.sha(base/key),pavers.sha(dest/key))
                mask=read(base,"mask.png"); h0=read(base,"height16.png").astype(np.int32)
                h1=read(dest,DETAIL).astype(np.int32);n0=read(base,"normal.png");n1=read(dest,"normal.png")
                self.assertTrue(np.any(h0!=h1))
                self.assertTrue(np.any(n0!=n1))
                self.assertTrue(np.array_equal(h0[mask<255],h1[mask<255]))
                self.assertTrue(np.array_equal(n0[mask<255],n1[mask<255]))
                self.assertLessEqual(np.abs(h1-h0).max()*m["relief_m"]/65535,AMPLITUDE_M[recipe.BASE_ID]+m["relief_m"]/65535)
                # Rewriting the manifest hash cannot authorize invented detail.
                p=dest/"normal.png";p.write_bytes((base/"normal.png").read_bytes())
                m["files"]["normal.png"]=pavers.sha(p)
                (dest/"manifest.json").write_text(json.dumps(m))
                with self.assertRaises(ValueError):validate(dest)


if __name__=="__main__":unittest.main()
