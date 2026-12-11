#!/usr/bin/env python3
"""Experimental organic-only preparation of a user-authored image.

The input is copied exactly, never modified. The output is an albedo candidate,
not a complete PBR master; geometry/semantic maps must be supplied separately.
"""
import argparse
import hashlib
import json
from pathlib import Path
import tempfile
import shutil
import numpy as np
from PIL import Image
from original_pbr import periodic_organic_albedo, seam_metrics, quantize


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def prepare(source, destination, origin, rights, strength, overlap):
    if not source.is_file() or destination.exists():
        raise ValueError("Source must exist and destination must be new")
    if not origin.strip() or not rights.strip() or not 0 <= strength <= 1 or not .03 <= overlap <= .25:
        raise ValueError("Invalid provenance or correction parameters")
    with Image.open(source) as image:
        if image.mode != "RGB" or image.width != image.height or not 128 <= image.width <= 4096:
            raise ValueError("Expected an RGB square 128–4096 px image, with no alpha or embedded layout")
        # This first implementation requires already-normalized sRGB input.
        if image.info.get("icc_profile"):
            raise ValueError("Convert the input ICC profile to untagged sRGB before processing")
        rgb=np.asarray(image,dtype=np.float32)/255
    prepared=periodic_organic_albedo(rgb,strength,overlap)
    destination.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        folder=Path(tmp)/"candidate";folder.mkdir()
        original=folder/("original"+source.suffix.lower())
        shutil.copyfile(source,original)
        output=folder/"albedo_candidate.png"
        Image.fromarray(quantize(prepared)).save(output)
        processed=np.asarray(Image.open(output),dtype=np.float32)/255
        data={"schema_version":1,"status":"candidate","pattern":"organic",
              "origin_declared":origin,"rights_declared":rights,
              "warning":"Operator declaration only; no rights or artistic qualification implied.",
              "strength":strength,"overlap":overlap,
              "source":{"file":original.name,"sha256":sha(original)},
              "candidate":{"file":output.name,"sha256":sha(output)},
              "metrics_before":seam_metrics(rgb),"metrics_after":seam_metrics(processed)}
        (folder/"manifest.json").write_text(json.dumps(data,indent=2)+"\n")
        folder.rename(destination)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path)
    parser.add_argument("destination",type=Path)
    parser.add_argument("--origin",required=True,help="Exact authoring workflow/prompt/seed if known")
    parser.add_argument("--rights",required=True,help="Source and model rights declaration; review separately")
    parser.add_argument("--strength",type=float,default=.85)
    parser.add_argument("--overlap",type=float,default=.12)
    parser.add_argument("--confirm-original",action="store_true",required=True)
    args=parser.parse_args()
    prepare(args.source,args.destination,args.origin,args.rights,args.strength,args.overlap)


if __name__=="__main__":
    main()
