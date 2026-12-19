"""Offline checks for the local installer."""
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import install_visualization as setup


class InstallerTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.repo = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def test_empty_destinations(self):
        self.assertEqual(len(setup.check_destinations(self.repo)), 4)

    def test_preserve_unmanaged(self):
        target = self.repo / ".agents/skills/archify"
        target.mkdir(parents=True)
        note = target / "SKILL.md"
        note.write_text("custom")
        with self.assertRaises(RuntimeError):
            setup.check_destinations(self.repo)
        self.assertEqual(note.read_text(), "custom")

    def test_managed_install_is_idempotent(self):
        for agent in setup.AGENT_DIRS:
            for skill in setup.SKILLS:
                target = self.repo / agent / skill
                target.mkdir(parents=True)
                (target / setup.MARKER).write_text(json.dumps({
                    "commit": setup.ARCHIFY_COMMIT, "skill": skill
                }))
        self.assertEqual(setup.check_destinations(self.repo), [])

    def test_different_commit_refused(self):
        with patch.object(setup, "run", return_value="not-the-pinned-commit"):
            with self.assertRaises(RuntimeError):
                setup.verify_source(self.repo)

    def test_compatible_graphify_preserved(self):
        with patch.object(setup.shutil, "which", return_value="/local/graphify"), \
             patch.object(setup, "run", return_value=f"graphify {setup.GRAPHIFY_VERSION}"), \
             patch.object(setup.subprocess, "run") as process:
            self.assertEqual(setup.graphify_cli(), "/local/graphify")
            process.assert_not_called()


if __name__ == "__main__":
    unittest.main()
