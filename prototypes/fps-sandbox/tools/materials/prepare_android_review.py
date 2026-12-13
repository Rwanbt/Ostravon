"""Prepare a fresh isolated ARM64 Android review, after desktop/mobile imports.

No engine invocation, export, signing keys, device access or global settings.
Only the exact reviewed final18 selection and its imported runtime resources
are cloned; existing review projects and production files remain unchanged.
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import struct

from audit_family_rgb_batch import safe_path, sha, require, is_digest
from stage_compressed_review import project_config, sidecar, ALL_FAMILY
from material_release_readiness import SELECTION_SHA
import prepare_export_pack_review as pack

PROJECT = pack.PROJECT
PACKAGE = "org.ostravon.materialreview"
PRESET = "Android local review"
MAPS = ("albedo.png","normal.png","orm.png","depth.png")
MAX_TOTAL = 1024*1024*1024
SCENE = """[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://pack_probe.gd" id="1"]

[node name="AndroidReview" type="Node3D"]
script = ExtResource("1")
"""
PRESET_TEXT = """[preset.0]
name="Android local review"
platform="Android"
runnable=true
export_filter="all_resources"
include_filter="runtime_selection.json"
exclude_filter="review_manifest.json, android_review_plan.json, *.md, *.log, *.apk, *.idsig"
export_path=""
script_export_mode=2

[preset.0.options]
gradle_build/use_gradle_build=false
architectures/arm64-v8a=true
architectures/armeabi-v7a=false
architectures/x86=false
architectures/x86_64=false
package/unique_name="org.ostravon.materialreview"
package/name="Ostravon Material Review"
package/signed=true
version/code=1
version/name="1.0"
"""


def _isolated(path,project):
    path=Path(path).absolute()
    base=Path(project).absolute()/".godot/material-compressed-review"
    safe_path(base,directory=True)
    require(path.parent==base and re.fullmatch(r"[a-zA-Z0-9_-]{1,100}",path.name),
            "Expected direct child of isolated material-compressed-review")
    require(not path.is_symlink(),"Symlink review path")
    return path


def _ctex(path,dimension):
    path=safe_path(path)
    with path.open("rb") as f:
        header=f.read(16)
    require(len(header)==16 and header[:4]==b"GST2","Invalid CTEX header")
    version,w,h=struct.unpack("<III",header[4:16])
    require(version==1 and w==h==dimension,"Unexpected CTEX version/dimensions")
    return path


def inventory(source):
    """Check exact selection and all 126 imported resources, not just filenames."""
    manifest=safe_path(source/"review_manifest.json",max_bytes=262144)
    require(sha(manifest)==SELECTION_SHA,"Expected exact final18 mobile selection")
    data=json.loads(manifest.read_bytes())
    require(data["contract"]=="compressed-review-project-v1" and data["schema_version"]==1
            and data["mobile"] is True and data["desktop"] is True
            and data["expected_sidecar_count"]==72,"Mobile import selection required")
    rows=data["materials"]
    require(len(rows)==18 and {r["id"] for r in rows}==set(ALL_FAMILY),"Exact 18 IDs required")
    files={"review_manifest.json":sha(manifest)}
    imported=set()
    for row in rows:
        mid=row["id"]
        dimension=row["runtime_size"][0]
        require(row["runtime_size"] in ([1024,1024],[2048,2048])
                and set(row["maps"])==set(MAPS),"Invalid runtime dimensions/maps")
        for key in MAPS:
            m=row["maps"][key]
            rel=f"textures/{mid}/{key}"
            require(m["path"]==rel and m["sidecar"]==rel+".import","Unexpected source path")
            require(sha(source/rel)==m["sha256"],"Source PNG hash mismatch")
            files[rel]=m["sha256"]
            config,paths=sidecar(rel,True)
            require(m["expected_import_files"]==paths,"Unexpected import formats")
            # Imported .import metadata may have a locally assigned UID.
            # Regenerate canonical sidecar using trusted recipe; never copy
            # arbitrary settings from a possibly modified source project.
            for path in paths:
                relpath=path.removeprefix("res://")
                require(re.fullmatch(r"[.]godot/imported/[a-zA-Z0-9_.-]+[.]ctex",relpath)
                        and relpath not in imported,"Unexpected or duplicate CTEX path")
                ctex=_ctex(source/relpath,dimension)
                files[relpath]=sha(ctex)
                imported.add(relpath)
    require(len(imported)==126 and sum(x.endswith(".astc.ctex") for x in imported)==36
            and sum(x.endswith(".etc2.ctex") for x in imported)==18,"Incomplete mobile imports")
    require(sum((source/k).stat().st_size for k in files)<=MAX_TOTAL,"Review exceeds size limit")
    return data,files


def _readme():
    return """# Local Android material review

Quarantine/review only. No rights approval, distribution or production promotion.
This project uses Godot 4.7.2 Mobile renderer, ARM64-v8a, and the separate package
org.ostravon.materialreview. It does not replace the game.

## Local prerequisites
Use the matching Godot editor and Android export templates. Configure the
supported JDK and Android SDK paths in your own Godot editor settings (or a
separate local editor profile). Ensure the SDK platform/build tools, platform
tools and device-compatible drivers required by that Godot build are installed.
This script does not check or install them. Check Godot's Android export
validation before proceeding. Use your own local debug signing keystore and
configure it privately in Godot's editor/export UI. No signing secrets belong
in this directory, the repository, reports or command history. Do not reuse
production signing credentials. If the editor writes signing settings locally,
keep those files private and do not transfer them.

## Commands to run yourself, from this isolated directory
    godot --version
    godot --headless --path . --editor --import
    godot --headless --path . --export-debug "Android local review" material-review.apk

The import is necessary to refresh recipient-specific cache metadata and
compile the new probe. Check the export output and retain local logs. Do not
overwrite an earlier APK: use a fresh prepared directory instead. Install only
on your own authorized test device after checking the package and APK SHA-256;
the script does not invoke adb, export, sign, install or access a device.

## Evidence required
Record the APK SHA-256, exact Godot build, device model/SoC, OS, GPU/driver,
resolution, power/thermal conditions and local import/export logs. Capture
MATERIAL_ANDROID_OK or MATERIAL_ANDROID_FAIL from the device log; retain
material_android_report.json where accessible and a screenshot of the scene.
Check 18 materials, 72 runtime maps, full mip chains, Mobile renderer,
actual ASTC/ETC2 formats, no raw PNGs and drawn frames. The probe is a smoke
test, not a game FPS benchmark or proof of physical-device qualification
until actually executed on the intended hardware. No public upload.
"""


def prepare(source,output,*,project=PROJECT,scene="gallery"):
    project=Path(project).absolute()
    # Existing pack helper deliberately restricts its project root.
    require(project==PROJECT,"Use a compatible checkout containing this tool")
    source=_isolated(source,project)
    output=_isolated(output,project)
    safe_path(source,directory=True)
    require(not output.exists() and source!=output,"Fresh output required")
    probes={"gallery":"material_android_review_probe.gd","architecture":"material_android_architecture_probe.gd"}
    require(scene in probes,"Unknown Android review scene")
    probe=safe_path(project/"tests"/probes[scene],max_bytes=1024*1024)
    probe_digest=sha(probe)
    data,files=inventory(source)
    output.mkdir()
    try:
        for name,digest in sorted(files.items()):
            dst=output/name
            dst.parent.mkdir(parents=True,exist_ok=True)
            with safe_path(source/name).open("rb") as src,dst.open("xb") as out:
                shutil.copyfileobj(src,out)
            require(sha(dst)==digest,"Copied review artifact changed")
        for row in data["materials"]:
            for key in MAPS:
                rel=f'textures/{row["id"]}/{key}'
                config,_=sidecar(rel,True)
                with (output/(rel+".import")).open("x") as f:f.write(config)
        config=project_config(True)
        (output/"project.godot").write_text(config)
        result=pack.prepare(output)
        require(result["selection_sha256"]==SELECTION_SHA and result["materials"]==18,
                "Pack helper selection mismatch")
        # Replace only the helper-generated files in the newly owned output.
        shutil.copyfile(probe,output/"pack_probe.gd")
        require(sha(output/"pack_probe.gd")==probe_digest,"Android probe changed")
        (output/"pack_probe.tscn").write_text(SCENE)
        (output/"export_presets.cfg").write_text(PRESET_TEXT)
        cfg=(output/"project.godot").read_text()
        cfg=cfg.replace('"Forward Plus"','"Mobile"').replace(
            'renderer/rendering_method="forward_plus"',
            'renderer/rendering_method="mobile"\nrenderer/rendering_method.mobile="mobile"')
        require('renderer/rendering_method="mobile"' in cfg and
                'run/main_scene="res://pack_probe.tscn"' in cfg,"Invalid Mobile project configuration")
        (output/"project.godot").write_text(cfg)
        report={"schema_version":1,"contract":"local-android-review-preparation-v1",
                "selection_sha256":SELECTION_SHA,"materials":18,"runtime_maps":72,
                "imported_files":126,"mobile_formats":54,"package":PACKAGE,
                "renderer":"mobile","architecture":"arm64-v8a","scene":scene,"probe_sha256":probe_digest,
                "source_artifact_hashes":files,
                "generated_hashes":{k:sha(output/k) for k in (
                    "project.godot","pack_probe.gd","pack_probe.tscn","export_presets.cfg","runtime_selection.json")},
                "qualification":"Prepared local review only; import/export/device validation pending; rights unverified",
                "export_executed":False,"device_executed":False}
        (output/"android_review_plan.json").write_text(json.dumps(report,indent=2,sort_keys=True,allow_nan=False)+"\n")
        (output/"ANDROID_REVIEW.md").write_text(_readme()+(
            "\n## Architecture scene\nCapture MATERIAL_ANDROID_ARCHITECTURE_OK and its unique report directory. "
            "The 30-second camera route is a static architectural workload, not gameplay.\n" if scene=="architecture" else ""))
        return report
    except Exception:
        shutil.rmtree(output)
        raise


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",required=True,type=Path)
    parser.add_argument("--out",required=True,type=Path)
    parser.add_argument("--scene",choices=("gallery","architecture"),default="gallery")
    args=parser.parse_args()
    try:
        result=prepare(args.source,args.out,scene=args.scene)
        print(json.dumps({k:v for k,v in result.items() if k not in ("source_artifact_hashes","generated_hashes")},sort_keys=True))
    except (ValueError,OSError,KeyError,TypeError) as exc:
        parser.exit(1,str(exc)+"\n")


if __name__=="__main__":
    main()
