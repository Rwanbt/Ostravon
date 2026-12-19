"""Download selected Poly Haven CC0 sources (2K) with provenance and hashes.

Heavy original source files stay under Assets-Ostravon/VS01/sources; they are
not copied into the Godot repository. Network failures are fatal, never skipped.
"""
from __future__ import annotations

import hashlib
import json
import sys
import time
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
GAMES_ROOT = REPO_ROOT.parent.parent
LIB_ROOT = GAMES_ROOT / "Assets-Ostravon" / "VS01"
ROOT = LIB_ROOT
SOURCES = ROOT / "sources" / "polyhaven"
MANIFEST_PATH = ROOT / "polyhaven_manifest.json"
UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"
API = "https://api.polyhaven.com"

REQUIRED_MODELS = ["fern_02", "rock_moss_set_01", "rock_face_02", "barrel_03"]
EXTRA_MODELS = [
    "fir_tree_01", "fir_sapling_medium", "tree_small_02", "pine_sapling_small",
    "moss_01", "dead_tree_trunk", "dead_tree_trunk_02", "dry_branches_medium_01",
    "rock_07", "rock_09", "boulder_01", "modular_industrial_pipes_01",
    "grass_medium_01", "shrub_01", "nettle_plant",
]
REQUIRED_TEXTURES = ["forest_leaves_02", "forest_leaves_04", "roots", "forest_floor",
                     "metal_plate_02", "rusty_painted_metal", "rusty_metal_03"]
EXTRA_TEXTURES = ["brown_mud_leaves_01", "forest_ground_05", "gravel_floor",
                  "concrete_floor_worn_001", "corrugated_iron", "metal_plate",
                  "mud_forest", "mossy_rock", "rocky_trail_02"]
HDRIS = ["misty_pines", "mossy_forest"]


def request(url: str, retries: int = 4) -> bytes:
    last_error: Exception | None = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "*/*"})
            with urllib.request.urlopen(req, timeout=90) as response:
                return response.read()
        except Exception as error:  # network boundary: retry then re-raise
            last_error = error
            time.sleep(1.5 * (attempt + 1))
    raise RuntimeError(f"download failed: {url}: {last_error}")


def get_json(url: str) -> dict:
    return json.loads(request(url).decode("utf-8"))


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def fetch_to(url: str, target: Path, expected_md5: str | None = None, expected_size: int | None = None) -> int:
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.exists() and target.stat().st_size > 0:
        return target.stat().st_size
    data = request(url)
    if expected_size is not None and len(data) != expected_size:
        raise RuntimeError(f"size mismatch for {url}: got {len(data)} expected {expected_size}")
    if expected_md5 is not None and hashlib.md5(data).hexdigest() != expected_md5:
        raise RuntimeError(f"md5 mismatch for {url}")
    temp = target.with_suffix(target.suffix + ".part")
    temp.write_bytes(data)
    temp.replace(target)
    return len(data)


def record(info: dict, asset_id: str, kind: str) -> dict:
    authors = info.get("authors") or []
    return {
        "id": asset_id,
        "kind": kind,
        "name": info.get("name", asset_id),
        "url": f"https://polyhaven.com/a/{asset_id}",
        "api": f"{API}/files/{asset_id}",
        "authors": authors,
        "license": "CC0 1.0 Universal (Public Domain Dedication)",
        "license_url": "https://polyhaven.com/license",
        "categories": info.get("categories", []),
        "tags": info.get("tags", []),
        "downloaded_at": time.strftime("%Y-%m-%d"),
        "files": [],
    }


def download_model(asset_id: str, info: dict, files: dict) -> dict:
    target_dir = SOURCES / "models" / asset_id
    variant = files["gltf"]["2k"]["gltf"]
    entry = record(info, asset_id, "model")
    url = variant["url"]
    main_name = url.rsplit("/", 1)[-1]
    fetch_to(url, target_dir / main_name, variant.get("md5"), variant.get("size"))
    for rel, meta in (variant.get("include") or {}).items():
        fetch_to(meta["url"], target_dir / rel, meta.get("md5"), meta.get("size"))
    entry["resolution"] = "2k"
    entry["format"] = "gltf"
    entry["entry_file"] = main_name
    entry["bytes"] = sum(p.stat().st_size for p in target_dir.rglob("*") if p.is_file())
    for path in sorted(p for p in target_dir.rglob("*") if p.is_file()):
        entry["files"].append({"path": path.relative_to(SOURCES).as_posix(), "bytes": path.stat().st_size, "sha256": sha256_file(path)})
    return entry


