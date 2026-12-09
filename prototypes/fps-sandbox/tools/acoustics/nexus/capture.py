#!/usr/bin/env python3
"""Replay A3.8 snapshots through the patched Nexus project in an isolated sandbox."""

import argparse
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
BASE = ROOT / "build/audio-native-qualification/nexus"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--godot", required=True, type=Path, help="Absolute native Godot executable")
    args = parser.parse_args()
    reference, output = args.reference.resolve(), args.out.resolve()
    if not output.is_dir() or any(output.iterdir()):
        parser.error("Output must be an existing empty directory")
    prepared = BASE / "project-src-api44"
    if not (prepared / "project.godot").is_file():
        parser.error("Prepare the patched isolated Nexus project as described in README.md")
    with tempfile.TemporaryDirectory(prefix="replay-", dir=BASE) as folder:
        project = Path(folder)
        shutil.copytree(prepared, project, dirs_exist_ok=True)
        shutil.copy2(Path(__file__).with_name("nexus_probe.gd"), project)
        command = ["bwrap", "--unshare-all", "--die-with-parent", "--ro-bind", "/usr", "/usr",
                   "--symlink", "usr/lib", "/lib", "--symlink", "usr/lib64", "/lib64", "--symlink", "usr/bin", "/bin",
                   "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp",
                   "--ro-bind", str(args.godot.resolve()), "/godot", "--bind", str(project), "/project",
                   "--ro-bind", str(reference), "/reference", "--bind", str(output), "/output",
                   "--clearenv", "--setenv", "HOME", "/tmp", "--setenv", "PATH", "/usr/bin",
                   "--chdir", "/project", "/godot", "--headless", "--audio-driver", "Dummy", "--max-fps", "60",
                   "--path", "/project", "-s", "res://nexus_probe.gd", "--", "--out=/output", "--reference=/reference",
                   "--mode=nexus", "--direction=left", "--geometry=none", "--check-virtual=true"]
        subprocess.run(command, check=True, timeout=100, env={"PATH": os.defpath})


if __name__ == "__main__":
    main()
