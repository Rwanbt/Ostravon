"""Synthetic tests for matched-section neighbor diagnostics."""
import contextlib
import copy
import io
import json
from pathlib import Path
import tempfile
import unittest

from groom_neighbor_continuity import compare, main, strict_json

def fixture():
    roots=[dict(id=i,pos_mm=[x,0,z],q=[x/100,0,z/100])
           for i,(x,z) in enumerate([(10,15),(12,15),(14,15),(-10,15),(-12,15),(70,-10)])]
    rows=[dict(id=r["id"],x_mm=r["pos_mm"][0],z_mm=r["pos_mm"][2],
               descending_crossings=1,front_visible=True,body_front_z_mm=None,body_side_x_mm=None)
          for r in roots]
    return dict(generator_sha256="a"*64,center_m=[0,1.5,0],half_m=[.1,.1,.1],
                scalp_min_y_m=1.4,morph={"gender":-.7},root_count=len(roots),roots=roots,
                levels_mm=[20,0],sections=[dict(height_mm=h,rows=copy.deepcopy(rows)) for h in (20,0)])

class NeighborContinuityTest(unittest.TestCase):
    def setUp(self):
        self.a=fixture()
        self.b=copy.deepcopy(self.a)

    def test_identity(self):
        r=compare(self.a,self.b)
        self.assertEqual(r["status"],"diagnostic_only")
        self.assertEqual(r["root_pairs"],4)
        self.assertEqual(r["sections"][0]["pairs"],4)
        self.assertEqual(r["sections"][0]["increase_p95_mm"],0)
        self.assertEqual(r["sections"][0]["occupancy"]["lost_cells"],[])
        self.assertEqual(r["sections"][0]["zones"]["rear"]["pair_distances"]["pairs"],0)

    def test_extreme_separation_and_zone(self):
        self.b["sections"][0]["rows"][1]["x_mm"]=40
        s=compare(self.a,self.b)["sections"][0]
        self.assertEqual(s["new_separations_over_threshold"],2)
        self.assertEqual(s["max_increase_mm"],28)
        self.assertEqual(s["largest_increases"][0]["ids"],[0,1])
        self.assertEqual(s["zones"]["anterior"]["pair_distances"]["max_increase_mm"],28)
        self.assertTrue(s["occupancy"]["gained_cells"])

    def test_unmatched_crossings_explicit(self):
        self.b["sections"][0]["rows"].pop(1)
        s=compare(self.a,self.b)["sections"][0]
        self.assertEqual(s["unmatched_baseline_pairs"],2)
        self.assertEqual(s["unmatched_candidate_pairs"],0)
        self.assertEqual(s["occupancy"]["lost_ids"],[1])
        self.assertEqual(s["occupancy"]["matched_roots"],5)

    def test_order_invariant(self):
        self.b["roots"].reverse()
        self.b["sections"][0]["rows"].reverse()
        self.assertEqual(compare(self.a,self.a),compare(self.a,self.b))

    def test_cross_side_excluded(self):
        r=compare(self.a,self.b,radius=30)
        self.assertGreater(r["excluded_cross_side_pairs"],0)
        self.assertEqual(r["sections"][0]["pairs"],4)

    def test_no_matches_not_zero_distance(self):
        self.b["sections"][0]["rows"]=[]
        s=compare(self.a,self.b)["sections"][0]
        self.assertEqual(s["pairs"],0)
        self.assertIsNone(s["candidate_p95_mm"])
        self.assertEqual(s["unmatched_baseline_pairs"],4)

    def test_occupancy_negative_floor_and_visibility(self):
        self.b["sections"][0]["rows"][3]["x_mm"]=-.1
        self.b["sections"][0]["rows"][3]["front_visible"]=False
        self.b["sections"][0]["rows"][3]["descending_crossings"]=2
        s=compare(self.a,self.b)["sections"][0]["occupancy"]
        self.assertIn([-1,3,1],s["candidate_cells"])
        self.assertEqual(s["candidate_front_visible"],5)
        self.assertEqual(s["candidate_multiple_crossings"],1)

    def test_anatomy_mismatch(self):
        for key,value in (("center_m",[0,1.51,0]),("half_m",[.1,.2,.1]),("scalp_min_y_m",1.3),("morph",{"gender":.7})):
            with self.subTest(key=key):
                b=copy.deepcopy(self.a);b[key]=value
                with self.assertRaisesRegex(ValueError,"Different fitted anatomy"):
                    compare(self.a,b)
        self.b["roots"][0]["pos_mm"][0]+=1
        with self.assertRaisesRegex(ValueError,"Different fitted anatomy"):
            compare(self.a,self.b)

    def test_duplicate_roots_and_rows(self):
        self.b["roots"][1]["id"]=0
        with self.assertRaisesRegex(ValueError,"duplicate root"):
            compare(self.a,self.b)
        b=copy.deepcopy(self.a);b["sections"][0]["rows"][1]["id"]=0
        with self.assertRaisesRegex(ValueError,"duplicate section"):
            compare(self.a,b)

    def test_invalid_levels(self):
        for levels in ([20,20],[0,20],[20,float("nan")]):
            b=copy.deepcopy(self.a);b["levels_mm"]=levels
            with self.assertRaises(ValueError):compare(self.a,b)
        self.b["sections"][0]["height_mm"]=21
        with self.assertRaisesRegex(ValueError,"height mismatch"):compare(self.a,self.b)

    def test_invalid_values(self):
        for key,value in (("x_mm",float("inf")),("z_mm",float("nan")),("x_mm",True),
                          ("id",999),("id",False),("descending_crossings",0),
                          ("front_visible",1),("body_front_z_mm","bad"),("x_mm",10**1000)):
            with self.subTest(key=key,value=str(value)[:50]):
                b=copy.deepcopy(self.a);b["sections"][0]["rows"][0][key]=value
                with self.assertRaises(ValueError):compare(self.a,b)

    def test_invalid_options(self):
        for kwargs in ({"neighbors":0},{"neighbors":True},{"radius":float("inf")},{"cell":0},{"cell":1e-320},{"threshold":-1},{"extremes":101}):
            with self.subTest(kwargs=kwargs):
                with self.assertRaises(ValueError):compare(self.a,self.b,**kwargs)

    def test_strict_json(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"input.json"
            for bad in ('{"x":1,"x":2}','{"x":NaN}','{"x":Infinity}'):
                p.write_text(bad)
                with self.assertRaises(ValueError):strict_json(p)

    def test_cli_status_and_output(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp);a=p/"a.json";b=p/"b.json";out=p/"out.json"
            a.write_text(json.dumps(self.a));b.write_text(json.dumps(self.b))
            argv=["--baseline",str(a),"--candidate",str(b),"--output",str(out)]
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(main(argv),0)
                self.assertEqual(json.loads(out.read_text())["status"],"diagnostic_only")
                b.write_text("{}")
                self.assertEqual(main(argv),2)
                self.assertEqual(json.loads(out.read_text())["status"],"invalid")

if __name__=="__main__":
    unittest.main()
