"""Focused Android preparation safety tests, no export or device access."""
import struct
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import prepare_android_review as a


class AndroidPreparationTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.project=Path(self.temp.name)
        self.base=self.project/".godot/material-compressed-review"
        self.base.mkdir(parents=True)
        self.source=self.base/"source"
        self.source.mkdir()

    def test_ctex_header_and_dimensions(self):
        path=self.source/"x.ctex"
        path.write_bytes(b"GST2"+struct.pack("<III",1,1024,1024)+b"data")
        self.assertEqual(a._ctex(path,1024),path)
        with self.assertRaises(ValueError):
            a._ctex(path,2048)
        path.write_bytes(b"fake")
        with self.assertRaises(ValueError):
            a._ctex(path,1024)

    def test_fresh_isolated_path(self):
        self.assertEqual(a._isolated(self.source,self.project),self.source)
        with self.assertRaises(ValueError):
            a._isolated(self.project/"outside",self.project)
        link=self.base/"linked"
        link.symlink_to(self.source,target_is_directory=True)
        with self.assertRaises(ValueError):
            a._isolated(link,self.project)
        with patch.object(a,"PROJECT",self.project):
            with self.assertRaises(ValueError):
                a.prepare(self.source,self.source,project=self.project)

    def test_wrong_selection_rejected(self):
        (self.source/"review_manifest.json").write_text("{}")
        with self.assertRaisesRegex(ValueError,"exact final18"):
            a.inventory(self.source)

    def test_unknown_scene_rejected_before_staging(self):
        with patch.object(a,"PROJECT",self.project):
            with self.assertRaisesRegex(ValueError,"Unknown Android review scene"):
                a.prepare(self.source,self.base/"new",project=self.project,scene="../bad")
        self.assertFalse((self.base/"new").exists())

    def test_preset_distinct_and_no_credentials(self):
        self.assertIn('architectures/arm64-v8a=true',a.PRESET_TEXT)
        self.assertIn('architectures/armeabi-v7a=false',a.PRESET_TEXT)
        self.assertIn('package/unique_name="'+a.PACKAGE+'"',a.PRESET_TEXT)
        self.assertNotIn("keystore",a.PRESET_TEXT)
        self.assertIn("Node3D",a.SCENE)
        self.assertIn("does not",a._readme())


if __name__=="__main__":
    unittest.main()
