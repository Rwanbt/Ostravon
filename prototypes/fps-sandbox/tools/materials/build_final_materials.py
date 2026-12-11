#!/usr/bin/env python3
"""Complete pending catalogue candidates without altering existing recipe files."""
import argparse
import json
from pathlib import Path
import tempfile
import shutil
import numpy as np
from PIL import Image, __version__ as PIL_VERSION
from build_originals import ASSETS, SIZE, sha, save, resource
from build_extended_materials import gate, verify
from original_pbr import normal_from_height, seam_metrics
from final_material_recipes import SPECS, generate

TOOLS=("final_material_recipes.py","build_final_materials.py","original_recipes.py","original_pbr.py","build_originals.py")


def build(entry,source,runtime):
    key=entry["id"]
    seed,relief=SPECS[key]
    maps=generate(key,SIZE)
    for name,value in maps.items():
        save(source/(name+(".png" if name!="height" else "16.png")),value,16 if name=="height" else 8)
    with Image.open(source/"height16.png") as im:
        h=np.asarray(im,dtype=np.float32)/65535
    shutil.copyfile(source/"albedo.png",runtime/"albedo.png")
    save(runtime/"normal.png",normal_from_height(h,[entry["tile_meters"]]*2,relief)*.5+.5)
    save(runtime/"orm.png",np.stack([maps["ao"],maps["roughness"],maps["metallic"]],axis=-1))
    save(runtime/"depth.png",1-h)
    (runtime/"material.tres").write_text(resource(entry))
    metrics={}
    for name in ("albedo.png","normal.png","orm.png","depth.png"):
        with Image.open(runtime/name) as im:
            metrics[name]=seam_metrics(np.asarray(im,dtype=np.float32)/255)
    m={"schema_version":1,"id":key,"revision":1,"origin":"ostravon_procedural",
       "qualification":"candidate","source_license":"project-authored; distribution license pending maintainer review",
       "recipe":entry["recipe"],"recipe_version":1,"seed":seed,"resolution":[SIZE,SIZE],
       "tile_meters":[entry["tile_meters"]]*2,"relief_m":relief,"pattern":entry["pattern"],
       "normal_convention":"OpenGL +Y; image v down, tangent Y up",
       "height_convention":"0 low, 1 high; depth runtime inverted and quantized to 8 bits",
       "tool_versions":{"numpy":np.__version__,"pillow":PIL_VERSION},
       "recipe_hashes":{name:sha(Path(__file__).with_name(name)) for name in TOOLS},
       "source_files":{p.name:sha(p) for p in sorted(source.iterdir())},
       "runtime_files":{p.name:sha(p) for p in sorted(runtime.iterdir())},
       "seam_metrics":metrics,"provisional_seam_gate":gate(metrics)}
    (source/"manifest.json").write_text(json.dumps(m,indent=2,sort_keys=True)+"\n")
    return m


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--generate",action="store_true")
    parser.add_argument("--reproduce",action="store_true")
    args=parser.parse_args()
    path=ASSETS/"catalog.json"
    catalogue=json.loads(path.read_text())
    pending=0
    for entry in catalogue["materials"]:
        key=entry["id"]
        if key not in SPECS:continue
        proposed=dict(entry,visual_kind="original",recipe=key+"_v1",relief_m=SPECS[key][1])
        source,runtime=ASSETS/"source"/key,ASSETS/"library"/key
        if entry["visual_kind"]=="pending" and args.generate:
            if source.exists() or runtime.exists():raise ValueError("Existing output: "+key)
            with tempfile.TemporaryDirectory(dir=ASSETS/"source") as tmp:
                s,r=Path(tmp)/"source",Path(tmp)/"runtime";s.mkdir();r.mkdir()
                m=build(proposed,s,r)
                if not m["provisional_seam_gate"]:
                    print("FAIL seam gate, kept pending",key,m["seam_metrics"],flush=True);pending+=1;continue
                previous=path.read_bytes()
                try:
                    s.rename(source);r.rename(runtime)
                    entry.update(proposed)
                    path.write_text(json.dumps(catalogue,ensure_ascii=False,indent=2)+"\n")
                    verify(entry)
                except BaseException:
                    shutil.rmtree(source,ignore_errors=True);shutil.rmtree(runtime,ignore_errors=True)
                    path.write_bytes(previous)
                    raise
        if entry["visual_kind"]!="original":
            pending+=1;continue
        m=verify(entry)
        if args.reproduce:
            with tempfile.TemporaryDirectory() as tmp:
                s,r=Path(tmp)/"source",Path(tmp)/"runtime";s.mkdir();r.mkdir()
                new=build(entry,s,r)
                if any(new[k]!=m[k] for k in ("source_files","runtime_files","recipe_hashes")):
                    raise ValueError("Reproduction mismatch: "+key)
        metrics=[v for axes in m["seam_metrics"].values() for v in axes.values()]
        print("PASS",key,"value",round(max(v["ratio"] or 0 for v in metrics),3),
              "gradient",round(max(v["gradient_ratio"] or 0 for v in metrics),3),flush=True)
    return int(pending>0)


if __name__=="__main__":
    raise SystemExit(main())
