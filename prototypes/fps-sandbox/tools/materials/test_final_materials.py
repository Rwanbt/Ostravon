"""Final three candidate contracts; compare actual files and canonical maps."""
import unittest
import json
import numpy as np
from PIL import Image
from build_final_materials import ASSETS, SPECS, SIZE, TOOLS, sha, verify, gate
from final_material_recipes import generate
from original_pbr import quantize, normal_from_height, seam_metrics


class FinalMaterialsTests(unittest.TestCase):
    def test_determinism(self):
        for key in SPECS:
            with self.subTest(key=key):
                a,b=generate(key,128),generate(key,128)
                for name in a:
                    self.assertTrue(np.array_equal(a[name],b[name]))
                    self.assertTrue(np.isfinite(a[name]).all())
                    self.assertTrue(((0<=a[name])&(a[name]<=1)).all())

    def test_actual_maps(self):
        entries={e["id"]:e for e in json.loads((ASSETS/"catalog.json").read_text())["materials"]}
        for key in SPECS:
            with self.subTest(key=key):
                e=entries[key];self.assertEqual(e["visual_kind"],"original")
                m=verify(e)
                self.assertEqual(m["recipe_hashes"],{name:sha(ASSETS.parent.parent/"tools/materials"/name) for name in TOOLS})
                source,runtime=ASSETS/"source"/key,ASSETS/"library"/key
                def read(folder,name):
                    with Image.open(folder/name) as im:return np.asarray(im).copy()
                h=read(source,"height16.png").astype(np.float32)/65535
                self.assertEqual(h.shape,(SIZE,SIZE))
                self.assertTrue(np.array_equal(read(runtime,"depth.png"),quantize(1-h)))
                self.assertTrue(np.array_equal(read(runtime,"normal.png"),quantize(normal_from_height(h,[e["tile_meters"]]*2,e["relief_m"])*.5+.5)))
                orm=read(runtime,"orm.png")
                self.assertFalse(orm[:,:,2].any())
                self.assertTrue(np.array_equal(orm[:,:,0],read(source,"ao.png")))
                self.assertTrue(np.array_equal(orm[:,:,1],read(source,"roughness.png")))
                metrics={name:seam_metrics(read(runtime,name).astype(np.float32)/255) for name in ("albedo.png","normal.png","orm.png","depth.png")}
                self.assertEqual(metrics,m["seam_metrics"]);self.assertTrue(gate(metrics))
        self.assertEqual(sum(e["visual_kind"]=="original" for e in entries.values()),16)
        self.assertEqual(sum(e["visual_kind"]=="native" for e in entries.values()),3)


if __name__=="__main__":unittest.main()
