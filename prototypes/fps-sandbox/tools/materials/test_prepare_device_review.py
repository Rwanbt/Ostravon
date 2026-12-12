"""Focused recipient safety/API tests without engine or actual 18-map staging."""
import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import build_candidate_transfer as transfer
import prepare_device_review as device


class DeviceReviewTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.q=self.root/"quarantine"
        (self.q/"source").mkdir(parents=True)
        self.payload=self.q/"review_manifest.json"
        self.payload.write_bytes(b"{}")
        self.manifest={"contract":transfer.CONTRACT,"rights":transfer.RIGHTS,
                       "quarantine_only":True,"files":{"review_manifest.json":{
                       "sha256":hashlib.sha256(b"{}").hexdigest(),"size":2}}}
        # Test the quarantine walk and independent SHA; the actual closure
        # inventory has separate transfer tests.
        self.manifest["files"]["source/plaster_aged/manifest.json"]={"sha256":"0"*64,"size":2}
        (self.q/"source/plaster_aged").mkdir()
        (self.q/"source/plaster_aged/manifest.json").write_bytes(b"{}")
        raw=transfer._json_bytes(self.manifest)
        (self.q/transfer.MANIFEST).write_bytes(raw)
        self.digest=hashlib.sha256(raw).hexdigest()

    def test_quarantine_digest_and_extra_file(self):
        with patch.object(transfer,"inventory",return_value=({},self.manifest)):
            self.assertEqual(device.verify_quarantine(self.q,self.digest),self.manifest)
            with self.assertRaises(ValueError):
                device.verify_quarantine(self.q,"0"*64)
            (self.q/"extra").write_text("bad")
            with self.assertRaises(ValueError):
                device.verify_quarantine(self.q,self.digest)

    def test_inventory_mismatch_and_symlink(self):
        with patch.object(transfer,"inventory",return_value=({},{})):
            with self.assertRaises(ValueError):
                device.verify_quarantine(self.q,self.digest)
        self.payload.unlink()
        self.payload.symlink_to(self.q/transfer.MANIFEST)
        with self.assertRaises(ValueError):
            device.verify_quarantine(self.q,self.digest)

    def test_commands_use_argv_and_alternating_order(self):
        commands=device._commands(self.root/"path with spaces","godot")
        self.assertEqual([x["name"] for x in commands][-4:],
                         ["mixed_compressed_a","mixed_raw_a","mixed_raw_b","mixed_compressed_b"])
        self.assertEqual(commands[1]["argv"][2],str(self.root/"path with spaces"))
        self.assertIn("--import",commands[1]["argv"])
        self.assertIn("does NOT".lower(),device._readme("mobile",self.digest).lower())

    def test_reject_unsafe_output_before_stage(self):
        project=self.root/"project"
        project.mkdir()
        (project/"project.godot").write_text("config_version=5")
        with patch.object(device,"stage") as stage:
            with self.assertRaises(ValueError):
                device.prepare(self.q,self.digest,project/"review","desktop",project=project)
            with self.assertRaises(ValueError):
                device.prepare(self.q,self.digest,self.q/"review","mobile",project=project)
            stage.assert_not_called()


if __name__=="__main__":
    unittest.main()
