"""Selection rules for the OMG extension loaded by omg/capture.py."""

import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent / "omg"))
import capture  # noqa: E402

# WHY an explicit module name: both runners are called capture.py, so a plain import would
# resolve to whichever directory came first on sys.path.
SPEC = importlib.util.spec_from_file_location(
    "nexus_capture", Path(__file__).resolve().parent / "nexus/capture.py")
nexus_capture = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(nexus_capture)


class LibrarySelectionTest(unittest.TestCase):
    def test_default_never_selects_the_instrumented_build(self):
        self.assertEqual(capture.select_library(False), capture.BASELINE_LIBRARY)

    def test_missing_instrumented_library_is_refused(self):
        with patch.object(capture, "INSTRUMENTED_LIBRARY", Path("/nonexistent/libomg_godot.so")):
            with self.assertRaises(SystemExit):
                capture.select_library(True)

    def test_mismatched_checksum_is_refused(self):
        with tempfile.TemporaryDirectory() as temporary:
            library = Path(temporary) / "libomg_godot.so"
            library.write_bytes(b"not the measured build")
            checksums = Path(temporary) / "checksums-instrumented.txt"
            checksums.write_text("0" * 64 + "  /somewhere/libomg_godot.so\n", encoding="utf-8")
            with (patch.object(capture, "INSTRUMENTED_LIBRARY", library),
                  patch.object(capture, "BASE", Path(temporary))):
                with self.assertRaises(SystemExit):
                    capture.select_library(True)

    def test_matching_checksum_is_accepted(self):
        digest = capture.hashlib.sha256(b"measured build").hexdigest()
        with tempfile.TemporaryDirectory() as temporary:
            library = Path(temporary) / "libomg_godot.so"
            library.write_bytes(b"measured build")
            (Path(temporary) / "checksums-instrumented.txt").write_text(
                f"{digest}  /work/target-instrumented/release/libomg_godot.so\n", encoding="utf-8")
            with (patch.object(capture, "INSTRUMENTED_LIBRARY", library),
                  patch.object(capture, "BASE", Path(temporary))):
                self.assertEqual(capture.select_library(True), library)


class ScriptContractTest(unittest.TestCase):
    """The load script parses 17 positional arguments and polls only when instrumented."""

    def test_load_script_argument_contract_and_feature_detection(self):
        script = (Path(__file__).resolve().parent / "omg/load.gd").read_text(encoding="utf-8")
        self.assertIn("if args.size() != 17:", script)
        self.assertIn('args[16] == "1"', script)
        self.assertIn('world.has_method("get_instrumentation_stats")', script)
        self.assertIn('world.call("reset_instrumentation")', script)
        # In run(): warmup, then the reset, then the measured phase that actually polls.
        run_start = script.index("func run() -> void:")
        measured = script.index("await phase(seconds * HZ, warmup * HZ, true)", run_start)
        self.assertLess(script.index("await phase(warmup * HZ, 0, false)", run_start),
                        script.index("begin_instrumentation()", run_start))
        self.assertLess(script.index('world.call("reset_instrumentation")'), measured)
        self.assertIn("instrument_requested = args[16] == \"1\"", script)


class DurationRangeTest(unittest.TestCase):
    """--long opens a separate 120..600 s range; the ordinary ranges are unchanged."""

    def test_nexus_ranges(self):
        self.assertIsNone(nexus_capture.validate_duration(2, 30, False))
        self.assertIsNone(nexus_capture.validate_duration(2, 120, False))
        self.assertIsNotNone(nexus_capture.validate_duration(2, 300, False))
        self.assertIsNone(nexus_capture.validate_duration(2, 300, True))
        self.assertIsNotNone(nexus_capture.validate_duration(2, 30, True))
        self.assertIsNotNone(nexus_capture.validate_duration(0, 300, True))

    def test_omg_ranges(self):
        self.assertIsNone(capture.validate_load_duration(2, 30, False))
        self.assertIsNone(capture.validate_load_duration(2, 60, False))
        self.assertIsNotNone(capture.validate_load_duration(2, 300, False))
        self.assertIsNone(capture.validate_load_duration(2, 300, True))
        self.assertIsNotNone(capture.validate_load_duration(2, 30, True))
        self.assertIsNotNone(capture.validate_load_duration(31, 300, True))


if __name__ == "__main__":
    unittest.main()
