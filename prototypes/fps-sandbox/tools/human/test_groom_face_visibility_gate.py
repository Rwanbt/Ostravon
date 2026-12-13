"""Focused synthetic tests; temporary data follows TMPDIR on the calling host."""
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image, ImageDraw
from groom_face_visibility_gate import compare, face_regions, load_view, main

class FaceVisibilityGateTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.front = self.root / "v19"
        self.profile = self.root / "v23"
        self.candidate = self.root / "candidate"
        for folder in (self.front, self.profile, self.candidate):
            folder.mkdir()
            for view in ("front", "left", "right"):
                self.fixture(folder, view)

    def tearDown(self):
        self.temp.cleanup()

    @staticmethod
    def fixture(folder, view):
        mask = Image.new("RGB", (120, 140), (30,40,50))
        d = ImageDraw.Draw(mask)
        d.rectangle((45,20,84,59), fill=(255,0,0))
        d.rectangle((20,5,39,19), fill=(0,0,255))
        geom = mask.copy()
        d = ImageDraw.Draw(geom)
        d.rectangle((10,20,34,110), fill=(0,255,0))
        if view == "right":
            mask = mask.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            geom = geom.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        mask.save(folder/f"{view}-mask.png")
        geom.save(folder/f"{view}-geometry.png")

    def paint(self, view, rect, rgb, kind="geometry"):
        p = self.candidate/f"{view}-{kind}.png"
        with Image.open(p) as im:
            im = im.convert("RGB")
        ImageDraw.Draw(im).rectangle(rect, fill=rgb)
        im.save(p)

    def evaluate(self):
        return compare(self.front,self.profile,self.candidate)

    def test_identity_pass(self):
        r=self.evaluate()
        self.assertTrue(r["pass"])
        self.assertEqual(len(r["checks"]),31)
        self.assertEqual(r["failed_checks"],[])

    def test_front_independent_cheek(self):
        self.paint("front",(45,43,48,54),(0,255,0))
        r=self.evaluate()
        self.assertFalse(r["pass"])
        self.assertTrue(any(c["metric"]=="exposure.cheek_image_left_pp" for c in r["failed_checks"]))
        self.assertTrue(all(c["view"]=="front" for c in r["failed_checks"]))

    def test_profile_eye_nose_occlusion_even_without_gaps(self):
        self.paint("left",(67,33,83,49),(0,255,0))
        r=self.evaluate()
        self.assertFalse(r["pass"])
        self.assertTrue(any(c["view"]=="left" and c["metric"]=="exposure.eye_nose_pp" for c in r["failed_checks"]))

    def test_black_pixels_are_not_exposure(self):
        self.paint("right",(36,33,52,49),(0,0,0))
        r=self.evaluate()
        self.assertFalse(r["pass"])
        eye=r["views"]["right"]["face"]["candidate"]["eye_nose"]
        self.assertGreater(eye["mixed_pixels"],0)
        self.assertEqual(eye["hair_pixels"],0)
        self.assertTrue(any(c["metric"]=="exposure.eye_nose_pp" for c in r["failed_checks"]))

    def test_gap_independent_of_face(self):
        self.paint("left",(29,34,31,37),(30,40,50))
        r=self.evaluate()
        self.assertFalse(r["pass"])
        self.assertTrue(all(c["metric"].startswith("gap.") for c in r["failed_checks"]))
        self.assertEqual(r["views"]["left"]["leading_gaps"]["candidate"]["upper"]["gap_pixels"],12)

    def test_missing_hair_rows_cannot_pass_gap_gate(self):
        self.paint("right",(0,70,119,72),(30,40,50))
        r=self.evaluate()
        self.assertFalse(r["pass"])
        self.assertTrue(any(c["metric"]=="gap.below_jaw.missing_rows" for c in r["failed_checks"]))

    def test_mask_mismatch_rejected(self):
        self.paint("left",(0,0,0,0),(31,40,50),kind="mask")
        with self.assertRaisesRegex(ValueError,"registration mismatch"):
            self.evaluate()

    def test_size_mismatch_rejected(self):
        Image.new("RGB",(121,140)).save(self.candidate/"front-geometry.png")
        with self.assertRaisesRegex(ValueError,"size mismatch"):
            self.evaluate()

    def test_missing_anatomy_rejected(self):
        Image.new("RGB",(120,140)).save(self.candidate/"right-mask.png")
        with self.assertRaisesRegex(ValueError,"missing bare"):
            self.evaluate()

    def test_mirror_exposure(self):
        left=face_regions(load_view(self.candidate,"left"),"left")
        right=face_regions(load_view(self.candidate,"right"),"right")
        self.assertEqual(left,right)

    def test_cli_valid_and_invalid_status(self):
        output=self.root/"result.json"
        argv=["--front-reference",str(self.front),"--profile-reference",str(self.profile),
              "--candidate",str(self.candidate),"--output",str(output)]
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(main(argv),0)
            self.assertTrue(json.loads(output.read_text())["pass"])
            self.paint("front",(45,43,48,54),(0,255,0))
            self.assertEqual(main(argv),1)
            self.assertEqual(json.loads(output.read_text())["status"],"fail")
            self.paint("left",(0,0,0,0),(31,40,50),kind="mask")
            self.assertEqual(main(argv),2)
            self.assertEqual(json.loads(output.read_text())["status"],"invalid")

if __name__=="__main__":
    unittest.main()
