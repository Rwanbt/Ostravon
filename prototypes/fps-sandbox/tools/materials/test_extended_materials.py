"""Verify every extended candidate against saved maps, not just manifest claims."""
import unittest
import json
import numpy as np
from PIL import Image
from build_extended_materials import ASSETS, SPECS, SIZE, gate, verify, sha, TOOL_NAMES
from extended_material_recipes import generate_extended
from original_pbr import quantize, normal_from_height, seam_metrics


class ExtendedTests(unittest.TestCase):
    def test_recipe_determinism(self):
        for key in SPECS:
            with self.subTest(key=key):
                a,b=generate_extended(key,128),generate_extended(key,128)
                self.assertEqual(set(a),{"albedo","height","ao","roughness","metallic","mask"})
                for name in a:
                    self.assertTrue(np.array_equal(a[name],b[name]),(key,name))
                    self.assertTrue(np.isfinite(a[name]).all())
                    self.assertTrue(((0<=a[name])&(a[name]<=1)).all())

    def test_catalogue_and_actual_maps(self):
        catalogue=json.loads((ASSETS/"catalog.json").read_text())
        entries={e["id"]:e for e in catalogue["materials"]}
        for key in SPECS:
            with self.subTest(key=key):
                entry=entries[key]
                self.assertEqual(entry["visual_kind"],"original")
                m=verify(entry)
                self.assertEqual(m["recipe_hashes"],{name:sha(ASSETS.parent.parent/"tools/materials"/name) for name in TOOL_NAMES})
                source,runtime=ASSETS/"source"/key,ASSETS/"library"/key
                def image(folder,name):
                    with Image.open(folder/name) as im:return np.asarray(im).copy()
                h=image(source,"height16.png").astype(np.float32)/65535
                self.assertEqual(h.shape,(SIZE,SIZE))
                self.assertTrue(np.array_equal(image(runtime,"depth.png"),quantize(1-h)))
                self.assertTrue(np.array_equal(image(runtime,"normal.png"),quantize(normal_from_height(h,[entry["tile_meters"]]*2,entry["relief_m"])*.5+.5)))
                orm=image(runtime,"orm.png")
                self.assertTrue(np.array_equal(orm[:,:,0],image(source,"ao.png")))
                self.assertTrue(np.array_equal(orm[:,:,1],image(source,"roughness.png")))
                self.assertTrue(np.array_equal(orm[:,:,2],image(source,"metallic.png")))
                if key=="steel_plate":
                    self.assertTrue((orm[:,:,2]==255).all())
                elif key=="steel_corroded":
                    self.assertEqual(int(orm[:,:,2].min()),0)
                    self.assertEqual(int(orm[:,:,2].max()),255)
                else:
                    self.assertFalse(orm[:,:,2].any())
                actual={name:seam_metrics(image(runtime,name).astype(np.float32)/255) for name in ("albedo.png","normal.png","orm.png","depth.png")}
                self.assertEqual(actual,m["seam_metrics"])
                self.assertTrue(gate(actual))
        self.assertEqual(len([e for e in entries.values() if e["visual_kind"]=="original"]),16)
        self.assertEqual(len([e for e in entries.values() if e["visual_kind"]=="native"]),3)


if __name__=="__main__":
    unittest.main()
