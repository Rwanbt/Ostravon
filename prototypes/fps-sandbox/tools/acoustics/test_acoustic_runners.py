"""Failure-path tests for the reusable acoustic capture and load runners."""

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import acoustic_campaign
import benchmark_run


class AcousticCampaignRunnerTest(unittest.TestCase):
    def test_existing_pcm_reanalysis_never_replaces_source(self):
        cases = (("field", 0, 3, 0, {}),)
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            old_capture = root / "old" / "field"
            old_capture.mkdir(parents=True)
            (old_capture / "metadata.json").write_bytes(b'{"original": true}')
            output = root / "new"
            with (patch.object(acoustic_campaign, "CASES", cases),
                  patch.object(acoustic_campaign, "analyze", return_value={
                      "analysis_valid": True, "signal_valid": True, "peak": 0.1}),
                  patch.object(sys, "argv", ["acoustic_campaign.py", "--out", str(output),
                                             "--reanalyze-existing", str(root / "old")])):
                acoustic_campaign.main()
            self.assertEqual((old_capture / "metadata.json").read_bytes(), b'{"original": true}')
            self.assertTrue((output / "field.metrics.json").is_file())
            self.assertFalse((output / "field").exists())

    def test_failed_case_does_not_discard_successful_cases(self):
        cases = (("good", 0, 3, 0, {}), ("bad", 0, 3, 0, {}), ("after", 0, 3, 0, {}))

        def capture(_, output, case):
            target = output / case[0]
            target.mkdir()
            if case[0] == "bad":
                raise subprocess.CalledProcessError(1, "fake-godot")
            (target / "metadata.json").write_text("{}", encoding="utf-8")
            return target

        with tempfile.TemporaryDirectory() as temporary:
            output = Path(temporary) / "campaign"
            with (patch.object(acoustic_campaign, "CASES", cases),
                  patch.object(acoustic_campaign, "reference_capture", side_effect=capture),
                  patch.object(acoustic_campaign, "analyze", side_effect=lambda _: {
                      "analysis_valid": True, "signal_valid": True, "peak": 0.1}),
                  patch.object(sys, "argv", ["acoustic_campaign.py", "--out", str(output)])):
                with self.assertRaises(SystemExit) as result:
                    acoustic_campaign.main()
            self.assertEqual(result.exception.code, 2)
            results = json.loads((output / "campaign.json").read_text(encoding="utf-8"))["cases"]
            self.assertEqual([item["case_id"] for item in results], ["good", "bad", "after"])
            self.assertEqual([item["analysis_valid"] for item in results], [True, False, True])
            self.assertEqual(results[1]["reason"], "capture_or_replay_failed")
            self.assertTrue((output / "bad.metrics.json").is_file())
            self.assertTrue((output / "after.metrics.json").is_file())

    def test_replay_rejects_changed_stimulus_and_missing_settings(self):
        metadata = {"backend": "gdscript_a3_reference", "fixtures": [], "source_m": [1, 2, 3],
                    "listener_m": [0, 0, 0], "listener_forward": [0, 0, -1],
                    "listener_up": [0, 1, 0], "sample_rate_hz": 44100,
                    "stimulus_format": "s16le_mono", "stimulus_frames": 4,
                    "stimulus_offset_frames": 2, "stimulus_amplitude_s16": 4096,
                    "requested_capture_seconds": 3, "capture_bus": "Effects"}
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            reference, native = root / "reference", root / "native"
            reference.mkdir()
            native.mkdir()
            (reference / "metadata.json").write_text(json.dumps(metadata), encoding="utf-8")
            native_meta = {**metadata, "backend": "nexus", "backend_settings": {"gain": 1}}
            (native / "metadata.json").write_text(json.dumps(native_meta), encoding="utf-8")
            (reference / "stimulus.s16le").write_bytes(b"1234")
            (native / "stimulus.s16le").write_bytes(b"1235")
            with self.assertRaisesRegex(ValueError, "stimulus differs"):
                acoustic_campaign.verify_replay(reference, native)
            (native / "stimulus.s16le").write_bytes(b"1234")
            acoustic_campaign.verify_replay(reference, native)
            native_meta.pop("backend_settings")
            (native / "metadata.json").write_text(json.dumps(native_meta), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "backend settings"):
                acoustic_campaign.verify_replay(reference, native)


class LoadRunnerTest(unittest.TestCase):
    def test_gnu_time_requires_finite_exact_record(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "process.time"
            self.assertFalse(benchmark_run.read_process_time(path)["valid"])
            for value in ("", "0.1 0.2 0.3", "nan 0.1 0.2 200",
                          "0.1 0.2 0.3 nonsense", "-1 0.2 0.3 100"):
                path.write_text(value, encoding="utf-8")
                self.assertFalse(benchmark_run.read_process_time(path)["valid"], value)
            path.write_text("1,25 0,6 0,2 2048\n", encoding="utf-8")
            result = benchmark_run.read_process_time(path)
            self.assertTrue(result["valid"])
            self.assertEqual(result["peak_rss_bytes"], 2048 * 1024)
            self.assertEqual(result["wall_seconds"], 1.25)

    def test_malformed_engine_report_is_preserved(self):
        def broken_run(command, log, timeout, home):
            target = Path(next(item.split("=", 1)[1] for item in command if item.startswith("--out=")))
            (target / "report.json").write_text("{malformed", encoding="utf-8")

        with tempfile.TemporaryDirectory() as temporary:
            output = Path(temporary)
            with (patch.object(benchmark_run, "run_command", side_effect=broken_run),
                  patch.object(benchmark_run.shutil, "which", return_value=None)):
                result = benchmark_run.run_load("godot", output, 8, "staggered", 6, 1, 3)
            self.assertFalse(result["valid"])
            self.assertEqual((output / "staggered-8/report.invalid-original.json").read_text(), "{malformed")
            self.assertEqual(json.loads((output / "staggered-8/report.json").read_text()), result)

    def test_engine_timeout_invalidates_even_a_written_report(self):
        def timed_out(command, log, timeout, home):
            target = Path(next(item.split("=", 1)[1] for item in command if item.startswith("--out=")))
            (target / "report.json").write_text('{"valid": true}', encoding="utf-8")
            raise subprocess.TimeoutExpired("godot", timeout)

        with tempfile.TemporaryDirectory() as temporary:
            with (patch.object(benchmark_run, "run_command", side_effect=timed_out),
                  patch.object(benchmark_run.shutil, "which", return_value=None)):
                result = benchmark_run.run_load("godot", Path(temporary), 8, "burst", 6, 1, 3)
            self.assertFalse(result["valid"])
            self.assertIn("runner_failure", result)


if __name__ == "__main__":
    unittest.main()
