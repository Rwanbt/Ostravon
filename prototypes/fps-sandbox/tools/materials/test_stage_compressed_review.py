"""Isolated test fixtures only; no production images or Godot execution."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

from audit_family_rgb_batch import BASE_FILES
from stage_compressed_review import RUNTIME, stage, sidecar, import_params


def fixture(root):
    mid = "soil_dry"
    directory = root/"candidates"/mid
    directory.mkdir(parents=True)
    metrics = {name:{axis:{"edge_p95":0,"interior_p95":0,"ratio":None,
                           "gradient_edge_p95":0,"gradient_interior_p95":0,
                           "gradient_ratio":None} for axis in ("x","y")}
               for name in RUNTIME}
    m = {"id":mid,"schema_version":1,"status":"candidate","pattern":"organic",
         "contract":"terrain-original-rgb-v1","source_size":[1088,1088],
         "runtime_size":[1024,1024],"tile_meters":[4.,4.],"relief_m":.025,
         "origin_declared":"Explicit synthetic test fixture","rights_declared":"test only",
         "provisional_seam_gate":True,"metrics":metrics,"recipe_sha256":"a"*64,
         "dependency_hashes":{name:"a"*64 for name in ("prepare_terrain_rgb.py",
                               "prepare_generated_plaster.py","prepare_native_4k.py")}}
    def write_candidate(prefix, manifest):
        work = directory/"temporary"
        work.mkdir()
        for name in BASE_FILES:
            mode = "I;16" if name=="height16.png" else "L" if name=="depth.png" else "RGB"
            size = 1088 if name=="original.png" else 1024
            Image.new(mode,(size,size)).save(work/name)
        manifest["files"] = {name:hashlib.sha256((work/name).read_bytes()).hexdigest() for name in BASE_FILES}
        manifest["source_sha256"] = manifest["files"]["original.png"]
        data = json.dumps(manifest).encode()
        (work/"manifest.json").write_bytes(data)
        digest = hashlib.sha256(data).hexdigest()
        return work.rename(directory/(prefix+"_"+digest[:12])),digest
    parent,digest = write_candidate("terrainrgb",m)
    m.update(contract="family-refined-rgb-v1",parent_revision=parent.name,
             parent_manifest_sha256=digest,algorithm="refine_rgb_environment",
             dependency_hashes={name:"a"*64 for name in ("prepare_refined_rgb.py",
                "refine_rgb_environment.py","prepare_generated_plaster.py","prepare_native_4k.py")})
    refined,_ = write_candidate("refinedrgb",m)
    return parent,refined


class CompressedReviewTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.project = Path(temp.name)
        (self.project/".godot").mkdir()
        self.root = self.project/"source"
        self.parent,self.refined = fixture(self.root)
        self.output = self.project/".godot"/"review"

    def stage_fixture(self, mobile=False):
        # Allow the explicit fixture declaration only within this temporary test.
        with patch("audit_family_rgb_batch.FIXTURE_WORDS",re.compile(r"(?!)")):
            return stage(self.output,["soil_dry"],mobile,root=self.root,project=self.project)

    def test_isolated_copy_and_policy(self):
        report = self.stage_fixture(True)
        self.assertEqual(report["expected_sidecar_count"],4)
        directory = self.output/"textures"/"soil_dry"
        self.assertEqual({p.name for p in directory.iterdir()},set(RUNTIME)|{n+".import" for n in RUNTIME})
        for name in RUNTIME:
            self.assertEqual((directory/name).read_bytes(),(self.refined/name).read_bytes())
            text = (directory/(name+".import")).read_text()
            for key,value in import_params(name).items():
                self.assertIn(key+"="+value+"\n",text)
        self.assertIn("import_etc2_astc=true",(self.output/"project.godot").read_text())
        self.assertFalse((self.output/".godot").exists())
        self.assertEqual(report,json.loads((self.output/"review_manifest.json").read_text()))
        with self.assertRaisesRegex(ValueError,"already exists"):
            self.stage_fixture()

    def test_ambiguous_revision_requires_selection(self):
        manifest=json.loads((self.refined/"manifest.json").read_text())
        manifest["qualification"]="Synthetic second refinement for selection test"
        payload=json.dumps(manifest).encode()
        other=self.refined.parent/("refinedrgb_"+hashlib.sha256(payload).hexdigest()[:12])
        shutil.copytree(self.refined,other)
        (other/"manifest.json").write_bytes(payload)
        with patch("audit_family_rgb_batch.FIXTURE_WORDS",re.compile(r"(?!)")):
            with self.assertRaisesRegex(ValueError,"select explicitly"):
                stage(self.output,["soil_dry"],root=self.root,project=self.project)
            with self.assertRaisesRegex(ValueError,"Invalid selected revision"):
                stage(self.output,["soil_dry"],root=self.root,project=self.project,revisions={"soil_dry":"../escape"})
            report=stage(self.output,["soil_dry"],root=self.root,project=self.project,revisions={"soil_dry":other.name})
        self.assertEqual(report["materials"][0]["revision"],other.name)

    def test_legacy_2k_explicit_selection(self):
        mid="brick_red"
        parent=self.root/"candidates"/mid/"temporary"
        parent.mkdir(parents=True)
        names=BASE_FILES|{"mask.png","micro_delta16.png"}
        for name in names:
            mode="I;16" if name in {"height16.png","micro_delta16.png"} else "L" if name in {"depth.png","mask.png"} else "RGB"
            Image.new(mode,(2048,2048)).save(parent/name)
        hashes={name:hashlib.sha256((parent/name).read_bytes()).hexdigest() for name in names}
        manifest={"id":mid,"schema_version":1,"status":"offline_candidate",
                  "contract":"structured-relief-rgb-micro-v1","size":[2048,2048],
                  "tile_meters":[1.6,1.6],"relief_m":.012,"source_sha256":hashes["original.png"],
                  "origin_declared":"Explicit synthetic fixture","rights_declared":"test only",
                  "provisional_seam_gate":True,"files":hashes}
        payload=json.dumps(manifest).encode()
        revision="reliefmicro_"+hashlib.sha256(payload).hexdigest()[:12]
        (parent/"manifest.json").write_bytes(payload)
        folder=parent.rename(parent.parent/revision)
        with patch("audit_family_rgb_batch.FIXTURE_WORDS",re.compile(r"(?!)")), patch.dict("audit_family_rgb_batch.LEGACY_SHA",{mid:hashes["original.png"]}):
            with self.assertRaisesRegex(ValueError,"explicit original revision"):
                stage(self.output,[mid],root=self.root,project=self.project)
            report=stage(self.output,[mid],root=self.root,project=self.project,revisions={mid:revision})
        entry=report["materials"][0]
        self.assertEqual(entry["runtime_size"],[2048,2048])
        self.assertEqual(entry["pattern"],"structured")
        self.assertIsNone(entry["parent_revision"])
        self.assertEqual(entry["source_contract"],"structured-relief-rgb-micro-v1")
        self.assertEqual((self.output/"textures"/mid/"normal.png").read_bytes(),(folder/"normal.png").read_bytes())

    def test_remaps_expected(self):
        for name, suffixes in (("normal.png",(".s3tc.ctex",".etc2.ctex")),
                              ("albedo.png",(".bptc.ctex",".astc.ctex")),
                              ("orm.png",(".bptc.ctex",".astc.ctex")),
                              ("depth.png",(".ctex",))):
            _, paths = sidecar("textures/soil_dry/"+name,True)
            self.assertEqual(len(paths),len(suffixes))
            for path,suffix in zip(paths,suffixes):
                self.assertTrue(path.endswith(suffix))

    def test_parent_tamper_blocks_before_output(self):
        (self.parent/"normal.png").write_bytes(b"tamper")
        with self.assertRaisesRegex(ValueError,"File hash mismatch"):
            self.stage_fixture()
        self.assertFalse(self.output.exists())

    def test_fixture_refused_by_default_and_output_guard(self):
        with self.assertRaisesRegex(ValueError,"fixture"):
            stage(self.output,["soil_dry"],root=self.root,project=self.project)
        with self.assertRaisesRegex(ValueError,"fresh descendant"):
            stage(self.project/"production",["soil_dry"],root=self.root,project=self.project)
        self.output.symlink_to(self.project/"elsewhere")
        with self.assertRaisesRegex(ValueError,"Symlink"):
            self.stage_fixture()


if __name__=="__main__":
    unittest.main()
