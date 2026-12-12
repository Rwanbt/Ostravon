"""Stage five pinned artistic albedo variants; immutable parents and no promotion."""
import argparse
import json
from pathlib import Path
import shutil
import tempfile

import numpy as np
from PIL import Image, __version__ as PIL_VERSION

from audit_family_rgb_batch import (
    ROOT, ARTISTIC_CONTRACT, ARTISTIC_PARENTS, ARTISTIC_INHERITED,
    artistic_parent, inspect_candidate, read_manifest, sha, safe_path, require,
    validate_seam_claim,
)
from prepare_native_4k import seam_metrics_bounded
import masonry_artistic_review as masonry
import directional_albedo_review as directional


def calculate(mid, root=ROOT):
    """Recompute directly from a fully hash-audited pinned parent."""
    require(mid in ARTISTIC_PARENTS, "Unsupported artistic ID")
    family, revision, _, pattern, recipe = ARTISTIC_PARENTS[mid]
    directory = Path(root).absolute()/"candidates"/mid
    parent, pm, pd = artistic_parent(directory/"unused", family, mid)
    expected = masonry.PARENTS if family == "legacy" else directional.TARGETS
    require(expected[mid] == (revision,pd), "Algorithm parent pin mismatch")
    size = pm.get("runtime_size",pm.get("size"))
    require(size in ([1024,1024],[2048,2048]), "Unexpected parent size")
    maps = {}
    for key in ("albedo.png","mask.png"):
        if key in pm["files"]:
            path = safe_path(parent/key)
            with Image.open(path) as im:
                require(im.size == tuple(size) and im.mode == ("RGB" if key=="albedo.png" else "L"),
                        "Unexpected parent raster: "+key)
                maps[key] = np.asarray(im).copy()
    if family == "legacy":
        out = masonry.refine(mid,maps)["albedo.png"]
        details = masonry.measure(mid,maps["albedo.png"],out,maps.get("mask.png"))
    else:
        out,details = directional.refine(maps["albedo.png"])
    require(out.dtype==np.uint8 and out.shape==maps["albedo.png"].shape
            and not np.array_equal(out,maps["albedo.png"]), "Invalid or unchanged artistic albedo")
    metrics = {"albedo.png":seam_metrics_bounded(out)}
    validate_seam_claim(metrics,{"albedo.png"})
    manifest = {k:pm[k] for k in ARTISTIC_INHERITED}
    manifest.update(schema_version=1,contract=ARTISTIC_CONTRACT,status="candidate",id=mid,
                    pattern=pattern,runtime_size=size,parent_revision=revision,
                    parent_manifest_sha256=pd,recipe_sha256=sha(Path(__file__).with_name(recipe)),
                    provisional_seam_gate=True,metrics=metrics,comparison=details,
                    tool_versions={"numpy":np.__version__,"pillow":PIL_VERSION},
                    qualification="Artistic albedo-only candidate; original and geometry preserved; not measured PBR or production qualification")
    require(sha(parent/"manifest.json")==pd, "Parent changed during calculation")
    return parent,pm,out,manifest


def validate(folder, root=ROOT):
    """Full recipe reproduction beyond the read-only metadata/hash inventory."""
    folder = Path(folder).absolute()
    m,_ = read_manifest(folder/"manifest.json")
    mid = m.get("id")
    require(mid in ARTISTIC_PARENTS,"Unsupported artistic ID")
    family = ARTISTIC_PARENTS[mid][0]
    inspect_candidate(folder,family,mid)
    parent,pm,out,expected = calculate(mid,root)
    require(all(m.get(k)==v for k,v in expected.items()),"Artistic recipe/metadata reproduction mismatch")
    with Image.open(safe_path(folder/"albedo.png")) as im:
        require(im.mode=="RGB" and np.array_equal(np.asarray(im),out),"Artistic albedo reproduction mismatch")
    require(all(m["files"][k]==pm["files"][k] for k in pm["files"] if k!="albedo.png"),
            "Non-albedo changed")
    return m


def stage(mid, root=ROOT):
    root = Path(root).absolute()
    parent,pm,out,m = calculate(mid,root)
    family = ARTISTIC_PARENTS[mid][0]
    destroot = safe_path(parent.parent,directory=True)
    # Temporary siblings of the candidate tree keep partial data outside inventory.
    with tempfile.TemporaryDirectory(dir=destroot.parent,prefix=".artistic_tmp_") as tmp:
        target = Path(tmp)/"candidate"
        target.mkdir()
        for key in sorted(pm["files"]):
            if key=="albedo.png":
                Image.fromarray(out).save(target/key)
            else:
                shutil.copyfile(safe_path(parent/key),target/key)
        m["files"] = {key:sha(target/key) for key in sorted(pm["files"])}
        require(all(m["files"][k]==pm["files"][k] for k in pm["files"] if k!="albedo.png"),
                "Copied non-albedo changed")
        (target/"manifest.json").write_text(json.dumps(m,indent=2,sort_keys=True,allow_nan=False)+"\n")
        revision = "artisticrgb_"+sha(target/"manifest.json")[:12]
        dest = destroot/revision
        if dest.exists() or dest.is_symlink():
            require(not dest.is_symlink(),"Unsafe destination")
            validate(dest,root)
            return dest
        # The parent audit already established exact source identity. Recheck
        # every input immediately before publishing the fresh revision.
        record = inspect_candidate(parent,family,mid)
        require(record["manifest_sha256"]==m["parent_manifest_sha256"],"Parent changed during staging")
        with Image.open(safe_path(target/"albedo.png")) as im:
            require(im.mode=="RGB" and np.array_equal(np.asarray(im),out),"Written albedo mismatch")
        if dest.exists() or dest.is_symlink():
            raise ValueError("Destination appeared")
        target.rename(dest)
        try:
            inspect_candidate(dest,family,mid)
        except Exception:
            # Remove only our freshly created candidate on validation failure.
            shutil.rmtree(dest)
            raise
        return dest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ids",nargs="*",choices=None)
    parser.add_argument("--root",type=Path,default=ROOT)
    args = parser.parse_args()
    ids = args.ids or list(ARTISTIC_PARENTS)
    require(len(ids)==len(set(ids)) and all(mid in ARTISTIC_PARENTS for mid in ids),
            "Expected unique supported artistic IDs")
    for mid in ids:
        print(stage(mid,args.root),flush=True)


if __name__=="__main__":
    main()
