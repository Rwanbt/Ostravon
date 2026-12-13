#!/usr/bin/env python3
"""Verify a generated candidate and stage it for review, never promote it."""
import argparse
import json
from pathlib import Path
import shutil
import tempfile
import numpy as np
from PIL import Image
from prepare_generated_plaster import sha, seam_metrics, normal_from_height, quantize

ROOT = Path(__file__).resolve().parents[2]
SOURCE_ROOT = ROOT / "assets/materials/source/candidates/plaster_aged"
REQUIRED = {"albedo.png", "normal.png", "orm.png", "height16.png", "depth.png"}
SOURCE_NAMES = {"original.png", "original.jpg", "original.jpeg", "original.webp"}


def validate(folder):
    folder = Path(folder)
    if not folder.is_dir() or (folder / "manifest.json").is_symlink():
        raise ValueError("Invalid candidate folder")
    manifest = json.loads((folder / "manifest.json").read_text())
    if (manifest.get("schema_version"), manifest.get("id"), manifest.get("status"),
            manifest.get("pattern")) != (1, "plaster_aged", "candidate", "organic"):
        raise ValueError("Invalid candidate identity")
    if manifest.get("recipe_sha256") != sha(Path(__file__).with_name("prepare_generated_plaster.py")):
        raise ValueError("Unknown preparation recipe; preserve its exact code for review")
    if manifest.get("tile_meters") != [2., 2.] or manifest.get("relief_m") != .004:
        raise ValueError("Metric contract mismatch")
    if any(not isinstance(manifest.get(k), str) or not manifest[k].strip()
           for k in ("origin_declared", "rights_declared")):
        raise ValueError("Missing declared provenance")
    if manifest.get("runtime_size") != [1024, 1024]:
        raise ValueError("Expected 1K runtime candidate")
    files = manifest.get("files")
    if not isinstance(files, dict) or not REQUIRED <= set(files):
        raise ValueError("Incomplete map set")
    original_names = set(files) - REQUIRED
    if len(original_names) != 1 or not original_names <= SOURCE_NAMES:
        raise ValueError("Unexpected candidate files")
    if {p.name for p in folder.iterdir()} != set(files) | {"manifest.json"}:
        raise ValueError("Unexpected folder contents")
    for name, digest in files.items():
        path = folder / name
        if not path.is_file() or path.is_symlink() or path.stat().st_size > 64 * 1024 * 1024 or sha(path) != digest:
            raise ValueError("Invalid file or hash: " + name)
    original = next(iter(original_names))
    if files[original] != manifest.get("source_sha256"):
        raise ValueError("Original hash mismatch")
    with Image.open(folder / original) as image:
        if image.mode != "RGB" or image.width != image.height or image.width > 4096 or list(image.size) != manifest.get("source_size"):
            raise ValueError("Invalid original image")
    arrays = {}
    for name in REQUIRED:
        with Image.open(folder / name) as image:
            if image.size != (1024, 1024):
                raise ValueError("Map size mismatch: " + name)
            if name == "height16.png":
                if image.mode not in ("I;16", "I"):
                    raise ValueError("Height must be 16-bit")
            elif image.mode != ("L" if name == "depth.png" else "RGB"):
                raise ValueError("Map mode mismatch: " + name)
            arrays[name] = np.asarray(image).copy()
    h = arrays["height16.png"].astype(np.float32) / 65535
    if h.min() < 0 or h.max() > 1:
        raise ValueError("Height range invalid")
    if not np.array_equal(arrays["normal.png"], quantize(normal_from_height(h, 2., .004) * .5 + .5)):
        raise ValueError("Normal does not match preserved height")
    if not np.array_equal(arrays["depth.png"], quantize(1-h)):
        raise ValueError("Depth polarity mismatch")
    orm = arrays["orm.png"]
    if orm[:,:,2].any() or orm[:,:,1].min() < 178 or orm[:,:,0].min() < 229:
        raise ValueError("Plaster ORM outside intended bounds")
    for name, value in arrays.items():
        metrics = seam_metrics(value.astype(np.float32) / (65535 if name == "height16.png" else 255))
        for axis, m in metrics.items():
            for ratio, edge in (("ratio", "edge_p95"), ("gradient_ratio", "gradient_edge_p95")):
                if (m[ratio] is None and m[edge] != 0) or (m[ratio] is not None and m[ratio] > 1.5):
                    raise ValueError(f"Provisional seam gate failed: {name}/{axis}/{ratio}")
    return manifest


def stage(folder, destination):
    manifest = validate(folder)
    if destination.exists():
        raise ValueError("Candidate already exists; choose a new revision")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        target = Path(tmp) / "candidate"
        shutil.copytree(folder, target)
        validate(target)
        target.rename(destination)
    return manifest


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("candidate", type=Path)
    p.add_argument("--stage", action="store_true", help="Copy verified files into the ignored authoring area")
    args = p.parse_args()
    if args.stage:
        m = validate(args.candidate)
        dest = SOURCE_ROOT / ("generated_" + m["source_sha256"][:12])
        stage(args.candidate, dest)
        print("Staged for review:", dest)
    else:
        validate(args.candidate)
        print("Verified candidate; not promoted")
