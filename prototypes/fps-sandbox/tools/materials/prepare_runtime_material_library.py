"""Create an isolated final18 runtime material library, never promote masters.

Input is the exact hash-pinned imported review project. Only the four runtime
PNG maps are copied; their new resource paths require local reimport. Godot
resource references resolve through ResourceLoader in exported packs, not
FileAccess or Image.load_from_file. No export or engine execution here.
"""
import argparse
import json
import math
from pathlib import Path
import shutil

from audit_family_rgb_batch import require, safe_path, sha, METRIC_PROFILES
from prepare_android_review import PROJECT, _isolated, inventory
from stage_compressed_review import project_config, sidecar, ALL_FAMILY
from material_release_readiness import SELECTION_SHA

CONTRACT = "runtime-material-library-v1"
LIBRARY = "assets/materials/runtime_candidates"
MAPS = ("albedo.png", "normal.png", "orm.png", "depth.png")
MANIFEST = "runtime_manifest.json"
TEXTURE_FILTER = 5  # BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


def settings(row):
    """Match GeneratedPlasterPreview and the final18 mixed review settings.

    Organic surfaces use world-metric triplanar projection. Directional and
    structured surfaces require metric mesh UVs; native depth/POM is disabled.
    """
    mid = row["id"]
    require(mid in ALL_FAMILY, "Unknown material")
    tile, relief = METRIC_PROFILES[mid]
    pattern = ("structured" if mid in ("brick_red", "cobble_stone") else
               "directional" if mid in ("steel_plate", "carbon_composite", "wood_oak", "fabric_technical")
               else "organic")
    require(row["tile_meters"] == [tile, tile] and row["relief_m"] == relief
            and row["pattern"] == pattern and math.isfinite(tile) and tile > 0,
            "Unexpected candidate metric profile")
    return {"normal_enabled": True, "normal_scale": 1.0, "ao_enabled": True,
            "uv1_scale": [1.0/tile]*3,
            "uv1_triplanar": pattern == "organic",
            "uv1_world_triplanar": pattern == "organic",
            "anisotropy_enabled": mid == "steel_plate",
            "anisotropy": 0.65 if mid == "steel_plate" else 0.0,
            "texture_filter": TEXTURE_FILTER, "heightmap_enabled": False}


def material_text(row, config):
    """Actual text resource with three imported Texture2D dependencies."""
    mid = row["id"]
    require(mid in ALL_FAMILY and config == settings(row), "Untrusted material settings")
    base = f"res://{LIBRARY}/{mid}"
    lines = ['[gd_resource type="ORMMaterial3D" load_steps=4 format=3]', ""]
    for index,key in enumerate(MAPS[:3],1):
        lines.append(f'[ext_resource type="Texture2D" path="{base}/{key}" id="{index}"]')
    lines.extend(["", "[resource]", f'resource_name = "{mid}"',
                  'albedo_texture = ExtResource("1")',
                  'normal_texture = ExtResource("2")',
                  'orm_texture = ExtResource("3")'])
    for k,v in config.items():
        if isinstance(v,list):
            value = "Vector3("+", ".join(format(x,".12g") for x in v)+")"
        elif type(v) is bool:
            value = str(v).lower()
        else:
            value = str(v)
        lines.append(f"{k} = {value}")
    return "\n".join(lines)+"\n"


def _write(path, text):
    with path.open("x", encoding="utf-8", newline="\n") as f:
        f.write(text)


def _copy_verified(src, dst, digest):
    with safe_path(src).open("rb") as f, dst.open("xb") as out:
        shutil.copyfileobj(f,out,1024*1024)
    require(sha(dst)==digest,"Copied runtime PNG hash mismatch: "+dst.name)


def prepare(source, output, target, *, project=PROJECT):
    """Fresh, failure-atomic isolated directory; manifest written last.

    The destination is exclusively created; on failure only our fresh directory
    is removed. No cache is copied since resource paths differ from the input.
    """
    require(target in ("desktop","mobile"),"Explicit desktop or mobile target required")
    project = Path(project).absolute()
    source, output = _isolated(source,project), _isolated(output,project)
    safe_path(source,directory=True)
    require(source!=output and not output.exists(),"Fresh output required")
    data,_ = inventory(source)
    rows = data["materials"]
    require(len(rows)==18 and {r["id"] for r in rows}==set(ALL_FAMILY),
            "Exact final18 selection required")
    mobile = target=="mobile"
    output.mkdir()
    try:
        config=project_config(mobile).replace("Ostravon Compressed Texture Review",
                                              "Ostravon Runtime Candidate Library")
        _write(output/"project.godot",config)
        materials=[]
        for row in rows:
            mid=row["id"]
            material_settings=settings(row)
            path=output/LIBRARY/mid
            path.mkdir(parents=True)
            maps={}
            for key in MAPS:
                meta=row["maps"][key]
                rel=f"{LIBRARY}/{mid}/{key}"
                require(meta["path"]==f"textures/{mid}/{key}","Unexpected source map path")
                _copy_verified(source/meta["path"],output/rel,meta["sha256"])
                import_text,expected=sidecar(rel,mobile)
                _write(output/(rel+".import"),import_text)
                maps[key]={"path":"res://"+rel,"sha256":meta["sha256"],
                           "sidecar":"res://"+rel+".import",
                           "initial_sidecar_sha256":sha(output/(rel+".import")),
                           "expected_import_files":expected,
                           "sampled_by_material":key!="depth.png"}
            _write(path/"material.tres",material_text(row,material_settings))
            material={k:row[k] for k in ("id","revision","manifest_sha256","source_sha256",
                                           "runtime_size","tile_meters","relief_m","pattern")}
            material.update(material_path=f"res://{LIBRARY}/{mid}/material.tres",
                            material_sha256=sha(path/"material.tres"),maps=maps,
                            settings=material_settings)
            materials.append(material)
        require(sha(source/"review_manifest.json")==SELECTION_SHA,"Source selection changed")
        count=sum(len(m["expected_import_files"]) for row in materials for m in row["maps"].values())
        require(count==(126 if mobile else 72),"Incorrect expected import count")
        report={"schema_version":1,"contract":CONTRACT,"selection_sha256":SELECTION_SHA,
                "target":target,"desktop":True,"mobile":mobile,"material_count":18,
                "runtime_map_count":72,"expected_sidecar_count":72,
                "expected_import_file_count":count,"materials":materials,
                "project_sha256":sha(output/"project.godot"),
                "qualification":"Isolated runtime candidate library; imports and runtime/export tests pending; rights unverified; no master promotion",
                "import_completed":False,"promotion_ready":False}
        _write(output/MANIFEST,json.dumps(report,indent=2,sort_keys=True,allow_nan=False)+"\n")
        return report
    except Exception:
        shutil.rmtree(output)
        raise


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",required=True,type=Path)
    parser.add_argument("--out",required=True,type=Path)
    parser.add_argument("--target",required=True,choices=("desktop","mobile"))
    args=parser.parse_args()
    try:
        result=prepare(args.source,args.out,args.target)
        print(json.dumps({k:v for k,v in result.items() if k!="materials"},sort_keys=True))
    except (ValueError,OSError,KeyError,TypeError) as exc:
        parser.exit(1,str(exc)+"\n")


if __name__=="__main__":
    main()
