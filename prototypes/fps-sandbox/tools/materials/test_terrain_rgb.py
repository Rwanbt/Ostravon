"""CPU tests use synthetic fixtures only; they never qualify generated art."""
import json
from pathlib import Path
import tempfile
import unittest

import numpy as np
from PIL import Image

from prepare_terrain_rgb import (
    CONTRACT, MAPS, PROFILES, compute, normal_from_height, prepare,
    quantize, sha, stage, validate,
)


class TerrainRGBTests(unittest.TestCase):
    def test_profiles_match_catalog(self):
        catalog = Path(__file__).resolve().parents[2] / "assets/materials/catalog.json"
        entries = json.loads(catalog.read_text())
        entries = next(v for v in entries.values() if isinstance(v, list))
        terrain = {entry["id"]: entry for entry in entries if entry["id"] in PROFILES}
        self.assertEqual(set(terrain), set(PROFILES))
        for mid, (tile, relief, *_) in PROFILES.items():
            self.assertEqual(tile, terrain[mid]["tile_meters"])
            self.assertEqual(relief, terrain[mid]["relief_m"])
            self.assertEqual(terrain[mid]["pattern"], "organic")

    def test_metric_maps_are_deterministic_and_coherent(self):
        rgb = np.random.default_rng(42).uniform(.25, .65, (160, 160, 3)).astype(np.float32)
        original = rgb.copy()
        normals = []
        for mid, (tile, relief, lo, hi, *_) in PROFILES.items():
            maps = compute(mid, rgb, 128)
            self.assertEqual(set(maps), MAPS)
            self.assertTrue(all(np.array_equal(a, compute(mid, rgb, 128)[k]) for k, a in maps.items()))
            h = maps["height16.png"].astype(np.float32)/65535
            self.assertEqual(maps["height16.png"].dtype, np.uint16)
            self.assertTrue(np.array_equal(maps["depth.png"], quantize(1-h)))
            normal = quantize(normal_from_height(h, tile, relief)*.5+.5)
            self.assertTrue(np.array_equal(maps["normal.png"], normal))
            normals.append(normal.tobytes())
            orm = maps["orm.png"]
            self.assertFalse(orm[:, :, 2].any())
            self.assertGreaterEqual(orm[:, :, 1].min(), round(lo*255))
            self.assertLessEqual(orm[:, :, 1].max(), round(hi*255))
        self.assertEqual(len(set(normals)), len(PROFILES))
        self.assertTrue(np.array_equal(rgb, original))

    def test_invalid_rasters_rejected(self):
        for rgb in (np.zeros((128,128,3)), np.zeros((160,160,4)),
                    np.full((160,160,3), np.nan), np.zeros((160,160))):
            with self.assertRaises(ValueError):
                compute("soil_dry", rgb, 128)

    def test_native_candidate_stage_and_tamper(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = root / "fixture.png"
            candidate = root / "candidate"
            rng = np.random.default_rng(17)
            rgb = rng.integers(65, 160, (1056,1056,3), dtype=np.uint8)
            Image.fromarray(rgb).save(source)
            manifest = prepare("soil_dry", source, candidate, "synthetic CPU fixture", "test only")
            self.assertEqual(manifest["contract"], CONTRACT)
            self.assertEqual(manifest["source_sha256"], sha(source))
            self.assertEqual((candidate/"original.png").read_bytes(), source.read_bytes())
            self.assertEqual(manifest["runtime_size"], [1024,1024])
            self.assertTrue(manifest["provisional_seam_gate"])
            self.assertEqual(validate(candidate), manifest)
            dest = stage(candidate, root/"staged")
            self.assertEqual(dest.name, "terrainrgb_"+sha(candidate/"manifest.json")[:12])
            self.assertEqual(validate(dest), manifest)
            with self.assertRaises(ValueError):
                stage(candidate, root/"staged")
            with self.assertRaises(ValueError):
                prepare("soil_dry", source, candidate, "synthetic CPU fixture", "test only")
            (candidate/"depth.png").write_bytes(b"corrupt")
            with self.assertRaises(ValueError):
                validate(candidate)

    def test_undersized_source_rejected_without_writing(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = root/"undersized.png"
            Image.new("RGB", (1024,1024)).save(source)
            with self.assertRaises(ValueError):
                prepare("sand_dry", source, root/"candidate", "fixture", "test only")
            self.assertFalse((root/"candidate").exists())


if __name__ == "__main__":
    unittest.main()