def download_texture(asset_id: str, info: dict, files: dict) -> dict:
    target_dir = SOURCES / "textures" / asset_id
    entry = record(info, asset_id, "texture")
    entry["resolution"] = "2k"
    maps: list[tuple[str, str, str]] = []
    if "arm" in files:
        maps.append(("arm", "arm", "arm"))
    else:
        for channel in ("AO", "Rough", "Metal"):
            if channel in files:
                maps.append((channel, channel.lower(), channel))
    for channel, short, key in [("Diffuse", "diffuse", "Diffuse"), ("nor_gl", "normal_gl", "nor_gl"),
                                ("Displacement", "displacement", "Displacement")]:
        if channel in files and "2k" in files[channel] and "jpg" in files[channel]["2k"]:
            maps.append((short, key, channel))
    for short, key, channel in maps:
        if "2k" not in files[channel] or "jpg" not in files[channel]["2k"]:
            continue
        meta = files[channel]["2k"]["jpg"]
        url = meta["url"]
        name = url.rsplit("/", 1)[-1]
        fetch_to(url, target_dir / name, meta.get("md5"), meta.get("size"))
        entry.setdefault("maps", {})[short] = {"file": name, "url": url, "bytes": meta.get("size"), "md5": meta.get("md5")}
    if not entry.get("maps"):
        raise RuntimeError(f"no 2k maps for texture {asset_id}")
    entry["bytes"] = sum(p.stat().st_size for p in target_dir.rglob("*") if p.is_file())
    for path in sorted(p for p in target_dir.rglob("*") if p.is_file()):
        entry["files"].append({"path": path.relative_to(SOURCES).as_posix(), "bytes": path.stat().st_size, "sha256": sha256_file(path)})
    return entry


def download_hdri(asset_id: str, info: dict, files: dict) -> dict:
    target_dir = SOURCES / "hdris" / asset_id
    entry = record(info, asset_id, "hdri")
    entry["resolution"] = "2k"
    meta = files["hdri"]["2k"]["hdr"]
    name = meta["url"].rsplit("/", 1)[-1]
    fetch_to(meta["url"], target_dir / name, meta.get("md5"), meta.get("size"))
    entry["entry_file"] = name
    entry["bytes"] = (target_dir / name).stat().st_size
    entry["files"].append({"path": (target_dir / name).relative_to(SOURCES).as_posix(), "bytes": entry["bytes"], "sha256": sha256_file(target_dir / name)})
    return entry


def main() -> int:
    ROOT.mkdir(parents=True, exist_ok=True)
    manifest = {"provider": "Poly Haven", "license": "CC0", "root": str(ROOT), "assets": [], "total_bytes": 0}
    if MANIFEST_PATH.exists():
        manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    existing = {entry["id"]: entry for entry in manifest["assets"]}
    plan = [("model", i) for i in REQUIRED_MODELS + EXTRA_MODELS] + \
           [("texture", i) for i in REQUIRED_TEXTURES + EXTRA_TEXTURES] + \
           [("hdri", i) for i in HDRIS]
    started = time.time()
    for index, (kind, asset_id) in enumerate(plan, 1):
        try:
            info = get_json(f"{API}/info/{asset_id}")
            files = get_json(f"{API}/files/{asset_id}")
            if kind == "model":
                entry = download_model(asset_id, info, files)
            elif kind == "texture":
                entry = download_texture(asset_id, info, files)
            else:
                entry = download_hdri(asset_id, info, files)
            entry["required"] = asset_id in (REQUIRED_MODELS + REQUIRED_TEXTURES)
            existing[asset_id] = entry
            print(f"[{index}/{len(plan)}] {kind:7} {asset_id:32} {entry['bytes']/1024**2:7.1f} MiB", flush=True)
        except Exception as error:
            print(f"[{index}/{len(plan)}] FAILED {kind} {asset_id}: {error}", flush=True)
            manifest["assets"] = [existing[k] for k in sorted(existing)]
            manifest["total_bytes"] = sum(e["bytes"] for e in manifest["assets"])
            MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
            return 1
        manifest["assets"] = [existing[k] for k in sorted(existing)]
        manifest["total_bytes"] = sum(e["bytes"] for e in manifest["assets"])
        MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"DONE assets={len(manifest['assets'])} total={manifest['total_bytes']/1024**3:.2f} GiB seconds={time.time()-started:.1f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
