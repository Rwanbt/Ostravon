import tempfile
import unittest
from pathlib import Path
import json
import numpy as np
from PIL import Image
from prepare_generated_plaster import prepare, sha
from stage_generated_plaster import validate, stage


class StageTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.root = Path(cls.tmp.name)
        rng = np.random.default_rng(42)
        image = np.rint(rng.uniform(.4,.6,(1200,1200,3))*255).astype(np.uint8)
        cls.src = cls.root / "source.png"
        Image.fromarray(image).save(cls.src)
        cls.candidate = cls.root / "candidate"
        prepare(cls.src,cls.candidate,"synthetic test","test only")

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_validate_and_stage(self):
        m = validate(self.candidate)
        self.assertEqual(m["source_sha256"],sha(self.src))
        dest=self.root/"stage"
        stage(self.candidate,dest)
        self.assertEqual(validate(dest),m)
        with self.assertRaises(ValueError):
            stage(self.candidate,dest)

    def test_tamper_detected(self):
        import shutil
        dest=self.root/"tamper"
        shutil.copytree(self.candidate,dest)
        path=dest/"normal.png"
        path.write_bytes((dest/"orm.png").read_bytes())
        with self.assertRaises(ValueError):
            validate(dest)
        # Even if the untrusted manifest's hash is rewritten, map coherence is checked.
        m=json.loads((dest/"manifest.json").read_text())
        m["files"]["normal.png"]=sha(path)
        (dest/"manifest.json").write_text(json.dumps(m))
        with self.assertRaises(ValueError):
            validate(dest)

    def test_extra_file_rejected(self):
        import shutil
        dest=self.root/"extra"
        shutil.copytree(self.candidate,dest)
        (dest/"extra.txt").write_text("extra")
        with self.assertRaises(ValueError):
            validate(dest)


if __name__=="__main__":
    unittest.main()
