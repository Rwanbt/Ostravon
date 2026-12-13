"""Focused local-transfer tests; no production archive or candidate mutations."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile
import stat

import build_candidate_transfer as t


class TransferTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory=Path(self.temp.name)
        self.review=self.directory/"selection.json"
        data=json.loads(t.DEFAULT_REVIEW.read_bytes())
        data["materials"]=[m for m in data["materials"] if m["id"]=="plaster_aged"]
        self.review.write_bytes(t._json_bytes(data))
        # Exercise the actual pinned artistic + generated parent without
        # creating a huge full bundle for a focused regression.
        self.patch=patch.object(t,"FAMILIES",{"legacy":("plaster_aged",)})
        self.patch.start()
        self.addCleanup(self.patch.stop)

    def test_roundtrip_closure_and_no_overwrite(self):
        archive=self.directory/"review.zip"
        report=t.build(self.review,archive)
        self.assertEqual(report["selected"],1)
        self.assertEqual(report["closure"],2)
        digest=report["manifest_sha256"]
        self.assertEqual(t.verify(archive,digest)["closure"],2)
        dest=self.directory/"quarantine"
        t.extract(archive,dest,digest)
        m=json.loads((dest/t.MANIFEST).read_bytes())
        self.assertTrue(m["quarantine_only"])
        self.assertIn("pending",m["rights"])
        self.assertEqual(set(x["revision"].split("_")[0] for x in m["closure"]),{"artisticrgb","generated"})
        with self.assertRaises(ValueError):
            t.extract(archive,dest,digest)
        with self.assertRaises(ValueError):
            t.build(self.review,archive)
        with self.assertRaises(ValueError):
            t.verify(archive,"0"*64)

    def test_path_and_special_entry_rejections(self):
        for name in ("../escape","/absolute","a\\b","a//b","a/../b","a/./b"):
            with self.subTest(name=name),self.assertRaises(ValueError):
                t._path(name)
        archive=self.directory/"bad.zip"
        with zipfile.ZipFile(archive,"w") as z:
            info=t._zip_info("unsafe")
            info.external_attr=(stat.S_IFLNK|0o777)<<16
            z.writestr(info,b"target")
        with self.assertRaises(ValueError):
            t.verify(archive,"0"*64)

    def test_tampered_payload_and_review_rejected(self):
        archive=self.directory/"good.zip"
        report=t.build(self.review,archive)
        bad=self.directory/"bad.zip"
        with zipfile.ZipFile(archive) as src,zipfile.ZipFile(bad,"w") as dst:
            for info in src.infolist():
                data=src.read(info)
                if info.filename.endswith("/albedo.png"):
                    data=bytes([data[0]^1])+data[1:]
                dst.writestr(info,data)
        dest=self.directory/"failed"
        with self.assertRaises(ValueError):
            t.extract(bad,dest,report["manifest_sha256"])
        self.assertFalse(dest.exists())
        m=json.loads(self.review.read_bytes())
        m["materials"][0]["manifest_sha256"]="0"*64
        self.review.write_bytes(t._json_bytes(m))
        with self.assertRaises(ValueError):
            t.build(self.review,self.directory/"bad_selection.zip")


if __name__=="__main__":
    unittest.main()
