"""Synthetic raster tests for the artistic refinement, not visual qualification."""
import unittest

import numpy as np

from refine_rgb_environment import (
    POLICIES, METRIC_PROFILES, LUMA, refine, linear, srgb,
    wrap_blur, quantize, normal_from_height,
)


def fixture(size=256):
    y,x = np.indices((size,size),dtype=np.float32)
    broad = .08*np.sin(2*np.pi*x/size)
    fine = .025*np.sin(2*np.pi*x/8)*np.cos(2*np.pi*y/8)
    rgb = np.broadcast_to((.25+broad+fine)[:,:,None],(size,size,3)).copy()
    height = quantize(.5+fine*4,16)
    orm = np.full((size,size,3),200,dtype=np.uint8)
    orm[:,:,2] = 0
    return {"albedo.png":quantize(srgb(rgb)),"height16.png":height,
            "depth.png":quantize(1-height.astype(np.float32)/65535),
            "normal.png":quantize(normal_from_height(height.astype(np.float32)/65535,3.,.008)*.5+.5),
            "orm.png":orm}


def luminance(maps):
    return linear(maps["albedo.png"].astype(np.float32)/255) @ LUMA


class RefinementTests(unittest.TestCase):
    def test_all_policies_deterministic_and_nonmutating(self):
        maps = fixture()
        original = {k:v.copy() for k,v in maps.items()}
        for mid,policy in POLICIES.items():
            with self.subTest(mid=mid):
                result = refine(mid,maps)
                repeat = refine(mid,maps)
                self.assertEqual(set(result),set(maps))
                for name in maps:
                    self.assertTrue(np.array_equal(maps[name],original[name]))
                    self.assertTrue(np.array_equal(result[name],repeat[name]))
                    self.assertEqual(result[name].dtype,maps[name].dtype)
                    self.assertFalse(np.shares_memory(result[name],maps[name]))
                self.assertTrue(np.array_equal(result["orm.png"],maps["orm.png"]))
                if policy.height_scale==1:
                    for name in ("height16.png","normal.png","depth.png"):
                        self.assertTrue(np.array_equal(result[name],maps[name]))
                else:
                    h = result["height16.png"].astype(np.float32)/65535
                    tile,relief = METRIC_PROFILES[mid]
                    self.assertTrue(np.array_equal(result["normal.png"],
                        quantize(normal_from_height(h,tile,relief)*.5+.5)))
                    self.assertTrue(np.array_equal(result["depth.png"],quantize(1-h)))
                    self.assertLess(h.std(),maps["height16.png"].astype(np.float32).std()/65535)

    def test_terrain_reduces_banding_retains_grain(self):
        maps = fixture()
        before = luminance(maps)
        broad_before = wrap_blur(before,16)
        grain_before = (before-wrap_blur(before,3)).std()
        for mid in ("soil_dry","sand_dry","rock_natural","grass_ground","leather"):
            after = luminance(refine(mid,maps))
            self.assertLess(wrap_blur(after,16).std(),broad_before.std())
            grain_ratio = (after-wrap_blur(after,3)).std()/grain_before
            self.assertGreater(grain_ratio,.85)
            self.assertLess(grain_ratio,1.15)

    def test_asphalt_dark_outline_lift_and_relief_damping(self):
        maps = fixture()
        maps["albedo.png"][:] = 100
        maps["albedo.png"][:,::16] = 55
        result = refine("asphalt_road",maps)
        self.assertGreater(result["albedo.png"][:,::16].mean(),55)
        self.assertLess(result["albedo.png"][:,::16].mean(),95)
        self.assertLess(abs(result["albedo.png"][:,1::16].mean()-100),3)

    def test_rust_desaturation_preserves_metal_mask_and_unoxidized_color(self):
        maps = fixture()
        maps["albedo.png"][:] = (180,75,35)
        maps["orm.png"][:,:128,2] = 255
        result = refine("steel_corroded",maps)
        self.assertTrue(np.array_equal(result["orm.png"],maps["orm.png"]))
        self.assertTrue(np.array_equal(result["albedo.png"][:,:128],maps["albedo.png"][:,:128]))
        self.assertLess(np.ptp(result["albedo.png"][:,128:].astype(float),axis=2).mean(),145)

    def test_periodic_translation_equivariance(self):
        maps = fixture()
        shifted = {k:np.roll(v,(37,59),axis=(0,1)) for k,v in maps.items()}
        for mid in ("asphalt_road","soil_dry","steel_corroded"):
            result = refine(mid,maps)
            rotated = refine(mid,shifted)
            for name in result:
                delta = np.roll(result[name],(37,59),axis=(0,1)).astype(int)-rotated[name].astype(int)
                self.assertLessEqual(np.abs(delta).max(),1)

    def test_reject_invalid_contract(self):
        maps = fixture()
        with self.assertRaises(ValueError):
            refine("unknown",maps)
        maps["height16.png"] = maps["height16.png"].astype(np.uint8)
        with self.assertRaises(ValueError):
            refine("soil_dry",maps)


if __name__=="__main__":
    unittest.main()
