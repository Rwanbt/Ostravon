"""Temporary metadata-only fixtures; no art or production candidates are written."""
import hashlib
import json
from pathlib import Path
import tempfile
import shutil
import unittest

from audit_family_rgb_batch import BASE_FILES, FAMILIES, audit, inspect_candidate


def candidate(root, *, origin="Unverified declaration", contract="organic-original-rgb-v1"):
    mid = "concrete_smooth"
    parent = root/"candidates"/mid
    parent.mkdir(parents=True,exist_ok=True)
    work = parent/"temporary"
    work.mkdir()
    files = {}
    for name in BASE_FILES:
        # Deliberately not an image: this test is only for the metadata/hash layer.
        data = name.encode()
        (work/name).write_bytes(data)
        files[name] = hashlib.sha256(data).hexdigest()
    metrics = {name:{axis:{"edge_p95":0,"interior_p95":0,"ratio":None,
                           "gradient_edge_p95":0,"gradient_interior_p95":0,
                           "gradient_ratio":None} for axis in ("x","y")}
               for name in BASE_FILES-{"original.png","height16.png"}}
    deps = {name:"a"*64 for name in ("prepare_organic_rgb.py","prepare_generated_plaster.py",
                                    "prepare_native_4k.py")}
    manifest = {"schema_version":1,"id":mid,"contract":contract,"status":"candidate",
                "pattern":"organic","source_sha256":files["original.png"],"files":files,
                "origin_declared":origin,"rights_declared":"Redistribution review pending",
                "tile_meters":[2.08,2.08],"relief_m":.002,"runtime_size":[1024,1024],
                "source_size":[1280,1280],"provisional_seam_gate":True,
                "metrics":metrics,"dependency_hashes":deps,"recipe_sha256":"a"*64}
    data = json.dumps(manifest).encode()
    (work/"manifest.json").write_bytes(data)
    return work.rename(parent/("organicrgb_"+hashlib.sha256(data).hexdigest()[:12]))


class BatchAuditTests(unittest.TestCase):
    def test_missing_and_incoming_are_distinct(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root/"incoming").mkdir()
            (root/"incoming"/"soil_dry_original.png").write_bytes(b"fixture")
            report = audit(root)
            self.assertEqual(report["planned"],18)
            self.assertEqual(report["missing_source_ids"],17)
            self.assertEqual(report["incoming_only_ids"],1)
            self.assertEqual(report["staged_ids"],0)
            self.assertEqual(len({mid for ids in FAMILIES.values() for mid in ids}),18)

    def test_digest_check_and_unverified_provenance(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            path = candidate(root)
            result = inspect_candidate(path,"organic","concrete_smooth")
            self.assertEqual(result["provenance"],"unverified")
            self.assertEqual(audit(root)["staged_ids"],1)
            (path/"normal.png").write_bytes(b"tamper")
            self.assertEqual(audit(root)["staged_ids"],0)
            self.assertEqual(audit(root)["error_count"],1)

    def test_manifest_digest_and_contract_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            path = candidate(root,contract="organic-original-rgb-v2")
            with self.assertRaisesRegex(ValueError,"Contract"):
                inspect_candidate(path,"organic","concrete_smooth")
        with tempfile.TemporaryDirectory() as temp:
            path = candidate(Path(temp))
            with (path/"manifest.json").open("ab") as stream:
                stream.write(b" ")
            with self.assertRaisesRegex(ValueError,"Revision digest"):
                inspect_candidate(path,"organic","concrete_smooth")

    def test_refined_lineage(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)
            parent=candidate(root)
            raw=(parent/"manifest.json").read_bytes()
            m=json.loads(raw)
            m.update(contract="family-refined-rgb-v1", parent_revision=parent.name,
                     parent_manifest_sha256=hashlib.sha256(raw).hexdigest(),
                     algorithm="refine_rgb_environment")
            m["dependency_hashes"]={key:"a"*64 for key in ("prepare_refined_rgb.py",
                "refine_rgb_environment.py","prepare_generated_plaster.py","prepare_native_4k.py")}
            payload=json.dumps(m).encode()
            refined=parent.parent/("refinedrgb_"+hashlib.sha256(payload).hexdigest()[:12])
            shutil.copytree(parent,refined)
            (refined/"manifest.json").write_bytes(payload)
            self.assertEqual(inspect_candidate(refined,"organic","concrete_smooth")["source_sha256"],m["source_sha256"])
            self.assertEqual(audit(root)["candidate_count"],2)
            m["parent_manifest_sha256"]="0"*64
            payload=json.dumps(m).encode()
            (refined/"manifest.json").write_bytes(payload)
            refined=refined.rename(parent.parent/("refinedrgb_"+hashlib.sha256(payload).hexdigest()[:12]))
            with self.assertRaisesRegex(ValueError,"lineage"):
                inspect_candidate(refined,"organic","concrete_smooth")
            self.assertEqual(audit(root)["error_count"],1)

    def test_fixture_declaration_and_symlinks_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            path = candidate(Path(temp),origin="Synthetic fixture")
            with self.assertRaisesRegex(ValueError,"fixture"):
                inspect_candidate(path,"organic","concrete_smooth")
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            path = candidate(root)
            outside = root/"copy.png"
            outside.write_bytes((path/"original.png").read_bytes())
            (path/"original.png").unlink()
            (path/"original.png").symlink_to(outside)
            with self.assertRaisesRegex(ValueError,"Symlink"):
                inspect_candidate(path,"organic","concrete_smooth")


if __name__=="__main__":
    unittest.main()
