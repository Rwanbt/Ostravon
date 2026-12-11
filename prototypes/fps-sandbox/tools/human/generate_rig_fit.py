"""Export MPFB's joint helper locations before helper stripping.

The joint positions are affine combinations of the same morph endpoints
used by the runtime body. The orientation policy is applied in Godot.
"""
import argparse
import json
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
from export_foundation import services, collect_shapes, activate


def convert(v):
    return [float(v[0]), float(v[2]), -float(v[1])]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--foundation", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    foundation = json.loads(args.foundation.read_text())
    human, target, root = services()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    body = human.create_human(mask_helpers=False, feet_on_ground=False)
    neutral, shapes = collect_shapes(body, human, target, root)
    assert list(shapes) == foundation["morph_names"]
    definition = json.loads((root/"data/rigs/standard/rig.game_engine.json").read_text())
    groups = {g.index:g.name for g in body.vertex_groups if "joint" in g.name}
    vertices = {name:[] for name in groups.values()}
    for v in body.data.vertices:
        for g in v.groups:
            if g.group in groups:
                vertices[groups[g.group]].append(v.index)
    def endpoint(info, points):
        if info["strategy"] == "CUBE":
            indices = vertices[info["cube_name"]]
        elif info["strategy"] == "MEAN":
            indices = info["vertex_indices"]
        else:
            raise RuntimeError(info)
        return points[indices].mean(axis=0) + np.asarray(info.get("offset",[0,0,0]))
    def endpoints(points):
        return np.array([[endpoint(info[k],points) for k in ("head","tail")] for info in definition.values()])
    base = endpoints(neutral)
    activate(body)
    rig = human.add_builtin_rig(body,"game_engine")
    error = max(np.linalg.norm(base[i, j]-np.asarray(getattr(rig.data.bones[name],key)))
                for i,name in enumerate(definition) for j,key in enumerate(("head_local","tail_local")))
    if error > 0.00005:
        raise RuntimeError(f"MPFB neutral mismatch {error}")
    body_group = body.vertex_groups["body"].index
    keep = [v.index for v in body.data.vertices if any(g.group==body_group and g.weight>0 for g in v.groups)]
    # Keep every vertex that could be the lowest under the additive morph
    # model: interval bounds, not a single guessed foot vertex.
    ys = neutral[keep,2]
    deltas = np.array([points[keep,2]-ys for points in shapes.values()])
    low, high = ys.copy(), ys.copy()
    for i,name in enumerate(shapes):
        if name.endswith("_min"):
            continue
        previous = list(shapes).index(name[:-4]+"_min") if name[:-4]+"_min" in shapes else None
        a = deltas[previous] if previous is not None else np.zeros_like(ys)
        b = deltas[i]
        low += np.minimum(0,np.minimum(a,b))
        high += np.maximum(0,np.maximum(a,b))
    candidates = np.flatnonzero(low<=high.min()+0.00001)
    ground = float(ys.min())
    data = {"schema":1,"foundation_sha256":foundation["glb_sha256"],"bones":list(definition),
            "base":[[convert(v-np.array([0,0,ground])) for v in pair] for pair in base],
            "morphs":{}, "ground_base":[round(float(ys[i]-ground),8) for i in candidates],
            "ground_morphs":{}, "neutral_fit_error_m":float(error)}
    for i,(name,points) in enumerate(shapes.items()):
        diff = endpoints(points)-base
        data["morphs"][name]=[[[round(x,8) for x in convert(v)] for v in pair] for pair in diff]
        delta = deltas[i,candidates]
        if np.max(np.abs(delta))>1e-8:
            data["ground_morphs"][name]=[round(float(x),8) for x in delta]
    args.output.write_text(json.dumps(data,separators=(",",":"))+"\n")
    print("Bone landmarks",len(base),"morphs",len(shapes),"ground candidates",len(candidates),
          "MPFB neutral error",error,"bytes",args.output.stat().st_size)


if __name__=="__main__":
    main()
