#!/usr/bin/env python3
"""Reference-only CC0 acquisition; never writes production masters."""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path
import tempfile
import urllib.request

ROOT = Path(__file__).resolve().parents[2]
CATALOG = Path(__file__).with_name("reference_catalog.json")
LIBRARY = ROOT / "assets/materials/references"
LOCK = Path(__file__).with_name("sources.json")
AGENT = "Ostravon-Material-Tools/1.0 (github.com/Rwanbt/Ostravon)"
MAPS = {"albedo.jpg": ("Diffuse", "jpg"), "normal.png": ("nor_gl", "png"),
        "orm.png": ("arm", "png")}
LICENSE_URL = "https://polyhaven.com/license"
RESOLUTION = "1k"


def request(url):
    if not url.startswith(("https://api.polyhaven.com/", "https://dl.polyhaven.org/")):
        raise ValueError(f"Untrusted source URL: {url}")
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": AGENT}), timeout=45) as reply:
        return reply.read()


def digest(payload, algorithm):
    return hashlib.new(algorithm, payload).hexdigest()


def write_atomic(path, payload):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temporary = Path(handle.name)
        handle.write(payload)
    try:
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


def resolve(entry):
    source = entry["source"]
    files = json.loads(request(f"https://api.polyhaven.com/files/{source}"))
    result = {"source": source, "license": "CC0-1.0", "license_url": LICENSE_URL,
              "asset_url": f"https://polyhaven.com/a/{source}", "resolution": 1024, "maps": {}}
    for name, (key, extension) in MAPS.items():
        metadata = files[key][RESOLUTION][extension]
        result["maps"][name] = {field: metadata[field] for field in ("url", "md5", "size")}
    return result


def ensure_maps(entry, provenance, download):
    if provenance["source"] != entry["source"] or provenance["license"] != "CC0-1.0":
        raise ValueError(f"Provenance mismatch: {entry['id']}")
    directory = LIBRARY / entry["id"]
    for name in MAPS:
        metadata = provenance["maps"][name]
        path = directory / name
        if not path.exists():
            if not download:
                raise ValueError(f"Missing map: {path}")
            payload = request(metadata["url"])
        else:
            payload = path.read_bytes()
        if len(payload) != metadata["size"] or digest(payload, "md5") != metadata["md5"]:
            raise ValueError(f"Source size/hash mismatch: {path}")
        sha = digest(payload, "sha256")
        if "sha256" in metadata and metadata["sha256"] != sha:
            raise ValueError(f"SHA256 mismatch: {path}")
        if not download and "sha256" not in metadata:
            raise ValueError(f"Missing pinned SHA256: {path}")
        metadata["sha256"] = sha
        if not path.exists():
            write_atomic(path, payload)


def texture_resource(entry):
    base = f"res://assets/materials/references/{entry['id']}"
    scale = 1.0 / entry["tile_meters"]
    return f'''[gd_resource type="ORMMaterial3D" load_steps=4 format=3]

[ext_resource type="Texture2D" path="{base}/albedo.jpg" id="1"]
[ext_resource type="Texture2D" path="{base}/normal.png" id="2"]
[ext_resource type="Texture2D" path="{base}/orm.png" id="3"]

[resource]
resource_name = "{entry['id']}"
albedo_texture = ExtResource("1")
orm_texture = ExtResource("3")
roughness = 1.0
metallic = 1.0
ao_enabled = true
normal_enabled = true
normal_texture = ExtResource("2")
uv1_scale = Vector3({scale:.8f}, {scale:.8f}, {scale:.8f})
uv1_triplanar = true
uv1_world_triplanar = true
'''


NATIVE = {
    "polymer": "albedo_color = Color(0.13, 0.16, 0.18, 1)\nroughness = 0.62\nmetallic = 0.0",
    "glass": "transparency = 1\nalbedo_color = Color(0.68, 0.83, 0.87, 0.23)\nroughness = 0.12\nmetallic = 0.0",
    "emissive": "albedo_color = Color(0.025, 0.04, 0.045, 1)\nroughness = 0.5\nemission_enabled = true\nemission = Color(0.12, 0.5, 0.65, 1)\nemission_energy_multiplier = 1.5"
}


def native_resource(entry):
    return f'''[gd_resource type="StandardMaterial3D" format=3]

[resource]
resource_name = "{entry['id']}"
{NATIVE[entry["native"]]}
'''


def process(entry, sources, download):
    key = entry["id"]
    if "source" in entry:
        if key not in sources:
            if not download:
                raise ValueError(f"Missing source lock: {key}")
            sources[key] = resolve(entry)
        ensure_maps(entry, sources[key], download)
        resource = texture_resource(entry)
    else:
        resource = native_resource(entry)
    path = LIBRARY / key / "material.tres"
    if download:
        write_atomic(path, resource.encode())
    elif path.read_text(encoding="utf-8") != resource:
        raise ValueError(f"Generated resource drift: {key}")
    print(f"PASS {key}", flush=True)


def validate_entry(entry):
    pattern = r"^[a-z][a-z0-9_]*$"
    if not isinstance(entry, dict) or not re.fullmatch(pattern, entry.get("id", "")):
        raise ValueError("Invalid material ID")
    scale = entry.get("tile_meters")
    if type(scale) not in (int, float) or not math.isfinite(scale) or not 0.01 <= scale <= 100:
        raise ValueError(f"Invalid tile scale: {entry['id']}")
    if ("source" in entry) == ("native" in entry):
        raise ValueError(f"Exactly one source or native is required: {entry['id']}")
    if "source" in entry and not re.fullmatch(pattern, entry["source"]):
        raise ValueError(f"Invalid source ID: {entry['id']}")
    if "native" in entry and entry["native"] not in NATIVE:
        raise ValueError(f"Invalid native kind: {entry['id']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fetch", action="store_true", help="Acquire missing pinned sources; never overwrite existing maps")
    parser.add_argument("--ids", nargs="+", help="Restrict pilot to explicit material IDs")
    args = parser.parse_args()
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    lock = json.loads(LOCK.read_text()) if LOCK.exists() else {"schema_version": 1, "sources": {}}
    if catalog["schema_version"] != 1 or lock["schema_version"] != 1:
        raise ValueError("Unsupported schema")
    entries = catalog["materials"]
    for entry in entries:
        validate_entry(entry)
    ids = {e["id"] for e in entries}
    if len(ids) != len(entries) or (args.ids and not set(args.ids) <= ids):
        raise ValueError("Duplicate or unknown material ID")
    for entry in entries:
        if args.ids and entry["id"] not in args.ids:
            continue
        process(entry, lock["sources"], args.fetch)
        if args.fetch:
            write_atomic(LOCK, (json.dumps(lock, indent=2, sort_keys=True) + "\n").encode())
    if not args.ids and set(lock["sources"]) != {e["id"] for e in entries if "source" in e}:
        raise ValueError("Unexpected source entries")


if __name__ == "__main__":
    main()
