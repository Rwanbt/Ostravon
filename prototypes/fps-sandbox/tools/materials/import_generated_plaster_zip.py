#!/usr/bin/env python3
"""Stage a generated plaster ZIP without extracting arbitrary files or executing bundled code."""
import argparse
from pathlib import Path
import shutil
import stat
import tempfile
import zipfile

from stage_generated_plaster import REQUIRED, SOURCE_NAMES, SOURCE_ROOT, validate, stage

MAX_MEMBER = 64 * 1024 * 1024
MAX_TOTAL = 96 * 1024 * 1024


def import_archive(archive, destination_root=SOURCE_ROOT):
    archive = Path(archive)
    if not archive.is_file() or archive.stat().st_size > MAX_TOTAL:
        raise ValueError("Invalid archive or size exceeds limit")
    with zipfile.ZipFile(archive) as z, tempfile.TemporaryDirectory() as tmp:
        entries = z.infolist()
        if len(entries) > 24 or len({i.filename for i in entries}) != len(entries):
            raise ValueError("Unexpected or duplicate archive entries")
        prefix = "candidate/"
        allowed = REQUIRED | SOURCE_NAMES | {"manifest.json"}
        maps = {}
        for member in entries:
            if not member.filename.startswith(prefix):
                # The accompanying docs/scripts are deliberately not extracted.
                continue
            name = member.filename[len(prefix):]
            if name == "" and member.is_dir():
                continue
            if name not in allowed or member.is_dir() or stat.S_ISLNK(member.external_attr >> 16):
                raise ValueError("Unexpected candidate member")
            if member.file_size <= 0 or member.file_size > MAX_MEMBER:
                raise ValueError("Candidate member exceeds size limit")
            maps[name] = member
        if sum(i.file_size for i in maps.values()) > MAX_TOTAL:
            raise ValueError("Uncompressed candidate exceeds size limit")
        folder = Path(tmp) / "candidate"
        folder.mkdir()
        for name, member in maps.items():
            with z.open(member) as src, (folder / name).open("xb") as dst:
                shutil.copyfileobj(src, dst, length=1024 * 1024)
        manifest = validate(folder)
        if manifest.get("provisional_seam_gate") is not True:
            raise ValueError("Candidate did not report passing the provisional gate")
        destination = Path(destination_root) / ("generated_" + manifest["source_sha256"][:12])
        stage(folder, destination)
        return destination


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    args = parser.parse_args()
    print("Staged for review:", import_archive(args.archive))
