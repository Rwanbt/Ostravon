"""Restage verified transfer data into a fresh, isolated local device review.

Run from a compatible Ostravon checkout. No import, export, device access,
dependency installation, transfer publication or production promotion.
"""
import argparse
import json
from pathlib import Path
import platform
import shutil
import sys

import build_candidate_transfer as transfer
from audit_family_rgb_batch import safe_path, sha, is_digest, require
from stage_compressed_review import stage, fresh_output, PROJECT

PROBES = {
    "review_probe.gd":"material_compressed_review_probe.gd",
    "mixed_probe.gd":"material_compressed_mixed_probe.gd",
}
HARDWARE_FIELDS = {
    "device_label":None,"os_version":None,"cpu_or_soc":None,
    "gpu":None,"gpu_driver_version":None,"ram_bytes":None,
    "dedicated_vram_bytes_if_known":None,"godot_version_and_build":None,
    "renderer_and_graphics_api":None,"display_resolution":None,
    "power_mode":None,"thermal_conditions":None,"background_load":None,
    "storage_type":None,"notes":None,
}


def verify_quarantine(quarantine, manifest_sha):
    """Revalidate the transfer after extraction; reject extra files/symlinks."""
    quarantine=Path(quarantine).absolute()
    safe_path(quarantine,directory=True)
    require(is_digest(manifest_sha),"Independent transfer manifest SHA required")
    p=safe_path(quarantine/transfer.MANIFEST,max_bytes=transfer.MAX_JSON)
    require(sha(p)==manifest_sha,"Transfer manifest SHA mismatch")
    expected=transfer._json_file(p)
    require(isinstance(expected,dict) and expected.get("contract")==transfer.CONTRACT
            and expected.get("rights")==transfer.RIGHTS
            and expected.get("quarantine_only") is True
            and isinstance(expected.get("files"),dict)
            and len(expected["files"])+1<=transfer.MAX_ENTRIES,"Invalid transfer manifest")
    allowed=set(expected["files"])|{transfer.MANIFEST}
    allowed_dirs={parent.as_posix() for name in allowed
                  for parent in transfer._path(name).parents if parent.as_posix()!="."}
    pending=[quarantine]
    seen=set()
    count=0
    while pending:
        directory=pending.pop()
        for child in directory.iterdir():
            count+=1
            require(count<=transfer.MAX_ENTRIES*8,"Quarantine entry limit")
            relative=child.relative_to(quarantine).as_posix()
            require(not child.is_symlink(),"Quarantine symlink: "+relative)
            if child.is_dir():
                require(relative in allowed_dirs,"Unexpected quarantine directory: "+relative)
                pending.append(child)
            else:
                require(relative in allowed,"Unexpected quarantine file: "+relative)
                safe_path(child,max_bytes=transfer.MAX_FILE)
                seen.add(relative)
    require(seen==allowed,"Missing quarantine files")
    _,actual=transfer.inventory(quarantine/"source",quarantine/transfer.REVIEW)
    require(actual==expected and sha(p)==manifest_sha,"Quarantine inventory or lineage mismatch")
    return expected


def _commands(output, godot):
    # argv arrays, not shell fragments, for paths with spaces on every OS.
    base=[godot,"--path",str(output)]
    commands=[
        {"name":"engine_version","argv":[godot,"--version"],"log":"engine_version.log"},
        {"name":"import","argv":base+["--headless","--editor","--import"],"log":"import.log"},
        {"name":"runtime_payload","argv":base+["--rendering-method","forward_plus",
            "--script","res://review_probe.gd"],"log":"runtime.log"},
    ]
    for mode,tag in (("compressed","a"),("raw","a"),("raw","b"),("compressed","b")):
        commands.append({"name":f"mixed_{mode}_{tag}","argv":base+[
            "--rendering-method","forward_plus","--script","res://mixed_probe.gd",
            "--","--mode",mode,"--tag",tag],"log":f"mixed_{mode}_{tag}.log"})
    return commands


def _readme(target, manifest_sha):
    return f"""# Ostravon local device review

Rights and provenance remain pending. Local quarantine review only; do not
publish, redistribute, promote, or merge the source into production.

Transfer manifest SHA-256: {manifest_sha}

1. Use the same Godot build as the source review (4.7.2 stable, verify exact
   build with the engine_version command), a real GPU, and sufficient disk/RAM.
2. Run the commands in device_review_plan.json sequentially. The arrays are
   executable argv, not shell commands. For portability run from this directory:

       python -c "import json,subprocess,pathlib; p=json.loads(pathlib.Path('device_review_plan.json').read_text()); [(lambda c: subprocess.run(c['argv'],stdout=open(c['log'],'x'),stderr=subprocess.STDOUT,check=True))(c) for c in p['commands']]"

   Or run each argv manually, retaining its log and exit status. Stop on any
   error. Never rerun on top of existing reports; create a fresh review project.
3. Record hardware_report.json fields manually (use null if unknown).
   Keep power mode, resolution and background load stable; do not use fixed FPS.
4. Return locally: device_review_plan.json, hardware_report.json,
   review_manifest.json, all command logs, runtime_report.json, four
   mixed_*_report.json files and their twelve pose PNGs. Report import failures,
   missing expected CTEX formats, incomplete measurements and thermal throttling.
   Record actual formats, mip levels, payload and decode errors; report CPU/GPU
   frame p50/p95/p99/max and valid sample counts. Payload is not total VRAM.
5. The four passes alternate order (compressed/raw/raw/compressed); compare
   paired measurements and images, not a single headline FPS.

Target: {target}. The existing GPU probes require desktop Forward+.
Mobile target enables ETC2/ASTC alongside desktop S3TC/BPTC imports; this tests
mobile-format import availability only. It does NOT run on a phone, create
an APK/IPA, or establish mobile performance/export readiness. Actual device
testing requires compatible export templates, platform SDK/signing and a
mobile-specific executable probe. No SDK, template or device is installed or
accessed by this tool. No public upload is required.
"""


