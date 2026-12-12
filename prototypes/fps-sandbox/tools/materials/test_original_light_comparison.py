"""Small deterministic tests for the evidence boundary."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image
from compare_original_light import compare
from audit_original_rgb_sources import audit


class OriginalLightTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        cases = []
        for side, color in (("baseline", (10,20,30)),("rgb",(20,20,30))):
            path = self.root / f"near_0_{side}.png"
            Image.new("RGB",(320,180),color).save(path)
            cases.append({"view":"near","light":0,"side":side,"file":path.name,
                          "sha256":hashlib.sha256(path.read_bytes()).hexdigest(),
                          "camera":"fixed","light_name":"direct"})
        self.report = {"complete":True,"renderer":"forward_plus","material":"brick_red",
                       "fixture":True,"smoke":True,"resolution":[320,180],
                       "matched_data_maps":True,"source_sha256":"0"*64,"size":1024,
                       "adapter":"fixture","cases":cases}
        self.write()

    def tearDown(self):
        self.temp.cleanup()

    def write(self):
        (self.root/"results.json").write_text(json.dumps(self.report))

    def test_explicit_fixture_only(self):
        with self.assertRaisesRegex(ValueError,"Fixture"):
            compare(self.root)
        result = compare(self.root,allow_fixture=True)
        self.assertAlmostEqual(result["pairs"][0]["mean_abs_rgb_8bit"],10/3)
        self.assertEqual(result["pairs"][0]["fraction_pixels_any_channel_gt8"],1.)

    def test_capture_corruption(self):
        (self.root/"near_0_rgb.png").write_bytes(b"bad")
        with self.assertRaisesRegex(ValueError,"integrity"):
            compare(self.root,allow_fixture=True)

    def test_missing_duplicate_and_camera_mismatch(self):
        cases = self.report["cases"]
        self.report["cases"] = cases[:1]
        self.write()
        with self.assertRaisesRegex(ValueError,"Missing"):
            compare(self.root,allow_fixture=True)
        self.report["cases"] = cases+[cases[0]]
        self.write()
        with self.assertRaisesRegex(ValueError,"duplicate"):
            compare(self.root,allow_fixture=True)
        self.report["cases"] = cases
        cases[1]["camera"] = "different"
        self.write()
        with self.assertRaisesRegex(ValueError,"camera"):
            compare(self.root,allow_fixture=True)

    def test_roughness_requires_matched_control(self):
        self.report.update(comparison_kind="roughness-mips",same_candidate=True,
                           control_capture=True,baseline="same",candidate="same")
        self.write()
        with self.assertRaisesRegex(ValueError,"Missing"):
            compare(self.root,allow_fixture=True)
        path=self.root/"near_0_control.png"
        Image.new("RGB",(320,180),(10,20,30)).save(path)
        case=dict(self.report["cases"][0],side="control",file=path.name,
                  sha256=hashlib.sha256(path.read_bytes()).hexdigest())
        self.report["cases"].append(case)
        self.write()
        self.assertTrue(compare(self.root,allow_fixture=True)["pairs"][0]["control_stable"])
        Image.new("RGB",(320,180),(20,20,30)).save(path)
        case["sha256"]=hashlib.sha256(path.read_bytes()).hexdigest()
        self.write()
        self.assertFalse(compare(self.root,allow_fixture=True)["pairs"][0]["control_stable"])
        self.report["candidate"]="different"
        self.write()
        with self.assertRaisesRegex(ValueError,"same candidate"):
            compare(self.root,allow_fixture=True)

    def test_controlled_rgb_and_micro(self):
        self.report.update(control_capture=True, comparison_kind="rgb")
        self.write()
        with self.assertRaisesRegex(ValueError,"Missing"):
            compare(self.root,allow_fixture=True)
        path=self.root/"near_0_control.png"
        Image.new("RGB",(320,180),(10,20,30)).save(path)
        self.report["cases"].append(dict(self.report["cases"][0],side="control",file=path.name,
            sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
        self.write()
        self.assertTrue(compare(self.root,allow_fixture=True)["pairs"][0]["control_stable"])
        self.report.update(comparison_kind="micro-normal",matched_non_normal_maps=True,matched_data_maps=False)
        self.write()
        self.assertTrue(compare(self.root,allow_fixture=True)["pairs"][0]["control_stable"])

    def test_appearance_requires_same_candidate_and_parameters(self):
        self.report.update(comparison_kind="appearance-wet",control_capture=True,
            same_candidate=True, baseline="same", candidate="same", size=2048,
            appearance_parameters={"a_wetness":0.0,"b_wetness":0.75,"a_macro":0.14,
                "b_macro":0.14,"a_stone":0.10,"b_stone":0.10})
        path=self.root/"near_0_control.png"
        Image.new("RGB",(320,180),(10,20,30)).save(path)
        self.report["cases"].append(dict(self.report["cases"][0],side="control",file=path.name,
            sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
        self.write()
        self.assertTrue(compare(self.root,allow_fixture=True)["pairs"][0]["control_stable"])
        self.report["appearance_parameters"]["b_wetness"]=0.5
        self.write()
        with self.assertRaisesRegex(ValueError,"parameters"):
            compare(self.root,allow_fixture=True)

    def test_wrong_archive_rejected(self):
        path = self.root/"not-original.zip"
        path.write_bytes(b"fixture")
        with self.assertRaisesRegex(ValueError,"Unexpected original"):
            audit(path)


if __name__ == "__main__":
    unittest.main()
