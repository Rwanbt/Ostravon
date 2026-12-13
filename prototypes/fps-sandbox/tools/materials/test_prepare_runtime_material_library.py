"""Focused runtime candidate library tests, without Godot imports or exports."""
import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import prepare_runtime_material_library as lib


def row(mid):
    tile,relief=lib.METRIC_PROFILES[mid]
    pattern=("structured" if mid in ("brick_red","cobble_stone") else
             "directional" if mid in ("steel_plate","carbon_composite","wood_oak","fabric_technical")
             else "organic")
    return {"id":mid,"tile_meters":[tile,tile],"relief_m":relief,"pattern":pattern}


class RuntimeLibraryTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.project=Path(self.temp.name)
        self.base=self.project/".godot/material-compressed-review"
        self.base.mkdir(parents=True)
        self.src=self.base/"source"
        self.src.mkdir()
        self.dest=self.base/"destination"

    def test_metric_projection_and_native_material(self):
        for mid in lib.ALL_FAMILY:
            r=row(mid)
            settings=lib.settings(r)
            text=lib.material_text(r,settings)
            self.assertIn('[gd_resource type="ORMMaterial3D"',text)
            self.assertEqual(settings["uv1_scale"],[1/r["tile_meters"][0]]*3)
            self.assertEqual(settings["uv1_triplanar"],r["pattern"]=="organic")
            self.assertEqual(settings["uv1_world_triplanar"],r["pattern"]=="organic")
            self.assertEqual(settings["anisotropy_enabled"],mid=="steel_plate")
            self.assertIn(f'res://{lib.LIBRARY}/{mid}/albedo.png',text)
            self.assertNotIn("depth.png",text)
            self.assertNotIn("original.png",text)
            self.assertIn("heightmap_enabled = false",text)
            self.assertNotIn("\nmetallic =",text)
            self.assertNotIn("\nroughness =",text)
        self.assertAlmostEqual(lib.settings(row("steel_plate"))["anisotropy"],.65)
        bad=row("brick_red")
        bad["pattern"]="organic"
        with self.assertRaises(ValueError):
            lib.settings(bad)

    def test_copy_integrity(self):
        src=self.src/"source.png"
        src.write_bytes(b"fixture")
        digest=hashlib.sha256(b"fixture").hexdigest()
        dest=self.src/"copy.png"
        lib._copy_verified(src,dest,digest)
        self.assertEqual(src.read_bytes(),dest.read_bytes())
        with self.assertRaises(FileExistsError):
            lib._copy_verified(src,dest,digest)
        with self.assertRaises(ValueError):
            lib._copy_verified(src,self.src/"bad.png","0"*64)

    def test_reject_existing_or_wrong_selection(self):
        self.dest.mkdir()
        marker=self.dest/"keep"
        marker.write_text("unchanged")
        with self.assertRaises(ValueError):
            lib.prepare(self.src,self.dest,"desktop",project=self.project)
        self.assertEqual(marker.read_text(),"unchanged")
        self.dest.rmdir() if not marker.exists() else None
        with self.assertRaises(ValueError):
            lib.prepare(self.src,self.project/"outside","desktop",project=self.project)
        with patch.object(lib,"inventory",return_value=({"materials":[]},{})):
            with self.assertRaises(ValueError):
                lib.prepare(self.src,self.base/"new","mobile",project=self.project)
        self.assertFalse((self.base/"new").exists())

    def test_cleanup_on_partial_failure(self):
        rows=[row(mid) for mid in lib.ALL_FAMILY]
        with patch.object(lib,"inventory",return_value=({"materials":rows},{})):
            with self.assertRaises(KeyError):
                lib.prepare(self.src,self.dest,"desktop",project=self.project)
        self.assertFalse(self.dest.exists())
        self.assertTrue(self.src.is_dir())


if __name__=="__main__":
    unittest.main()
