"""Focused isolated game review tests without engine or export."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import prepare_game_runtime_review as g


class GameReviewTests(unittest.TestCase):
    def test_allowlist(self):
        for name in ("project.godot","labs/arena_lab/arena_lab.gd",
                     "assets/characters/human/hair/hair_roots.bin",
                     "assets/materials/library/brick_red/material.tres"):
            self.assertTrue(g.allowed(name),name)
        for name in ("docs/private.json","tests/example.gd","tools/tool.py",
                     "assets/materials/source/brick_red/original.png",
                     "assets/materials/references/a.png","assets/model.safetensors",
                     "assets/private/credentials.json","assets/secret.json","assets/other.bin"):
            self.assertFalse(g.allowed(name),name)
        with self.assertRaises(ValueError):
            g.relative("assets/../escape")

    def test_config_and_presets(self):
        cfg='[application]\nconfig/name="Game"\nrun/main_scene="res://main.tscn"\nconfig/features=PackedStringArray("4.7", "Forward Plus")\n[rendering]\n'
        for target in ("linux","android"):
            result=g.config_text(cfg,target)
            self.assertIn('run/main_scene="res://runtime_game_probe.tscn"',result)
            self.assertIn("config/use_custom_user_dir=true",result)
            self.assertIn('custom_features="material_runtime_review"',g.preset_text(target))
            self.assertIn("runtime_manifest.json",g.preset_text(target))
            self.assertNotIn("keystore",g.preset_text(target))
        self.assertIn('renderer/rendering_method="mobile"',g.config_text(cfg,"android"))
        self.assertIn('package/unique_name="org.ostravon.materialgameplayreview"',g.preset_text("android"))

    def test_invalid_manifest_and_existing_destination(self):
        with tempfile.TemporaryDirectory() as tmp:
            project=Path(tmp)
            base=project/".godot/material-compressed-review"
            base.mkdir(parents=True)
            source=base/"source"
            source.mkdir()
            (source/g.MANIFEST).write_text("{}")
            with self.assertRaisesRegex(ValueError,"manifest SHA mismatch"):
                g.library_inventory(source)
            dest=base/"existing"
            dest.mkdir()
            marker=dest/"keep"
            marker.write_text("unchanged")
            with self.assertRaises(ValueError):
                g.prepare(source,dest,project=project)
            self.assertEqual(marker.read_text(),"unchanged")

    def test_copy_hash_and_sidecar_params(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)
            src=p/"source"
            src.write_bytes(b"fixture")
            self.assertEqual(g._copy(src,p/"copy"),g.sha(src))
            with self.assertRaises(FileExistsError):
                g._copy(src,p/"copy")
            with self.assertRaises(ValueError):
                g._copy(src,p/"bad","0"*64)
            text,_=g.sidecar("textures/test/albedo.png",False)
            self.assertEqual(g._sidecar_params(text)["compress/mode"],"2")


if __name__=="__main__":
    unittest.main()
