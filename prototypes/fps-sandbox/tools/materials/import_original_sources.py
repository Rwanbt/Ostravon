#!/usr/bin/env python3
"""Import original RGB source bundles into isolated material review candidates.

No bundled scripts are executed, no external libraries are downloaded, and
the canonical production catalogue/library is never changed.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import stat
import tempfile
import zipfile

from PIL import Image
import prepare_generated_plaster as plaster
from stage_generated_plaster import validate as validate_plaster
from stage_generated_structured import RECIPES, validate as validate_structured
import structured_microdetail as micro
import prepare_native_structured as native
import prepare_relief_source as relief_rgb

ROOT = micro.ROOT
IDS = {"plaster_aged", *RECIPES}
MAX_IMAGE = 32 * 1024 * 1024
MAX_BUNDLE = 96 * 1024 * 1024


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_bundle(archive, temporary):
    """Validate all archive metadata and source bytes before preparation."""
    archive, temporary = Path(archive), Path(temporary)
    if not archive.is_file() or archive.stat().st_size > MAX_BUNDLE:
        raise ValueError("Invalid bundle size")
    with zipfile.ZipFile(archive) as z:
        items = z.infolist()
        names = {i.filename for i in items}
        if len(items) != len(names) or not 2 <= len(items) <= 5:
            raise ValueError("Unexpected or duplicate archive entries")
        for i in items:
            if i.is_dir() or stat.S_ISLNK(i.external_attr >> 16) or i.file_size <= 0 or i.file_size > MAX_IMAGE:
                raise ValueError("Invalid archive member")
        if "bundle.json" not in names or z.getinfo("bundle.json").file_size > 32768:
            raise ValueError("Missing or oversized manifest")
        if sum(i.file_size for i in items) > MAX_BUNDLE:
            raise ValueError("Uncompressed bundle too large")
        m = json.loads(z.read("bundle.json"))
        if not isinstance(m, dict) or m.get("schema_version") != 1 or m.get("kind") != "ostravon_original_rgb_sources":
            raise ValueError("Unknown bundle contract")
        entries = m.get("sources")
        if not isinstance(entries, list) or not 1 <= len(entries) <= len(IDS):
            raise ValueError("Invalid source list")
        expected = {"bundle.json"}
        seen = set()
        for e in entries:
            if not isinstance(e, dict):
                raise ValueError("Invalid source entry")
            mid = e.get("id")
            if not isinstance(mid, str) or mid not in IDS or mid in seen:
                raise ValueError("Unknown or duplicate material")
            seen.add(mid)
            path = "sources/" + mid + ".png"
            if e.get("path") != path or path not in names:
                raise ValueError("Unexpected source path")
            expected.add(path)
            if not isinstance(e.get("sha256"), str) or not re.fullmatch(r"[a-f0-9]{64}", e["sha256"]):
                raise ValueError("Invalid source digest")
            for key in ("origin", "rights"):
                if not isinstance(e.get(key), str) or not 0 < len(e[key].strip()) <= 1024:
                    raise ValueError("Missing or oversized provenance")
            if mid != "plaster_aged":
                extent = e.get("swatch_m")
                if isinstance(extent, bool) or not isinstance(extent, (float, int)) or not .4 <= extent <= 1.6:
                    raise ValueError("Invalid estimated metric extent")
        if expected != names:
            raise ValueError("Unknown bundle entries")
        result = []
        for e in entries:
            path = temporary / (e["id"] + ".png")
            with z.open(e["path"]) as src, path.open("xb") as dst:
                shutil.copyfileobj(src, dst, length=1024 * 1024)
            if digest(path) != e["sha256"]:
                raise ValueError("Source digest mismatch")
            with Image.open(path) as im:
                if im.format != "PNG" or im.mode != "RGB" or im.width != im.height or not 512 <= im.width <= 4096 or im.info.get("icc_profile"):
                    raise ValueError("Expected square untagged RGB PNG")
                if e["id"] == "plaster_aged" and not 1040 <= im.width <= 1365:
                    raise ValueError("Plaster requires existing 1K overscan contract")
                if e.get("source_size") != list(im.size):
                    raise ValueError("Declared source dimensions differ")
                im.verify()
            result.append((e, path))
        return result


def same_candidate(existing, candidate, validate):
    if existing.is_symlink() or not existing.is_dir():
        raise ValueError("Unsafe existing candidate path")
    a, b = validate(existing), validate(candidate)
    if a != b:
        raise ValueError("Existing revision has different bytes or provenance")
    return True


def import_bundle(archive, *, stage=False, root=ROOT, review_root=None, native_2k=False, relief_source=False):
    """Return per-revision validation results. Never overwrite a candidate."""
    root = Path(root)
    review = Path(review_root) if review_root is not None else root / "source/candidates"
    reports = []
    with tempfile.TemporaryDirectory() as work:
        work = Path(work)
        entries = read_bundle(archive, work)
        for e, path in entries:
            mid = e["id"]
            colour = work / (mid + "_colour")
            base = {"id": mid, "source_sha256": e["sha256"], "source_size": e["source_size"]}
            candidates = []
            colour_ok = False
            try:
                if mid == "plaster_aged":
                    m = plaster.prepare(path, colour, e["origin"], e["rights"])
                    validator = validate_plaster
                else:
                    m = RECIPES[mid].prepare(path, colour, e["origin"], e["rights"], e["swatch_m"], root)
                    validator = lambda folder: validate_structured(folder, root)
                if m.get("provisional_seam_gate") is not True:
                    raise ValueError("Provisional seam gate failed")
                validator(colour)
                colour_ok = True
                candidates.append(("generated", colour, validator))
            except (ValueError, OSError) as exc:
                reports.append({**base, "variant": "colour", "status": "rejected", "reason": str(exc)})
            if colour_ok and mid != "plaster_aged":
                detail = work / (mid + "_micro")
                try:
                    m = micro.prepare(colour, detail, root)
                    if m.get("provisional_seam_gate") is not True:
                        raise ValueError("Microdetail seam gate failed")
                    micro.validate(detail, root)
                    candidates.append(("micro", detail, lambda folder: micro.validate(folder, root)))
                except (ValueError, OSError) as exc:
                    reports.append({**base, "variant": "micro", "status": "rejected", "reason": str(exc)})
            if colour_ok and native_2k and mid in RECIPES:
                high = work / (mid + "_native2k")
                try:
                    m = native.prepare(mid, path, high, e["origin"], e["rights"], e["swatch_m"], root)
                    if m.get("provisional_seam_gate") is not True:
                        raise ValueError("Native 2K seam gate failed")
                    native.validate(high, root)
                    candidates.append(("native2k", high, lambda folder: native.validate(folder, root)))
                except (ValueError, OSError) as exc:
                    reports.append({**base, "variant": "native2k", "status": "rejected", "reason": str(exc)})
            if relief_source and mid in RECIPES:
                for size in ([1024, 2048] if native_2k else [1024]):
                    combined = work / (mid + "_reliefrgb" + str(size))
                    label = "reliefrgb_" + str(size)
                    try:
                        relief_rgb.prepare(mid, path, combined, e["origin"], e["rights"], e["swatch_m"], size)
                        relief_rgb.validate(combined)
                        candidates.append((label, combined, relief_rgb.validate))
                    except (ValueError, OSError) as exc:
                        reports.append({**base, "variant": label, "status": "rejected", "reason": str(exc)})
            for variant, folder, validate in candidates:
                revision = ("reliefrgb_" + digest(folder/"manifest.json")[:12] if variant.startswith("reliefrgb_")
                            else variant + "_" + e["sha256"][:12])
                dest = review / mid / revision
                info = {**base, "variant": variant, "revision": revision, "destination": str(dest)}
                try:
                    # Reject symlinked destination components rather than writing
                    # through an unexpected alias in the source authoring area.
                    if review.is_symlink() or dest.parent.is_symlink() or dest.is_symlink():
                        raise ValueError("Symlinked review destination")
                    if dest.exists():
                        same_candidate(dest, folder, validate)
                        status = "already_staged"
                    elif stage:
                        dest.parent.mkdir(parents=True, exist_ok=True)
                        with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
                            target = Path(tmp) / "candidate"
                            shutil.copytree(folder, target)
                            validate(target)
                            if dest.exists():
                                raise ValueError("Destination appeared during import")
                            target.rename(dest)
                        status = "staged"
                    else:
                        status = "validated_not_staged"
                    reports.append({**info, "status": status})
                except (ValueError, OSError) as exc:
                    reports.append({**info, "status": "rejected", "reason": str(exc)})
    return {"schema_version": 1, "archive_sha256": digest(Path(archive)),
            "qualification": "review_only", "results": reports}


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("--stage", action="store_true", help="Stage only candidates passing existing validators")
    p.add_argument("--native-2k", action="store_true", help="Also prepare structured 2K candidates if source density suffices")
    p.add_argument("--relief-rgb", action="store_true", help="Also combine RGB with the diversified relief study")
    a = p.parse_args()
    result = import_bundle(a.archive, stage=a.stage, native_2k=a.native_2k, relief_source=a.relief_rgb)
    print(json.dumps(result, indent=2))
    raise SystemExit(int(any(r["status"] == "rejected" for r in result["results"])))
