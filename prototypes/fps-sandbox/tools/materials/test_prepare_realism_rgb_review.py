"""Focused CPU tests; synthetic pixels only for disposable test fixtures."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import numpy as np
from PIL import Image

import prepare_realism_rgb_review as r


def fixture():
    # Smooth broad pigment plus micro-scale periodic texture.
    axis=np.arange(1152,dtype=np.float32)/1024
    x,y=np.meshgrid(axis,axis)
    broad=.05*np.sin(2*np.pi*x)
    micro=.018*np.sin(2*np.pi*97*x)*np.cos(2*np.pi*83*y)
    lum=.45+broad+micro
    return r.quantize(np.stack((lum+.06,lum,lum-.04),axis=-1))


class RealismRGBTests(unittest.TestCase):
    def test_bandpass_rejects_broad_pigment(self):
        x=np.arange(1024)/1024
        low=np.tile(np.sin(2*np.pi*x),(1024,1))
        fine=np.tile(np.sin(2*np.pi*100*x),(1024,1))
        broad=r.bandpass(low,.4,.00035,.0025)
        grain=r.bandpass(fine,.4,.00035,.0025)
        self.assertLess(float(np.std(broad)),.002*float(np.std(grain)))

    def test_metric_maps(self):
        maps,stats=r.build_maps("clay_plain",fixture())
        self.assertEqual(maps["height16.png"].dtype,np.uint16)
        self.assertTrue(np.all(maps["orm.png"][...,2]==0))
        self.assertGreaterEqual(maps["orm.png"][...,0].min(),248)
        self.assertLessEqual(stats["height_peak_to_peak_m"],.0008*.441)
        self.assertLessEqual(stats["slope_max"],.751)
        h=maps["height16.png"].astype(np.float32)/65535
        expected=r.quantize(r.normal_from_height(h,[.4,.4],.0008)*.5+.5)
        np.testing.assert_array_equal(maps["normal.png"],expected)
        np.testing.assert_array_equal(maps["depth.png"],r.quantize(1-h))
        second,_=r.build_maps("clay_plain",fixture())
        for name in maps:
            np.testing.assert_array_equal(maps[name],second[name])

    def test_source_provenance_and_atomic_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            project=Path(tmp)
            (project/".godot").mkdir()
            source=project/"input"
            source.mkdir()
            png=source/"clay_plain.png"
            Image.fromarray(fixture()).save(png)
            meta=source/"clay_plain.json"
            info={"id":"clay_plain","size":[1152,1152],"source_sha256":r.sha(png),
                  "prompt_variant":"realism","review_status":"unreviewed","origin":"fixture"}
            meta.write_text(json.dumps(info))
            out=project/".godot/realism-rgb-review-test"
            with patch.object(r,"seam_gate",return_value=({},False)):
                with self.assertRaises(ValueError):
                    r.prepare(source,out,["clay_plain"],project=project)
            self.assertFalse(out.exists())
            self.assertEqual(r.sha(png),info["source_sha256"])
            info["source_sha256"]="0"*64
            meta.write_text(json.dumps(info))
            with self.assertRaises(ValueError):
                r.prepare(source,out,["clay_plain"],project=project)
            self.assertFalse(out.exists())

    def test_seam_gate_rejects_discontinuity(self):
        a=np.zeros((64,64),np.uint8)
        a[:,0]=255
        _,passed=r.seam_gate({"test":a})
        self.assertFalse(passed)


if __name__=="__main__":
    unittest.main()
