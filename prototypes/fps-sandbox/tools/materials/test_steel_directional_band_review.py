import unittest
import numpy as np
from steel_directional_band_review import axis_band, diagnose, refine, load_parent, MAPS


class SteelReviewTest(unittest.TestCase):
    def test_axis_period(self):
        u,v=np.meshgrid(np.arange(128)/128,np.arange(128)/128)
        a=.3+.05*np.sin(2*np.pi*3*u)+.02*np.cos(2*np.pi*2*v)+.02*np.sin(2*np.pi*32*v)
        x,y=axis_band(a)
        self.assertTrue(np.allclose(x,.05*np.sin(2*np.pi*3*u[0])))
        self.assertTrue(np.allclose(y,.02*np.cos(2*np.pi*2*v[:,0])))

    def test_actual_parent_modes(self):
        _,_,maps=load_parent()
        before={k:v.copy() for k,v in maps.items()}
        for mode in ("albedo","roughness","combined"):
            result,details=refine(maps,mode)
            self.assertTrue(np.array_equal(result["normal.png"],maps["normal.png"]))
            self.assertTrue(np.array_equal(result["orm.png"][:,:,[0,2]],maps["orm.png"][:,:,[0,2]]))
            self.assertEqual(np.array_equal(result["albedo.png"],maps["albedo.png"]),mode=="roughness")
            self.assertEqual(np.array_equal(result["orm.png"],maps["orm.png"]),mode=="albedo")
            for k in MAPS:
                self.assertTrue(np.array_equal(maps[k],before[k]))
                self.assertFalse(np.shares_memory(result[k],maps[k]))

    def test_invalid(self):
        with self.assertRaises(ValueError):
            diagnose({k:np.zeros((16,16,3),np.uint8) for k in MAPS})


if __name__=="__main__":
    unittest.main()
