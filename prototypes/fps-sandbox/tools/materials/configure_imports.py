#!/usr/bin/env python3
"""Configure or verify Godot import sidecars without replacing resource UIDs."""
import argparse
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2] / "assets/materials/library"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    count = 0
    catalog = json.loads((ROOT.parent / "catalog.json").read_text())
    reference_catalog = json.loads(Path(__file__).with_name("reference_catalog.json").read_text())
    reference_root = ROOT.parent / "references"
    expected = {reference_root / entry["id"] / (name + ".import")
                for entry in reference_catalog["materials"]
                for name in ("albedo.jpg", "normal.png", "orm.png")}
    expected |= {ROOT / entry["id"] / (name + ".import")
                for entry in catalog["materials"] if entry["visual_kind"] == "original"
                for name in ("albedo.png", "normal.png", "orm.png", "depth.png")}
    actual = set(ROOT.glob("*/*.import")) | set(reference_root.glob("*/*.import"))
    if expected != actual:
        raise ValueError(f"Import sidecar mismatch: missing={expected - actual}, extra={actual - expected}")
    for path in sorted(actual):
        normal = path.name == "normal.png.import"
        depth = path.name == "depth.png.import"
        values = {
            "compress/mode": "0" if depth else "2",
            "compress/high_quality": "false" if normal else "true",
            "compress/normal_map": "1" if normal else "2",
            "compress/channel_pack": "0",
            "mipmaps/generate": "true",
            "detect_3d/compress_to": "0",
            "process/normal_map_invert_y": "false",
            "process/fix_alpha_border": "false",
        }
        original = path.read_text()
        updated = original
        for key, value in values.items():
            updated, matches = re.subn(r"^" + re.escape(key) + r"=.*$", key + "=" + value,
                                       updated, flags=re.MULTILINE)
            if matches != 1:
                raise ValueError(f"{path}: expected exactly one {key}")
        if original != updated:
            if not args.apply:
                raise ValueError(f"{path}: import policy drift")
            path.write_text(updated)
        count += 1
    if not count:
        raise ValueError("No import sidecars; import the project first")
    print(f"PASS {count} import sidecars")


if __name__ == "__main__":
    main()
