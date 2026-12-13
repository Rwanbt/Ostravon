import tempfile
import unittest
from pathlib import Path
import zipfile
import numpy as np
from PIL import Image
from prepare_generated_plaster import prepare
from stage_generated_plaster import validate
from import_generated_plaster_zip import import_archive


class ZipTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.root = Path(cls.tmp.name)
        rng = np.random.default_rng(42)
        image = np.rint(rng.uniform(.4, .6, (1200, 1200, 3)) * 255).astype(np.uint8)
        Image.fromarray(image).save(cls.root / "source.png")
        cls.candidate = cls.root / "candidate"
        cls.manifest = prepare(cls.root / "source.png", cls.candidate, "synthetic fixture", "test only")

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def archive(self, name, extra=None):
        path = self.root / name
        with zipfile.ZipFile(path, "w") as z:
            for file in self.candidate.iterdir():
                z.write(file, "candidate/" + file.name)
            z.writestr("prepare_generated_plaster.py", "raise RuntimeError('must never execute')")
            if extra:
                z.writestr(extra, "invalid")
        return path

    def test_import_only_verified_candidate(self):
        path = self.archive("valid.zip")
        root = self.root / "review"
        dest = import_archive(path, root)
        self.assertEqual(validate(dest), self.manifest)
        self.assertFalse((root / "prepare_generated_plaster.py").exists())
        with self.assertRaises(ValueError):
            import_archive(path, root)

    def test_traversal_in_candidate_rejected(self):
        path = self.archive("unsafe.zip", "candidate/../escape")
        root = self.root / "reject"
        with self.assertRaises(ValueError):
            import_archive(path, root)
        self.assertFalse(root.exists())

    def test_missing_map_rejected(self):
        path = self.root / "incomplete.zip"
        with zipfile.ZipFile(path, "w") as z:
            z.write(self.candidate / "manifest.json", "candidate/manifest.json")
        with self.assertRaises((ValueError, FileNotFoundError)):
            import_archive(path, self.root / "missing")


if __name__ == "__main__":
    unittest.main()
