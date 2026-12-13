"""Bundle boundary tests and one actual colour/micro/plaster integration fixture."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
import zipfile

import numpy as np
from PIL import Image

from import_original_sources import import_bundle, read_bundle, ROOT


class SourceBundleTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.path = Path(cls.tmp.name)
        rng = np.random.default_rng(42)
        image = Image.fromarray(np.rint(rng.uniform(.25,.65,(1200,1200,3))*255).astype(np.uint8))
        cls.source = cls.path / "source.png"
        image.save(cls.source)
        cls.data = cls.source.read_bytes()

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def archive(self, name, ids=("cobble_stone",), invalid=False, extra=None):
        path = self.path / name
        entries = []
        for mid in ids:
            entries.append({"id":mid,"path":"sources/"+mid+".png",
                            "sha256":"0"*64 if invalid else hashlib.sha256(self.data).hexdigest(),
                            "source_size":[1200,1200],"origin":"synthetic fixture",
                            "rights":"test only","swatch_m":.8})
        with zipfile.ZipFile(path,"w") as z:
            z.writestr("bundle.json",json.dumps({"schema_version":1,
                "kind":"ostravon_original_rgb_sources","sources":entries}))
            for e in entries:
                z.writestr(e["path"],self.data)
            if extra:
                z.writestr(extra,b"invalid")
        return path

    def test_bad_digest_and_unexpected_member(self):
        for name,kwargs in (("bad.zip",{"invalid":True}),("unsafe.zip",{"extra":"../escape"}),
                            ("code.zip",{"extra":"script.py"})):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as tmp:
                with self.assertRaises(ValueError):
                    read_bundle(self.archive(name,**kwargs),Path(tmp))
                self.assertFalse((Path(tmp).parent/"escape").exists())

    def test_full_pipeline_and_no_overwrite(self):
        path = self.archive("valid.zip",("cobble_stone","plaster_aged"))
        review = self.path/"review"
        first=import_bundle(path,stage=True,root=ROOT,review_root=review)
        self.assertEqual(len(first["results"]),3)
        self.assertTrue(all(r["status"]=="staged" for r in first["results"]),first)
        second=import_bundle(path,stage=True,root=ROOT,review_root=review)
        self.assertTrue(all(r["status"]=="already_staged" for r in second["results"]),second)
        self.assertEqual(len(list(review.rglob("manifest.json"))),3)

    def test_validation_does_not_stage(self):
        review=self.path/"dry-run"
        result=import_bundle(self.archive("dry.zip",("plaster_aged",)),review_root=review)
        self.assertEqual(result["results"][0]["status"],"validated_not_staged")
        self.assertFalse(review.exists())


if __name__=="__main__":
    unittest.main()
