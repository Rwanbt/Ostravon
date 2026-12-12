"""Focused readiness tests: pinned evidence, missing data and no auto-approval."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import material_release_readiness as r


class ReadinessTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.args={k:self.root/k for k in ("review","evidence_dir","root","quarantine","archive")}

    def test_pinned_json_rejects_tamper(self):
        p=self.root/"evidence.json"
        raw=b'{"complete":true}'
        p.write_bytes(raw)
        digest=hashlib.sha256(raw).hexdigest()
        self.assertEqual(r.pinned_json(p,digest),{"complete":True})
        p.write_bytes(b'{"complete":false}')
        with self.assertRaises(ValueError):
            r.pinned_json(p,digest)

    def test_missing_and_invalid_are_distinct(self):
        report=r.assess(**self.args)
        self.assertEqual(report["gates"]["exact_selection"]["status"],"missing")
        self.assertEqual(report["gates"]["arena_lab_review"]["status"],"missing")
        self.assertFalse(report["technical_review_pass"])
        self.assertFalse(report["promotion_ready"])
        self.args["review"].write_bytes(b"{}")
        self.assertEqual(r.assess(**self.args)["gates"]["exact_selection"]["status"],"invalid")

    def test_technical_pass_does_not_authorize_release(self):
        with patch.object(r,"selection",return_value={}),patch.object(r,"evidence",return_value={}), \
             patch.object(r,"source_check",return_value={}),patch.object(r,"compressed_check",return_value={}), \
             patch.object(r,"transfer_check",return_value={}),patch.object(r,"rights_check",return_value={}), \
             patch.object(r,"recipient_check",return_value={}),patch.object(r,"arena_check",return_value={}):
            report=r.assess(**self.args)
            self.assertTrue(report["technical_review_pass"])
            self.assertFalse(report["promotion_ready"])
            self.assertFalse(report["publication_ready"])
            self.assertIn("physical_android_smoke",report["gates"])
            self.assertIn("arena_training_smoke",report["gates"])
            self.assertEqual(report["gates"]["rights"]["status"],"blocked")
            for key in ("physical_rtx4070","physical_mobile","full_game_integration"):
                self.assertEqual(report["gates"][key]["status"],"missing")
            self.assertEqual(json.dumps(report,sort_keys=True,allow_nan=False),
                             json.dumps(r.assess(**self.args),sort_keys=True,allow_nan=False))

    def test_source_error_and_missing_evidence_fail_closed(self):
        with patch.object(r,"selection",return_value={}),patch.object(r,"evidence",side_effect=FileNotFoundError), \
             patch.object(r,"source_check",side_effect=ValueError("hash mismatch")):
            report=r.assess(**self.args)
            self.assertEqual(report["gates"]["source_audit"]["status"],"invalid")
            self.assertEqual(report["gates"]["desktop_compression_and_pack"]["status"],"missing")
            self.assertFalse(report["technical_review_pass"])
            self.assertFalse(report["promotion_ready"])


if __name__=="__main__":
    unittest.main()
