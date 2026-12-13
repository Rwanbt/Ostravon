import unittest
import tempfile
import json
from pathlib import Path
import numpy as np
from PIL import Image
import prepare_generated_bricks as bricks
import prepare_generated_pavers as pavers
from stage_generated_structured import validate


class StructuredTests(unittest.TestCase):
    def test_brick_layout_periodic(self):
        u,v=np.meshgrid(np.linspace(-.97,.97,37),np.linspace(-.96,.96,31))
        for dx,dy in ((1,0),(0,1),(-1,0),(0,-1),(2,-3)):
            for a,b in zip(bricks.layout(u,v),bricks.layout(u+dx,v+dy)):
                self.assertTrue(np.allclose(a,b))
        self.assertAlmostEqual(float(bricks.layout(np.array(.0625),np.array(.025))[0]),0.)
        self.assertAlmostEqual(float(bricks.layout(np.array(0.),np.array(.075))[0]),0.)

    def test_candidates_and_tamper(self):
        for recipe in (bricks,pavers):
            with self.subTest(recipe=recipe.BASE_ID), tempfile.TemporaryDirectory() as tmp:
                root=Path(tmp);src=root/"swatch.png"; dest=root/"candidate"
                rng=np.random.default_rng(91)
                Image.fromarray(np.rint(rng.uniform(.25,.65,(512,512,3))*255).astype(np.uint8)).save(src)
                m=recipe.prepare(src,dest,"synthetic fixture","test only")
                self.assertTrue(m["provisional_seam_gate"],m["metrics"])
                self.assertEqual(validate(dest),m)
                source,runtime,_=recipe.base_contract(pavers.ROOT)
                with Image.open(source/"mask.png") as mask,Image.open(runtime/"albedo.png") as a,Image.open(dest/"albedo.png") as b:
                    zero=np.asarray(mask)==0
                    self.assertTrue(np.array_equal(np.asarray(a)[zero],np.asarray(b)[zero]))
                # A forged manifest cannot authorize changing the relief.
                p=dest/"normal.png";p.write_bytes((dest/"orm.png").read_bytes())
                m["files"]["normal.png"]=pavers.sha(p);m["base_files"]["normal.png"]=pavers.sha(p)
                (dest/"manifest.json").write_text(json.dumps(m))
                with self.assertRaises(ValueError):validate(dest)


if __name__=="__main__":unittest.main()
