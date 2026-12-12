#!/usr/bin/env python3
"""Read-only inventory of RGB candidates; hashes and declared metadata, not visual qualification."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import stat


ROOT = Path(__file__).resolve().parents[2] / "assets/materials/source"
FAMILIES = {
    "legacy": ("brick_red", "cobble_stone", "plaster_aged"),
    "organic": ("concrete_smooth", "concrete_rough", "asphalt_road"),
    "terrain": ("soil_dry", "rock_natural", "sand_dry", "grass_ground"),
    "equipment": ("steel_plate", "steel_corroded", "aluminum_painted", "carbon_composite",
                  "technical_polymer", "wood_oak", "leather", "fabric_technical"),
}
BASE_FILES = {"original.png", "albedo.png", "normal.png", "orm.png", "height16.png", "depth.png"}
HEX = re.compile(r"[a-f0-9]{64}")
LEGACY_SHA = {
    "brick_red": "fca9b733a7c18de20187e753cd9c494b5e5a5e85efcfb2e30214c263066bee1b",
    "cobble_stone": "231d7017a72aec32e6f9c9c6d41ca7a93b311243faf4136c58001c83dfac3446",
    "plaster_aged": "539e0518ac8dc3a98b704adb8a27cbda25c1a326ed396a3f068eb08ef4d83c61",
}
# Prefix: exact contract, schema, status, revision digest basis, extra maps.
LEGACY_VARIANTS = {
    "generated": (None, 1, "candidate", "source", set()),
    "micro": (None, 2, "candidate", "source", {"micro_height16.png"}),
    "native2k": ("native-structured-2k-v1", 3, "candidate", "source", set()),
    "reliefrgb": ("structured-relief-rgb-v1", 1, "offline_candidate", "manifest", set()),
    "reliefmicro": ("structured-relief-rgb-micro-v1", 1, "offline_candidate", "manifest", {"micro_delta16.png"}),
}
ARTISTIC_CONTRACT = "artistic-albedo-rgb-v1"
# Exact audited parents, not arbitrary candidates or previous artistic revisions.
# Values: family, revision, full manifest SHA, pattern, recipe filename.
ARTISTIC_PARENTS = {
    "brick_red": ("legacy", "reliefmicro_d856c3bc6caa", "d856c3bc6caad4b04e93c7b35955c99634b150a53c1974d8de65f48822c9981d", "structured", "masonry_artistic_review.py"),
    "cobble_stone": ("legacy", "reliefmicro_1440663d9a35", "1440663d9a35076d16d70f3b698cd602597ade4db28d7d551eb9c7418dbae96e", "structured", "masonry_artistic_review.py"),
    "plaster_aged": ("legacy", "generated_539e0518ac8d", "37b2cde3746754621efd3e8125e63a34f9edf94707c324e12419f814b4070b8a", "organic", "masonry_artistic_review.py"),
    "carbon_composite": ("equipment", "refinedrgb_9c4421a887be", "9c4421a887be16a7d23fd91014300adb2434874092b3e872a4143fecf9d88adb", "directional", "directional_albedo_review.py"),
    "fabric_technical": ("equipment", "refinedrgb_e91dd70d8359", "e91dd70d83599e1fb1837638e9c7b160e512c3bb1d7be39d8aca6e395e5537e6", "directional", "directional_albedo_review.py"),
}
ARTISTIC_INHERITED = ("source_sha256", "source_size", "origin_declared", "rights_declared",
                      "tile_meters", "relief_m")
FIXTURE_WORDS = re.compile(r"\b(?:fixture|synthetic|procedural|cc0|polyhaven|test only)\b", re.I)
PROVENANCE = "Declared provenance and rights unverified; metadata/hash audit only."
# Metric contract values from the three family recipes and legacy stage recipes.
METRIC_PROFILES = {
    "brick_red": (1.6,.012), "cobble_stone": (1.6,.018), "plaster_aged": (2.,.004),
    "concrete_smooth": (2.08,.002), "concrete_rough": (1.23,.007), "asphalt_road": (3.,.008),
    "soil_dry": (4.,.025), "rock_natural": (2.38,.035), "sand_dry": (1.5,.012),
    "grass_ground": (2.51,.018), "steel_plate": (.5,.0005), "steel_corroded": (2.,.003),
    "aluminum_painted": (.5,.0005), "carbon_composite": (.2,.00035),
    "technical_polymer": (1.,.0008), "wood_oak": (1.2,.0015),
    "leather": (.35,.001), "fabric_technical": (.1,.00055),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def safe_path(path, directory=False, max_bytes=64*1024*1024):
    """Reject symlinks in every component, including the selected root."""
    for parent in (*reversed(path.parents), path):
        require(not parent.is_symlink(), "Symlink: " + str(parent))
    info = path.stat()
    require(stat.S_ISDIR(info.st_mode) if directory else
            stat.S_ISREG(info.st_mode) and 0 < info.st_size <= max_bytes,
            "Invalid path: " + str(path))
    return path


def sha(path, max_bytes=64*1024*1024):
    with safe_path(path, max_bytes=max_bytes).open("rb") as stream:
        digest = hashlib.sha256()
        for block in iter(lambda: stream.read(1024*1024), b""):
            digest.update(block)
    return digest.hexdigest()


def is_digest(value):
    return isinstance(value, str) and HEX.fullmatch(value) is not None


def read_manifest(path):
    data = safe_path(path, max_bytes=65536).read_bytes()
    manifest = json.loads(data)
    require(isinstance(manifest, dict), "Manifest must be an object")
    return manifest, hashlib.sha256(data).hexdigest()


def spec(family, mid, prefix):
    if family != "legacy":
        if prefix == "refinedrgb":
            return "family-refined-rgb-v1", 1, "candidate", "manifest", BASE_FILES
        require(prefix == family+"rgb", "Unexpected family revision prefix")
        return family+"-original-rgb-v1", 1, "candidate", "manifest", BASE_FILES
    require(prefix in LEGACY_VARIANTS, "Unknown legacy original contract")
    require(mid != "plaster_aged" or prefix == "generated", "Unexpected plaster variant")
    contract, schema, status, basis, extras = LEGACY_VARIANTS[prefix]
    return contract, schema, status, basis, BASE_FILES | extras | (
        {"mask.png"} if mid != "plaster_aged" else set())


def validate_metadata(m, family, mid, prefix):
    for key in ("origin_declared", "rights_declared"):
        value = m.get(key)
        require(isinstance(value, str) and 0 < len(value.strip()) <= 1024, "Missing "+key)
    require(not FIXTURE_WORDS.search(m["origin_declared"]+" "+m["rights_declared"]),
            "Declared fixture/non-original source")
    require(m.get("provisional_seam_gate") is True, "Declared seam gate not passed")
    tile = m.get("tile_meters")
    relief = m.get("relief_m")
    expected_tile, expected_relief = METRIC_PROFILES[mid]
    require(tile == [expected_tile,expected_tile] and relief == expected_relief,
            "Metric profile mismatch")
    if family == "legacy":
        require(m["source_sha256"] == LEGACY_SHA[mid], "Unexpected legacy source identity")
        size = 2048 if prefix == "native2k" else 1024
        if prefix in ("reliefrgb", "reliefmicro"):
            require(m.get("size") in ([1024,1024], [2048,2048]), "Invalid offline size")
        else:
            require(m.get("runtime_size") == [size,size], "Invalid runtime size")
            require(m.get("pattern") == ("organic" if mid=="plaster_aged" else "structured"),
                    "Unexpected legacy pattern")
        return
    require(m.get("runtime_size") == [1024,1024], "Invalid runtime size")
    source = m.get("source_size")
    require(isinstance(source,list) and len(source)==2 and source[0]==source[1]
            and all(type(v) is int and 1040<=v<=1365 for v in source), "Invalid source size")
    directional = {"steel_plate", "carbon_composite", "wood_oak", "fabric_technical"}
    require(m.get("pattern") == ("directional" if mid in directional else "organic"),
            "Unexpected pattern")
    deps = m.get("dependency_hashes")
    recipe = "prepare_"+family+"_rgb.py"
    expected = {recipe,"prepare_generated_plaster.py","prepare_native_4k.py"}
    if prefix == "refinedrgb":
        algorithm = "refine_rgb_perceptual" if mid in {"aluminum_painted","technical_polymer","carbon_composite","fabric_technical","steel_plate","wood_oak"} else "refine_rgb_environment"
        require(m.get("algorithm")==algorithm, "Unexpected refinement algorithm")
        recipe = "prepare_refined_rgb.py"
        expected = {recipe,algorithm+".py","prepare_generated_plaster.py","prepare_native_4k.py"}
    elif family == "equipment":
        expected.add("prepare_organic_rgb.py")
    require(isinstance(deps,dict) and set(deps)==expected and all(map(is_digest,deps.values()))
            and m.get("recipe_sha256")==deps[recipe], "Invalid dependency digest declaration")
    validate_seam_claim(m.get("metrics"))


def validate_seam_claim(metrics, names=BASE_FILES-{"original.png","height16.png"}):
    require(isinstance(metrics,dict) and set(metrics)==names,
            "Unexpected seam metric maps")
    for axes in metrics.values():
        require(isinstance(axes,dict) and set(axes)=={"x","y"}, "Invalid seam metric axes")
        for values in axes.values():
            require(isinstance(values,dict), "Invalid seam metrics")
            for ratio, edge, interior in (("ratio","edge_p95","interior_p95"),
                     ("gradient_ratio","gradient_edge_p95","gradient_interior_p95")):
                e, i, r = values.get(edge), values.get(interior), values.get(ratio)
                require(all(type(v) in (int,float) and math.isfinite(v) and v>=0 for v in (e,i)),
                        "Invalid seam value")
                require((i==0 and e==0 and r is None) or
                        (i>0 and type(r) in (int,float) and math.isfinite(r)
                         and 0<=r<=1.5 and math.isclose(r,e/i,rel_tol=1e-8,abs_tol=1e-10)),
                        "Declared seam threshold failed")


def artistic_parent(folder, family, mid):
    """Audit the exact non-artistic parent and its lineage before use."""
    require(mid in ARTISTIC_PARENTS, "Unsupported artistic material")
    expected_family, revision, expected_sha, pattern, recipe = ARTISTIC_PARENTS[mid]
    require(family == expected_family, "Unexpected artistic family")
    parent = folder.parent/revision
    require(not revision.startswith("artisticrgb_"), "Recursive artistic parent")
    record = inspect_candidate(parent, family, mid)
    m, digest = read_manifest(parent/"manifest.json")
    require(digest == expected_sha == record["manifest_sha256"], "Pinned artistic parent mismatch")
    require(m.get("pattern", pattern) == pattern, "Pinned parent pattern mismatch")
    return parent, m, digest


def inspect_artistic(folder, family, mid):
    m, digest = read_manifest(folder/"manifest.json")
    require(folder.name == "artisticrgb_"+digest[:12], "Artistic revision digest mismatch")
    require((m.get("id"),m.get("contract"),m.get("schema_version"),m.get("status")) ==
            (mid,ARTISTIC_CONTRACT,1,"candidate"), "Artistic contract or identity mismatch")
    parent, pm, pd = artistic_parent(folder,family,mid)
    _, revision, _, pattern, recipe = ARTISTIC_PARENTS[mid]
    require(m.get("parent_revision") == revision and m.get("parent_manifest_sha256") == pd,
            "Artistic lineage mismatch")
    require(all(m.get(k) == pm.get(k) for k in ARTISTIC_INHERITED),
            "Artistic inherited metadata mismatch")
    size = pm.get("runtime_size",pm.get("size"))
    require(size in ([1024,1024],[2048,2048]) and m.get("runtime_size") == size
            and m.get("pattern") == pattern, "Artistic runtime or pattern mismatch")
    require(m.get("recipe_sha256") == sha(Path(__file__).with_name(recipe)),
            "Artistic recipe digest mismatch")
    if "dependency_hashes" in m:
        deps = m["dependency_hashes"]
        require(isinstance(deps,dict) and len(deps)<=32 and all(
            isinstance(k,str) and re.fullmatch(r"[a-zA-Z0-9_]+[.]py",k) and is_digest(v)
            and sha(Path(__file__).with_name(k))==v for k,v in deps.items()),
            "Artistic dependency digest mismatch")
    require(m.get("provisional_seam_gate") is True,"Artistic seam gate not passed")
    validate_seam_claim(m.get("metrics"),{"albedo.png"})
    files = m.get("files")
    names = set(pm["files"])
    require(isinstance(files,dict) and set(files)==names
            and {p.name for p in folder.iterdir()}==names|{"manifest.json"}, "Unexpected artistic files")
    require(files["albedo.png"] != pm["files"]["albedo.png"], "Artistic albedo identical to parent")
    for name in sorted(names):
        require(is_digest(files[name]) and sha(folder/name)==files[name], "Artistic file hash mismatch: "+name)
        if name != "albedo.png":
            require(files[name] == pm["files"][name], "Artistic non-albedo changed: "+name)
    require(sha(parent/"manifest.json")==pd, "Artistic parent changed during audit")
    return {"revision":folder.name,"contract":ARTISTIC_CONTRACT,"manifest_sha256":digest,
            "source_sha256":m["source_sha256"],"origin_declared":m["origin_declared"],
            "rights_declared":m["rights_declared"],"provenance":"unverified","status":"metadata_hash_pass"}


def inspect_candidate(folder, family, mid):
    safe_path(folder, directory=True)
    prefix, _, suffix = folder.name.rpartition("_")
    if prefix == "artisticrgb":
        return inspect_artistic(folder,family,mid)
    contract, schema, status, basis, names = spec(family, mid, prefix)
    m, manifest_sha = read_manifest(folder/"manifest.json")
    require((m.get("id"),m.get("contract"),m.get("schema_version"),m.get("status")) ==
            (mid,contract,schema,status), "Contract or identity mismatch")
    source_sha = m.get("source_sha256")
    require(is_digest(source_sha), "Invalid source digest")
    require(suffix == (manifest_sha if basis=="manifest" else source_sha)[:12],
            "Revision digest mismatch")
    files = m.get("files")
    require(isinstance(files,dict) and set(files)==names
            and {p.name for p in folder.iterdir()}==names|{"manifest.json"}, "Unexpected files")
    require(files["original.png"]==source_sha, "Source digest declaration mismatch")
    validate_metadata(m,family,mid,prefix)
    for name in sorted(names):
        require(is_digest(files[name]) and sha(folder/name)==files[name], "File hash mismatch: "+name)
    if prefix=="refinedrgb":
        parent = m.get("parent_revision")
        require(isinstance(parent,str) and re.fullmatch(family+r"rgb_[0-9a-f]{12}",parent) is not None, "Invalid parent revision")
        record = inspect_candidate(folder.parent/parent,family,mid)
        require(record["manifest_sha256"]==m.get("parent_manifest_sha256") and record["source_sha256"]==source_sha and record["origin_declared"]==m["origin_declared"] and record["rights_declared"]==m["rights_declared"], "Refinement lineage mismatch")
    return {"revision":folder.name,"contract":contract or "legacy implicit schema",
            "manifest_sha256":manifest_sha,"source_sha256":source_sha,
            "origin_declared":m["origin_declared"],"rights_declared":m["rights_declared"],
            "provenance":"unverified","status":"metadata_hash_pass"}


def scan_material(root, family, mid):
    row = {"id":mid,"family":family,"incoming":None,"candidates":[],"errors":[]}
    incoming = root/"incoming"/(mid+"_original.png")
    if incoming.exists() or incoming.is_symlink():
        try:
            row["incoming"] = {"name":incoming.name,"sha256":sha(incoming,32*1024*1024),
                               "provenance":"unverified"}
        except (ValueError,OSError) as exc:
            row["errors"].append(str(exc))
    directory = root/"candidates"/mid
    if directory.exists() or directory.is_symlink():
        try:
            safe_path(directory,directory=True)
            for candidate in sorted(directory.iterdir()):
                prefix = candidate.name.rpartition("_")[0]
                # The non-RGB procedural relief study is intentionally excluded.
                if prefix=="relief" and family=="legacy" and not candidate.is_symlink():
                    continue
                try:
                    row["candidates"].append(inspect_candidate(candidate,family,mid))
                except (ValueError,OSError) as exc:
                    row["errors"].append(candidate.name+": "+str(exc))
        except (ValueError,OSError) as exc:
            row["errors"].append(str(exc))
    row["source_status"] = ("staged_source_present" if row["candidates"] else
                            "incoming_unverified" if row["incoming"] else
                            "invalid_or_unverified" if row["errors"] else "missing")
    row["staged_status"] = "metadata_hash_pass" if row["candidates"] else "not_staged"
    if row["incoming"] and row["candidates"]:
        row["incoming_matches_staged"] = any(
            c["source_sha256"]==row["incoming"]["sha256"] for c in row["candidates"])
    return row


def audit(root=ROOT):
    root = Path(root).absolute()
    safe_path(root,directory=True)
    for name in ("incoming","candidates"):
        if (root/name).exists() or (root/name).is_symlink():
            safe_path(root/name,directory=True)
    rows = [scan_material(root,family,mid) for family, ids in FAMILIES.items() for mid in ids]
    owners = {}
    for row in rows:
        for candidate in row["candidates"]:
            owners.setdefault(candidate["source_sha256"],set()).add(row["id"])
        if row["incoming"]:
            owners.setdefault(row["incoming"]["sha256"],set()).add(row["id"])
    duplicates = {digest:sorted(ids) for digest,ids in owners.items() if len(ids)>1}
    return {"qualification":PROVENANCE,"full_rebuild":False,"planned":len(rows),
            "staged_ids":sum(bool(r["candidates"]) for r in rows),
            "missing_source_ids":sum(r["source_status"]=="missing" for r in rows),
            "incoming_only_ids":sum(r["source_status"]=="incoming_unverified" for r in rows),
            "candidate_count":sum(len(r["candidates"]) for r in rows),
            "error_count":sum(len(r["errors"]) for r in rows),
            "duplicate_sources_across_ids":duplicates,"materials":rows}


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root",type=Path,default=ROOT)
    parser.add_argument("--require-complete",action="store_true")
    args = parser.parse_args()
    report = audit(args.root)
    print(json.dumps(report,indent=2,sort_keys=True,allow_nan=False))
    raise SystemExit(int(bool(report["error_count"] or report["duplicate_sources_across_ids"]
                         or (args.require_complete and report["staged_ids"]!=report["planned"]))))
