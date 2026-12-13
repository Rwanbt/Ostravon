"""Temporary explicit test fixtures; no repository art or production candidates."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch, Mock

from PIL import Image

from import_family_rgb_batch import import_batch, read_job, copy_incoming, process_job, RIGHTS


def fixture(folder, mid, color=(90,100,110)):
    source = folder/(mid+".png")
    Image.new("RGB",(1088,1088),color).save(source)
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    sidecar = {
        "id":mid,"source_sha256":digest,"review_status":"unreviewed",
        "origin":"local FLUX.3 generated RGB; test fixture, never real art",
        "prompt":"Explicit synthetic CPU test fixture","seed":42,"size":[1088,1088],
        "model_files":{key:{"name":key+".safetensors","bytes":123}
                       for key in ("diffusion_models","text_encoders","vae")},
    }
    (folder/(mid+".json")).write_text(json.dumps(sidecar))
    return source


class ImportBatchTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder = Path(self.temp.name)/"authoring"
        self.root = Path(self.temp.name)/"source"
        self.folder.mkdir()
        self.root.mkdir()

    def test_exact_hash_and_immutable_incoming(self):
        source = fixture(self.folder,"soil_dry")
        sidecar = source.with_suffix(".json")
        before = sidecar.read_bytes()
        job = read_job(self.folder,"soil_dry")
        self.assertIn("Explicit synthetic CPU test fixture",job["origin"])
        self.assertIn(hashlib.sha256(before).hexdigest(),job["origin"])
        self.assertIn("seed=42",job["origin"])
        destination = self.root/"soil_dry_original.png"
        copy_incoming(job,destination)
        copy_incoming(job,destination)
        self.assertEqual(source.read_bytes(),destination.read_bytes())
        self.assertEqual(before,sidecar.read_bytes())
        destination.write_bytes(b"other")
        with self.assertRaisesRegex(ValueError,"differs"):
            copy_incoming(job,destination)
        source.write_bytes(b"tamper")
        with self.assertRaisesRegex(ValueError,"SHA mismatch"):
            read_job(self.folder,"soil_dry")

    def test_approval_and_cross_id_duplicate(self):
        fixture(self.folder,"soil_dry")
        fixture(self.folder,"sand_dry")
        with self.assertRaises(ValueError):
            import_batch(self.folder,[],self.root)
        with patch("import_family_rgb_batch.process_job") as process:
            result = import_batch(self.folder,["soil_dry","sand_dry"],self.root)
            self.assertEqual([x["status"] for x in result["results"]],["error","error"])
            self.assertTrue(all("Cross-ID duplicate" in x["error"] for x in result["results"]))
            process.assert_not_called()
        self.assertFalse(any((self.root/"incoming").iterdir()))

    def test_continue_after_error_and_ignore_unaccepted(self):
        fixture(self.folder,"soil_dry")
        fixture(self.folder,"sand_dry",(100,110,120))
        with patch("import_family_rgb_batch.process_job",return_value={
            "id":"soil_dry","status":"staged"}) as process:
            report = import_batch(self.folder,["rock_natural","soil_dry"],self.root)
            self.assertEqual([x["status"] for x in report["results"]],["error","staged"])
            self.assertEqual(process.call_count,1)
            self.assertEqual(process.call_args.args[0]["id"],"soil_dry")

    def test_resume_requires_validation_and_same_provenance(self):
        fixture(self.folder,"soil_dry")
        job = read_job(self.folder,"soil_dry")
        (self.root/"incoming").mkdir()
        row = {"errors":[],"candidates":[{
            "source_sha256":job["sha256"],"origin_declared":job["origin"],
            "rights_declared":RIGHTS,"revision":"terrainrgb_test"}]}
        backend = Mock()
        with patch("import_family_rgb_batch.get_backend",return_value=backend):
            report = process_job(job,self.root,row)
            self.assertEqual(report["status"],"already_staged")
            backend.validate.assert_called_once_with(self.root/"candidates"/"soil_dry"/"terrainrgb_test")
            backend.prepare.assert_not_called()
            backend.stage.assert_not_called()
            row["candidates"][0]["origin_declared"]="Other declaration"
            with self.assertRaisesRegex(ValueError,"different provenance"):
                process_job(job,self.root,row)

    def test_alternative_resume_preserves_canonical_and_sidecar(self):
        fixture(self.folder,"soil_dry")
        job=read_job(self.folder,"soil_dry")
        (self.root/"incoming").mkdir()
        canonical=self.root/"incoming"/"soil_dry_original.png"
        canonical.write_bytes(b"existing canonical")
        row={"errors":[],"incoming":{"sha256":hashlib.sha256(canonical.read_bytes()).hexdigest()},
             "candidates":[{"source_sha256":job["sha256"],"origin_declared":job["origin"],
                           "rights_declared":RIGHTS,"revision":"terrainrgb_test"}]}
        backend=Mock()
        with patch("import_family_rgb_batch.get_backend",return_value=backend):
            self.assertEqual(process_job(job,self.root,row,alternative=True)["status"],"already_staged")
            self.assertEqual(process_job(job,self.root,row,alternative=True)["status"],"already_staged")
        alt=self.root/"incoming"/"alternatives"/"soil_dry"/job["sha256"]
        self.assertEqual(canonical.read_bytes(),b"existing canonical")
        self.assertEqual((alt/"original.png").read_bytes(),job["source"].read_bytes())
        self.assertEqual((alt/"provenance.json").read_bytes(),job["sidecar"].read_bytes())
        (alt/"provenance.json").write_bytes(b"tamper")
        with patch("import_family_rgb_batch.get_backend",return_value=backend):
            with self.assertRaisesRegex(ValueError,"provenance differs"):
                process_job(job,self.root,row,alternative=True)

    def test_existing_audited_incoming_blocks_cross_id_duplicate(self):
        source = fixture(self.folder,"soil_dry")
        (self.root/"incoming").mkdir()
        (self.root/"incoming"/"sand_dry_original.png").write_bytes(source.read_bytes())
        with patch("import_family_rgb_batch.process_job") as process:
            report = import_batch(self.folder,["soil_dry"],self.root)
            self.assertIn("Cross-ID duplicate",report["results"][0]["error"])
            process.assert_not_called()


if __name__=="__main__":
    unittest.main()
