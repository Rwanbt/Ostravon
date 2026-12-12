"""Disposable test fixtures only; no engine or real production changes."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image
import stage_realism_rgb_runtime as s


class RuntimeStageTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.source=self.root/".godot/realism-rgb-review-r4"
        self.source.mkdir(parents=True)
        self.project=self.root/".godot/material-compressed-review/test"
        self.project.mkdir(parents=True)
        (self.project/"project.godot").write_text("config_version=5\n")
        rows=[]
        for mid,(tile,relief) in s.PROFILES.items():
            folder=self.source/mid
            folder.mkdir()
            for name in s.MAPS:
                Image.new("L" if name=="depth.png" else "RGB",(1024,1024)).save(folder/name)
            for name in ("height16.png","original.png","provenance.json"):
                (folder/name).write_bytes(b"fixture")
            hashes={name:s.sha(folder/name) for name in s.SOURCE_FILES}
            row={"id":mid,"tile_meters":[tile,tile],"relief_m":relief,
                 "source_sha256":hashes["original.png"],"provenance_sha256":hashes["provenance.json"]}
            manifest={**row,"schema_version":1,"contract":s.CONTRACT,"status":"review_only",
                      "pattern":"organic","provisional_seam_gate":True,"runtime_size":[1024,1024],
                      "source_size":[1152,1152],"files":hashes}
            (folder/"manifest.json").write_text(json.dumps(manifest))
            rows.append({**row,"manifest_sha256":s.sha(folder/"manifest.json")})
        (self.source/"review_manifest.json").write_text(json.dumps({
            "schema_version":1,"contract":s.CONTRACT,"completed":True,"review_only":True,
            "promotion_ready":False,"materials":rows}))
        pin=patch.object(s,"ROOT_SHA",s.sha(self.source/"review_manifest.json"))
        pin.start()
        self.addCleanup(pin.stop)

    def test_roundtrip_exact_and_no_overwrite(self):
        result=s.stage(self.source,self.project,root=self.root)
        dest=self.project/s.DEST
        self.assertEqual(result["runtime_maps"],16)
        self.assertEqual(len(result["expected_import_files"]),16)
        self.assertEqual(len(list(dest.rglob("*.png"))),16)
        self.assertEqual(len(list(dest.rglob("*.json"))),5)
        self.assertEqual(len(list(dest.rglob("*.import"))),16)
        for name,digest in s.inventory(self.source).items():
            self.assertEqual(s.sha(dest/name),digest)
        self.assertEqual((self.project/"project.godot").read_text(),"config_version=5\n")
        with self.assertRaises(ValueError):
            s.stage(self.source,self.project,root=self.root)

    def test_tampered_payload_rejected(self):
        (self.source/"clay_plain/albedo.png").write_bytes(b"tamper")
        with self.assertRaisesRegex(ValueError,"payload hash mismatch"):
            s.stage(self.source,self.project,root=self.root)
        self.assertFalse((self.project/s.DEST).exists())

    def test_symlink_and_outside_project(self):
        (self.project/"assets").symlink_to(self.source,target_is_directory=True)
        with self.assertRaises(ValueError):
            s.stage(self.source,self.project,root=self.root)
        with self.assertRaises(ValueError):
            s.stage(self.source,self.root,root=self.root)
        self.assertFalse((self.source/"materials").exists())

    def test_cleanup_after_copy_failure(self):
        with patch.object(s,"_copy",side_effect=OSError("fixture copy failure")):
            with self.assertRaises(OSError):
                s.stage(self.source,self.project,root=self.root)
        self.assertFalse((self.project/"assets").exists())
        self.assertTrue((self.project/"project.godot").is_file())


if __name__=="__main__":
    unittest.main()
