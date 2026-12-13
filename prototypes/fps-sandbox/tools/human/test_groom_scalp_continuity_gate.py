"""Focused synthetic tests for fixed-mask projected scalp continuity."""
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image, ImageDraw
from groom_scalp_continuity_gate import compare, load_view, analyze, main, REQUIRED, OPTIONAL

class ScalpContinuityGateTest(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.root=Path(self.temp.name)
        self.base=self.root/"baseline"
        self.candidate=self.root/"candidate"
        for folder in (self.base,self.candidate):
            folder.mkdir()
            for view in REQUIRED+OPTIONAL:
                mask=Image.new("RGB",(120,140),(30,40,50))
                ImageDraw.Draw(mask).rectangle((20,20,99,119),fill=(0,0,255))
                geom=mask.copy()
                ImageDraw.Draw(geom).rectangle((20,20,99,119),fill=(0,255,0))
                # Expected sagittal central part: 6px within +/-4.5% width.
                ImageDraw.Draw(geom).rectangle((57,20,62,119),fill=(0,0,255))
                mask.save(folder/f"{view}-mask.png")
                geom.save(folder/f"{view}-geometry.png")
    def tearDown(self):
        self.temp.cleanup()
    def paint(self,view,rect,rgb,kind="geometry",folder=None):
        p=(folder or self.candidate)/f"{view}-{kind}.png"
        with Image.open(p) as im:im=im.convert("RGB")
        ImageDraw.Draw(im).rectangle(rect,fill=rgb)
        im.save(p)
    def evaluate(self):
        return compare(self.base,self.candidate)
    def test_identity_pass(self):
        r=self.evaluate()
        self.assertTrue(r["pass"])
        self.assertEqual(len(r["views"]),7)
        self.assertFalse(r["failed_checks"])
    def test_expected_part_excluded_from_transverse(self):
        a=analyze(load_view(self.candidate,"top"),"top")
        self.assertEqual(a["regions"]["central_corridor"]["strict_skin_pixels"],600)
        self.assertEqual(a["transverse_rear"]["bilateral"]["skin_max_run_px"],0)
        self.assertEqual(a["transverse_rear"]["bilateral"]["nonhair_worst_5row_mean_pp"],0)
    def test_transverse_gap_fails_despite_closed_part(self):
        self.paint("top",(57,20,62,119),(0,255,0))
        self.paint("top",(25,62,94,65),(0,0,255))
        r=self.evaluate()
        self.assertFalse(r["pass"])
        self.assertLess(r["views"]["top"]["candidate"]["regions"]["whole"]["strict_skin_pixels"],600)
        self.assertTrue(any(c["metric"].startswith("transverse.") for c in r["failed_checks"]))
        self.assertTrue(any(c["metric"].startswith("transverse.left.") for c in r["failed_checks"]))
        self.assertTrue(any(c["metric"].startswith("transverse.right.") for c in r["failed_checks"]))
    def test_mixed_black_not_hair(self):
        self.paint("part-89",(25,62,54,68),(0,0,0))
        r=self.evaluate()
        self.assertFalse(r["pass"])
        self.assertTrue(any("nonhair" in c["metric"] for c in r["failed_checks"]))
        self.assertFalse(any("strict_skin" in c["metric"] for c in r["failed_checks"]))
    def test_flank_region_independent_of_other_side(self):
        self.paint("left",(22,24,44,55),(0,0,255))
        r=self.evaluate()
        self.assertFalse(r["pass"])
        self.assertTrue(any(c["view"]=="left" and "upper_left" in c["metric"] for c in r["failed_checks"]))
    def test_small_change_allowed(self):
        self.paint("back",(25,30,25,30),(0,0,255))
        self.assertTrue(self.evaluate()["pass"])
    def test_center_part_widening_separately_gated(self):
        self.paint("top",(56,20,63,119),(0,0,255))
        r=self.evaluate()
        self.assertFalse(r["pass"])
        self.assertTrue(any("central_corridor" in c["metric"] for c in r["failed_checks"]))
        self.assertFalse(any(c["metric"].startswith("transverse.") for c in r["failed_checks"]))
    def test_optional_views_absent_both(self):
        for f in (self.base,self.candidate):
            for v in OPTIONAL:
                for k in ("mask","geometry"):(f/f"{v}-{k}.png").unlink()
        r=self.evaluate()
        self.assertTrue(r["pass"])
        self.assertEqual(len(r["views"]),5)
        self.assertTrue(any(x.get("view")=="part-89" for x in r["skipped"]))
    def test_optional_incomplete_rejected(self):
        (self.candidate/"part-89-geometry.png").unlink()
        with self.assertRaisesRegex(ValueError,"incomplete optional"):
            self.evaluate()
    def test_mask_mismatch_rejected(self):
        self.paint("front",(0,0,0,0),(31,40,50),kind="mask")
        with self.assertRaisesRegex(ValueError,"registration mismatch"):
            self.evaluate()
    def test_size_mismatch_rejected(self):
        Image.new("RGB",(121,140)).save(self.candidate/"back-geometry.png")
        with self.assertRaisesRegex(ValueError,"size mismatch"):
            self.evaluate()
    def test_empty_scalp_rejected(self):
        Image.new("RGB",(120,140)).save(self.candidate/"top-mask.png")
        with self.assertRaisesRegex(ValueError,"empty bare"):
            self.evaluate()
    def test_mask_holes_not_bridged(self):
        # Remove a fixed strip from both bare masks, leave exposed scalp at
        # each side; the longest run must stop at the missing mask columns.
        for f in (self.base,self.candidate):
            self.paint("top",(35,62,39,62),(0,0,0),kind="mask",folder=f)
        self.paint("top",(25,62,49,62),(0,0,255))
        a=analyze(load_view(self.candidate,"top"),"top")
        self.assertEqual(a["transverse_rear"]["left"]["skin_max_run_px"],10)
    def test_cli_statuses(self):
        out=self.root/"report.json"
        argv=["--baseline",str(self.base),"--candidate",str(self.candidate),"--output",str(out)]
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(main(argv),0)
            self.paint("top",(25,62,94,65),(0,0,255))
            self.assertEqual(main(argv),1)
            self.assertEqual(json.loads(out.read_text())["status"],"fail")
            self.paint("front",(0,0,0,0),(31,40,50),kind="mask")
            self.assertEqual(main(argv),2)
            self.assertEqual(json.loads(out.read_text())["status"],"invalid")

if __name__=="__main__":
    unittest.main()
