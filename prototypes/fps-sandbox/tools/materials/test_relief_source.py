import unittest
import numpy as np
from structured_relief import compute, SPECS
from prepare_relief_source import compose
from unittest.mock import patch
from pathlib import Path
import tempfile
from import_original_sources import import_bundle, RECIPES

class ReliefSourceTests(unittest.TestCase):
    def test_partition_and_mortar(self):
        swatch=np.random.default_rng(42).random((256,256,3),dtype=np.float32)
        for mid in SPECS:
            maps=compute(mid,128)
            before={k:v.copy() for k,v in maps.items()}
            a=compose(mid,swatch,maps,.4,7)
            b=compose(mid,swatch,maps,.4,64)
            np.testing.assert_array_equal(a,b)
            mortar=maps["mask.png"]<=127
            np.testing.assert_array_equal(a[mortar],maps["albedo.png"][mortar])
            self.assertTrue(np.any(a[~mortar]!=maps["albedo.png"][~mortar]))
            for k,v in maps.items():
                np.testing.assert_array_equal(v,before[k])

    def test_bad_inputs(self):
        maps=compute("brick_red",128)
        for bad in (float("nan"),True,.39,1.61):
            with self.assertRaises(ValueError):
                compose("brick_red",np.zeros((128,128,3),np.float32),maps,bad)
        with self.assertRaisesRegex(ValueError,"density"):
            compose("brick_red",np.zeros((8,8,3),np.float32),maps,.4)
        with self.assertRaises(ValueError):
            compose("brick_red",np.full((128,128,3),np.nan),maps,.4)

    def test_independent_rgb_path_when_canonical_rejected(self):
        # The new route has its own seam gate, not a dependency on the old
        # canonical colour route. Mock only dispatch and verify a valid result.
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            archive=root/"bundle.zip"
            archive.write_bytes(b"fixture")
            entry={"id":"brick_red","source_sha256":"0"*64,"sha256":"0"*64,
                   "source_size":[1254,1254],"origin":"fixture","rights":"test only","swatch_m":.4}
            def prepare(mid,source,destination,*args):
                destination.mkdir()
                (destination/"manifest.json").write_text('{"size":1024}')
            with patch("import_original_sources.read_bundle",return_value=[(entry,root/"source.png")]), \
                 patch.object(RECIPES["brick_red"],"prepare",side_effect=ValueError("old seam gate")), \
                 patch("import_original_sources.relief_rgb.prepare",side_effect=prepare), \
                 patch("import_original_sources.relief_rgb.validate"):
                result=import_bundle(archive,review_root=root/"review",relief_source=True)
            self.assertEqual([x["status"] for x in result["results"]],["rejected","validated_not_staged"])
            self.assertEqual(result["results"][1]["variant"],"reliefrgb_1024")
            self.assertFalse((root/"review").exists())

if __name__=="__main__":unittest.main()