def prepare(quarantine, manifest_sha, output, target, *, project=PROJECT, godot="godot"):
    require(target in ("desktop","mobile"),"Explicit desktop or mobile target required")
    require(isinstance(godot,str) and 0<len(godot)<=1024 and "\x00" not in godot,
            "Invalid Godot executable")
    quarantine,project=Path(quarantine).absolute(),Path(project).absolute()
    safe_path(project/"project.godot",max_bytes=1024*1024)
    output=Path(output).absolute()
    require(not output.is_relative_to(quarantine) and not quarantine.is_relative_to(output),
            "Review output must be separate from quarantine")
    # stage_compressed_review requires .godot to exist. Create only this local
    # ignored directory for a fresh checkout; do not start an editor.
    base=project/".godot"
    require(output!=base and output.is_relative_to(base) and ".." not in output.parts,
            "Output must be a fresh descendant of recipient project .godot")
    require(not any(p.is_symlink() for p in (*output.parents,output)) and not output.exists(),
            "Unsafe or existing output")
    probe_paths={name:safe_path(project/"tests"/src,max_bytes=1024*1024)
                 for name,src in PROBES.items()}
    manifest=verify_quarantine(quarantine,manifest_sha)
    selected=manifest["selected"]
    require(len(selected)==18 and len({row["id"] for row in selected})==18,
            "Expected exact 18 material selection")
    ids=[row["id"] for row in selected]
    revisions={row["id"]:row["revision"] for row in selected}
    base.mkdir(exist_ok=True)
    fresh_output(output,project)
    report=stage(output,ids,target=="mobile",root=quarantine/"source",
                 project=project,revisions=revisions)
    try:
        actual=[{k:row[k] for k in ("id","revision","manifest_sha256","source_sha256")}
                for row in report["materials"]]
        require(actual==selected and report["expected_sidecar_count"]==72
                and report["desktop"] is True and report["mobile"]==(target=="mobile"),
                "Restaged selection mismatch")
        review=transfer._json_file(quarantine/transfer.REVIEW)
        original={row["id"]:row for row in review["materials"]}
        for row in report["materials"]:
            prior=original[row["id"]]
            require(all(row[k]==prior[k] for k in ("pattern","runtime_size","tile_meters","relief_m")),
                    "Restaged metric metadata mismatch")
            require(all(m["sha256"]==prior["maps"][k]["sha256"]
                        and sha(output/m["path"])==m["sha256"] for k,m in row["maps"].items()),
                    "Restaged map identity mismatch")
        probes={}
        for name,path in probe_paths.items():
            digest=sha(path)
            with (output/name).open("xb") as dst,path.open("rb") as src:
                shutil.copyfileobj(src,dst)
            require(sha(output/name)==digest,"Trusted probe changed")
            probes[name]=digest
        plan={"schema_version":1,"contract":"local-device-review-v1","target":target,
              "transfer_manifest_sha256":manifest_sha,"review_manifest_sha256":sha(output/"review_manifest.json"),
              "materials":actual,"expected_sidecar_count":72,
              "expected_import_file_count":sum(len(m["expected_import_files"])
                  for row in report["materials"] for m in row["maps"].values()),
              "probe_sha256":probes,"rights":transfer.RIGHTS,
              "commands":_commands(output,godot),"runtime_executed":False,
              "mobile_device_qualified":False}
        hardware={**HARDWARE_FIELDS,"local_python_platform":platform.system(),
                  "local_python_version":platform.python_version(),"target":target}
        for name,data in (("device_review_plan.json",transfer._json_bytes(plan)),
                          ("hardware_report.json",transfer._json_bytes(hardware)),
                          ("DEVICE_REVIEW.md",_readme(target,manifest_sha).encode())):
            with (output/name).open("xb") as f:f.write(data)
        return plan
    except Exception:
        shutil.rmtree(output)
        raise


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--quarantine",required=True,type=Path)
    parser.add_argument("--manifest-sha",required=True)
    parser.add_argument("--out",required=True,type=Path)
    parser.add_argument("--target",required=True,choices=("desktop","mobile"))
    parser.add_argument("--project",type=Path,default=PROJECT)
    parser.add_argument("--godot",default="godot")
    args=parser.parse_args()
    try:
        plan=prepare(args.quarantine,args.manifest_sha,args.out,args.target,
                     project=args.project,godot=args.godot)
        print(json.dumps({"output":str(args.out),"target":plan["target"],
                          "materials":len(plan["materials"]),
                          "expected_import_file_count":plan["expected_import_file_count"],
                          "review_manifest_sha256":plan["review_manifest_sha256"],
                          "runtime_executed":False},sort_keys=True))
    except (ValueError,OSError) as exc:
        parser.exit(1,str(exc)+"\n")


if __name__=="__main__":
    main()
