"""Synthetic in-memory fixtures, not real material sources."""
import unittest
import tempfile
from pathlib import Path

import numpy as np

from masonry_artistic_review import refine, element_ids, build


def fixture(mid, size=256):
    ids = element_ids(mid,size)
    mask = np.full((size,size),255,np.uint8)
    mask[:,::8] = 0
    rgb = np.broadcast_to(np.array([182,88,46],np.uint8),(size,size,3)).copy()
    return {"albedo.png":rgb,"mask.png":mask,"height16.png":ids.astype(np.uint16),
            "normal.png":rgb.copy(),"orm.png":rgb.copy()}


class ArtisticTests(unittest.TestCase):
    def test_brick_preserves_mortar_and_geometry(self):
        maps = fixture("brick_red")
        out = refine("brick_red",maps)
        again = refine("brick_red",maps)
        for key in maps:
            self.assertTrue(np.array_equal(out[key],again[key]))
            self.assertFalse(np.shares_memory(maps[key],out[key]))
            if key!="albedo.png":
                self.assertTrue(np.array_equal(maps[key],out[key]))
        face = maps["mask.png"]>127
        self.assertTrue(np.array_equal(out["albedo.png"][~face],maps["albedo.png"][~face]))
        self.assertLess(np.ptp(out["albedo.png"][face],axis=1).mean(),
                        np.ptp(maps["albedo.png"][face],axis=1).mean())
        self.assertTrue(np.all(maps["albedo.png"]==[182,88,46]))

    def test_element_variation_aligned(self):
        for mid in ("brick_red","cobble_stone"):
            maps = fixture(mid)
            ids = element_ids(mid,256)
            rgb = refine(mid,maps)["albedo.png"]
            face = maps["mask.png"]==255
            means = []
            for idx in np.unique(ids):
                pixels = rgb[(ids==idx)&face]
                self.assertTrue(np.all(pixels==pixels[0]))
                means.append(float(pixels.mean()))
            self.assertGreater(np.std(means),.3)
            self.assertLess(np.ptp(means),15)

    def test_plaster_constant_and_bounded_contrast(self):
        a = np.full((256,256,3),170,np.uint8)
        self.assertTrue(np.array_equal(refine("plaster_aged",{"albedo.png":a})["albedo.png"],a))
        a[:128] = 185
        b = refine("plaster_aged",{"albedo.png":a})["albedo.png"]
        self.assertGreater(b.astype(float).std(),a.astype(float).std())
        self.assertLessEqual(np.abs(b.astype(int)-a.astype(int)).max(),4)

    def test_reject_bad_mask_and_unsafe_output(self):
        with self.assertRaises(ValueError):
            refine("brick_red",{"albedo.png":np.zeros((128,128,3),np.uint8)})
        with tempfile.TemporaryDirectory() as temp:
            project = Path(temp)
            (project/".godot").mkdir()
            with self.assertRaisesRegex(ValueError,"isolated"):
                build(project/"production",project=project)
            output = project/".godot"/"occupied"
            output.mkdir()
            with self.assertRaisesRegex(ValueError,"existing"):
                build(output,project=project)


if __name__=="__main__":
    unittest.main()
