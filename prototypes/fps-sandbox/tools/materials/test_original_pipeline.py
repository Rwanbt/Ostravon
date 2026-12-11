import unittest
from pathlib import Path
import tempfile
from PIL import Image
from prepare_original_albedo import prepare,sha
import numpy as np
from original_recipes import generate
from structured_pavers import layout, ROWS, COLUMNS, PITCH
from original_pbr import normal_from_height, seam_metrics, periodic_organic_albedo, quantize


class OriginalPipelineTests(unittest.TestCase):
    def test_seed_deterministic(self):
        for recipe in ("aged_brick_v1","cobble_v1","cobble_v2","plaster_v1"):
            a,b=generate(recipe,128,42),generate(recipe,128,42)
            for name in a:
                self.assertTrue(np.array_equal(a[name],b[name]),(recipe,name))
                self.assertTrue(np.isfinite(a[name]).all())
                self.assertTrue(((0<=a[name])&(a[name]<=1)).all())

    def test_normal_convention_and_metre_scaling(self):
        y,x=np.mgrid[:64,:64].astype(np.float32)/64
        n=normal_from_height(x,[1.,1.],.02)
        self.assertLess(float(n[20,20,0]),0.)
        self.assertAlmostEqual(float(n[20,20,0]),-.02,delta=.00001)
        self.assertGreater(float(normal_from_height(y,[1.,1.],.02)[20,20,1]),0.)
        self.assertTrue(np.allclose(np.linalg.norm(n,axis=-1),1.,atol=1e-6))
        n2=normal_from_height(x,[2.,2.],.02)
        self.assertLess(abs(n2[20,20,0]),abs(n[20,20,0]))
        self.assertEqual(quantize(np.array([0.,1.]),16).tolist(),[0,65535])

    def test_cyclic_edge_detection(self):
        x=(np.arange(128)+.5)/128
        periodic=np.repeat((np.sin(x*2*np.pi)*.25+.5)[None,:],128,axis=0)
        self.assertLess(seam_metrics(periodic)["x"]["ratio"],1.5)
        broken=periodic.copy();broken[:,:8]+=.25
        self.assertGreater(seam_metrics(broken)["x"]["ratio"],3)
        flat=seam_metrics(np.ones((8,8)))
        self.assertIsNone(flat["x"]["ratio"])
        self.assertEqual(flat["x"]["edge_p95"],0)

    def test_organic_corrector_preserves_input(self):
        x=(np.arange(128)+.5)/128
        img=np.broadcast_to((.25+.5*x)[None,:,None],(128,128,3)).copy()
        initial=img.copy()
        after=periodic_organic_albedo(img)
        self.assertTrue(np.array_equal(initial,img))
        self.assertTrue(np.isfinite(after).all())
        self.assertLess(seam_metrics(after)["x"]["edge_p95"],seam_metrics(initial)["x"]["edge_p95"])


    def test_prepare_cli_contract(self):
        with tempfile.TemporaryDirectory() as temp:
            path=Path(temp)/"source.png"
            x=np.broadcast_to(np.linspace(30,180,128,dtype=np.uint8)[None,:,None],(128,128,3))
            Image.fromarray(x).save(path)
            before=sha(path)
            dest=Path(temp)/"candidate"
            prepare(path,dest,"synthetic fixture","project test",.85,.12)
            self.assertEqual(sha(dest/"original.png"),before)
            self.assertEqual(sha(path),before)
            self.assertTrue((dest/"manifest.json").is_file())
            with self.assertRaises(ValueError):
                prepare(path,dest,"synthetic fixture","project test",.85,.12)


    def test_paver_periodic_running_bond(self):
        # Periodicity under signed whole-tile offsets; even row count preserves stagger.
        u,v=np.meshgrid(np.linspace(-.97,.97,37),np.linspace(-.96,.96,31))
        baseline=layout(u,v)
        for dx,dy in ((1,0),(0,1),(-1,0),(0,-1),(2,-3)):
            candidate=layout(u+dx,v+dy)
            for a,b in zip(baseline[:2],candidate[:2]):
                self.assertTrue(np.allclose(a,b,atol=1e-10))
            for a,b in zip(baseline[2:],candidate[2:]):
                self.assertTrue(np.array_equal(a,b))
        self.assertEqual((ROWS,COLUMNS),(10,10))
        self.assertAlmostEqual(PITCH,.16)
        # Compare centres of two neighbouring rows: half a cell horizontally.
        lx0,ly0,r0,c0=layout(np.array(.025),np.array(0.0))
        lx1,ly1,r1,c1=layout(np.array(.075),np.array(.1))
        self.assertAlmostEqual(float(lx0),0.)
        self.assertAlmostEqual(float(lx1),0.)
        self.assertEqual((int(r0),int(r1)),(0,1))
        self.assertAlmostEqual(float(ly0),0.)
        self.assertAlmostEqual(float(ly1),0.)

    def test_paver_revision_has_improved_all_maps(self):
        import json
        root=Path(__file__).resolve().parents[2]/"assets/materials"
        old=json.loads((root/"source/history/cobble_stone/v1/source/manifest.json").read_text())
        new=json.loads((root/"source/cobble_stone/manifest.json").read_text())
        self.assertEqual((old["recipe"],new["recipe"]),("cobble_v1","cobble_v2"))
        self.assertEqual(new["layout"]["phase_cells"],[.25,.5])
        self.assertEqual(new["layout"]["stagger_fraction"],.5)
        for name,axes in new["seam_metrics"].items():
            with Image.open(root/"library/cobble_stone"/name) as image:
                actual=seam_metrics(np.asarray(image,dtype=np.float32)/255)
            self.assertEqual(axes,actual)
            for axis,metrics in actual.items():
                self.assertLessEqual(metrics["ratio"],1.5,(name,axis))
                self.assertLessEqual(metrics["gradient_ratio"],1.5,(name,axis))
                self.assertLess(metrics["ratio"],old["seam_metrics"][name][axis]["ratio"])
        for name,expected in old["source_files"].items():
            self.assertEqual(sha(root/"source/history/cobble_stone/v1/source"/name),expected)
        for name,expected in old["runtime_files"].items():
            self.assertEqual(sha(root/"source/history/cobble_stone/v1/runtime"/name),expected)
        for name,expected in old["recipe_hashes"].items():
            self.assertEqual(sha(root/"source/history/cobble_stone/v1/tools"/name),expected)


if __name__=="__main__":
    unittest.main()
