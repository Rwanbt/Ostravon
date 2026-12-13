"""Focused tests against immutable actual pinned parents copied to a temporary root."""
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import unittest

from audit_family_rgb_batch import ROOT, ARTISTIC_PARENTS, inspect_candidate, read_manifest, sha
from stage_artistic_rgb import stage, validate


class ArtisticStageTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.mid = "plaster_aged"
        self.family,rev,self.parent_digest,*_ = ARTISTIC_PARENTS[self.mid]
        self.parent = self.root/"candidates"/self.mid/rev
        shutil.copytree(ROOT/"candidates"/self.mid/rev,self.parent)
        self.dest = stage(self.mid,self.root)

    def test_exact_preservation_idempotence_and_reproduction(self):
        m=validate(self.dest,self.root)
        pm,_=read_manifest(self.parent/"manifest.json")
        self.assertEqual(self.dest.name,"artisticrgb_"+sha(self.dest/"manifest.json")[:12])
        self.assertEqual(set(m["files"]),set(pm["files"]))
        self.assertNotEqual(m["files"]["albedo.png"],pm["files"]["albedo.png"])
        for name in set(pm["files"])-{"albedo.png"}:
            self.assertEqual((self.dest/name).read_bytes(),(self.parent/name).read_bytes())
        self.assertEqual(stage(self.mid,self.root),self.dest)
        self.assertEqual(sha(self.parent/"manifest.json"),self.parent_digest)

    def _rewrite(self,change):
        p=self.dest/"manifest.json"
        m=json.loads(p.read_bytes())
        change(m)
        raw=(json.dumps(m,sort_keys=True)+"\n").encode()
        p.write_bytes(raw)
        new=self.dest.parent/("artisticrgb_"+hashlib.sha256(raw).hexdigest()[:12])
        self.dest.rename(new)
        self.dest=new

    def test_rehashed_wrong_lineage_metadata_and_recipe(self):
        for key,value in (("parent_revision","artisticrgb_000000000000"),
                          ("parent_manifest_sha256","0"*64),
                          ("pattern","directional"),("recipe_sha256","0"*64),
                          ("runtime_size",[2048,2048]),("rights_declared","Changed")):
            with self.subTest(key=key):
                original=json.loads((self.dest/"manifest.json").read_bytes())[key]
                self._rewrite(lambda m:m.update({key:value}))
                with self.assertRaises(ValueError):
                    inspect_candidate(self.dest,self.family,self.mid)
                self._rewrite(lambda m:m.update({key:original}))

    def test_rehashed_non_albedo_tamper(self):
        p=self.dest/"normal.png"
        p.write_bytes(p.read_bytes()+b"changed")
        self._rewrite(lambda m:m["files"].update({"normal.png":sha(p)}))
        with self.assertRaisesRegex(ValueError,"non-albedo changed"):
            inspect_candidate(self.dest,self.family,self.mid)

    def test_parent_tamper_and_unknown_id(self):
        p=self.parent/"albedo.png"
        p.write_bytes(p.read_bytes()+b"changed")
        with self.assertRaises(ValueError):
            inspect_candidate(self.dest,self.family,self.mid)
        with self.assertRaises(ValueError):
            stage("steel_plate",self.root)

    def test_bad_seam_declaration(self):
        self._rewrite(lambda m:m["metrics"]["albedo.png"]["x"].update({"ratio":2.}))
        with self.assertRaises(ValueError):
            inspect_candidate(self.dest,self.family,self.mid)


if __name__=="__main__":
    unittest.main()
