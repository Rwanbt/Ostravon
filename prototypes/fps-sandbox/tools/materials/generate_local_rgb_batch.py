#!/usr/bin/env python3
"""Offline FLUX.3 RGB source authoring. Outputs require human/visual review before PBR staging."""
import argparse
import hashlib
import json
from pathlib import Path
import sys
import time
import logging

# The prompts describe one raw swatch, never an asset board or a rendered object.
PROMPTS = {
    "concrete_rough": "Weathered rough cast concrete with exposed angular pale gray limestone and granite aggregate, sand-filled interstices, coarse pores, irregular small cavities, gray mineral cement matrix. Aggregate particles clearly distinct from smooth concrete.",
    "asphalt_road": "A close-range straight-down photograph of compacted dark anthracite asphalt road material, coarse angular gray and black crushed aggregate embedded in black bitumen, fine grain, dry, evenly distributed. No road markings or cracks.",
    "soil_dry": "Dry natural brown earth, crumbly clay and silt, small stones, fine dust and tiny irregular clods. No vegetation or large objects.",
    "rock_natural": "Flat exposed natural gray granite rock surface, fractured irregular mineral grains, subtle veins and fine erosion, muted gray and brown tones, no moss.",
    "sand_dry": "Dry fine warm beige quartz sand surface, evenly sized visible grains and subtle natural variation, flat packed sand without dunes or ripples.",
    "grass_ground": "Ground covered by sparse very short green and dry olive grasses among earth and tiny pebbles, overhead flat terrain surface, no tall vegetation.",
    "steel_corroded": "Bare gray steel with irregular red-brown and dark ochre iron oxide patches, patchy corrosion with exposed clean gray steel between them, small pits, no bolts or fabricated seams.",
    "aluminum_painted": "Intact industrial matte graphite-gray painted aluminum surface, subtly pebbled powder coat, very fine scratches, no exposed metal, no panel seams or markings.",
    "carbon_composite": "Black carbon fiber composite surface, consistent tiny diagonal twill weave under satin cured resin, visible interlaced fibers, uniform scale, subtle charcoal tones.",
    "technical_polymer": "Dark graphite engineering injection-molded polymer surface, fine uniform stippled micrograin, matte satin finish, subtle scuffing, no grooves or molded objects.",
    "wood_oak": "Unfinished natural oak wood surface, long parallel directional horizontal warm brown grain, fine pores and occasional subtle small knots, no planks or seams.",
    "leather": "Dark brown natural full-grain leather, fine irregular pores and subtle grain wrinkles, matte slightly worn surface, no stitching, seams or folds.",
    "fabric_technical": "Dark graphite technical woven nylon fabric, tight regular fine basket weave, distinct crossing fibers, matte, no stitching, logos or folds.",
}
PREFIX = "Single square flat orthographic material texture swatch, edge-to-edge surface only. "
SUFFIX = " Neutral uniform diffuse illumination. No directional lighting, shadows, text, borders, panels, diagrams, spheres, objects, perspective, or background. One continuous surface filling the entire square."

def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024*1024), b""):
            h.update(chunk)
    return h.hexdigest()

REFINEMENT_PROMPTS = {
    "asphalt_road": "A square crop of ordinary dense fine-grained asphalt wearing course, seen vertically from above. Thousands of tightly packed tiny angular crushed mineral particles in a continuous charcoal-black bitumen matrix. Mineral chips measure 2 to 6 millimeters within a 3 meter wide swatch. Small low-contrast gray speckles, uniformly compacted matte blacktop, no cobbles, no large pebbles, no outlines around stones, no cracks.",
    "aluminum_painted": "Flat opaque light cool gray industrial powder-coated aluminum, clean satin finish, extremely subtle orange-peel microtexture, near uniform light neutral gray pigment. No metallic flakes, exposed metal, panel edges or broad stains.",
    "technical_polymer": "Dark charcoal-black injection molded engineering plastic, fine isotropic matte stippled micrograin, very small irregular pores, a few subtle minute scuffs. Clearly darker and more diffuse than painted aluminum. No woven pattern, panel seams, bands or gradients.",
}

REALISM_PROMPTS = {
    "clay_plain": "Macro material photograph of an unglazed fired terracotta clay brick body, a single continuous clay surface without any brick outline, grout, edges or masonry pattern. Muted weathered ochre red and brown iron-rich clay, naturally mottled subtle mineral discoloration, tiny irregular sand grains, very fine pores and occasional minute pits. Field of view forty centimeters. Flat matte surface, no large fissures, no relief lighting. Photographic mineral texture, not decorative graphic, no repeated motifs.",
    "concrete_fine": "Photographic close crop of ordinary aged cement-rich concrete facade, field of view 1.2 metres. Fine muted warm gray mineral matrix, numerous pinholes only one to three millimeters, very subtle irregular fine aggregate embedded flush in cement, not exposed large gravel, no stones larger than 4 mm. Soft cloudy weathered patches, subtle neutral gray variation. Matte continuous surface, not terrazzo, not stucco decoration.",
    "concrete_cast": "Photographic flat continuous surface of weathered cast-in-place architectural concrete, 1.2 metre field of view, muted neutral gray slightly warm mineral cement paste, dispersed tiny casting air voids and small irregular pores, faint fine mineral speckles, soft nonperiodic gray discoloration. No large aggregate, no panel lines, tie holes, formwork grain, cracks, lettering or objects. Natural worn matte concrete, no artificial hard-edged patterns.",
    "mortar_lime": "Photographic macro surface of compacted aged lime cement mortar, a continuous flat gray beige mineral paste with very fine irregular embedded sand grains, tiny pores, subtle warm gray discoloration. Forty centimeter field of view. No brick, joints, edges, cracks, gravel, or outlines. Fine natural matte mineral surface, not polished stone.",
}
ALL_IDS = list(PROMPTS) + list(REALISM_PROMPTS)

def jobs(ids, seed, variant="initial"):
    prompts = {"initial": PROMPTS, "refinement": REFINEMENT_PROMPTS, "realism": REALISM_PROMPTS}[variant]
    if any(mid not in prompts for mid in ids):
        raise ValueError("Material unavailable in selected prompt variant")
    return [{"id": mid, "seed": seed+ALL_IDS.index(mid), "prompt": PREFIX+prompts[mid]+SUFFIX, "prompt_variant":variant} for mid in ids]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ids", nargs="+", choices=ALL_IDS)
    parser.add_argument("--comfy", type=Path)
    parser.add_argument("--model-root", type=Path)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--size", type=int, default=1152, choices=[1088,1120,1152,1216,1280])
    parser.add_argument("--steps", type=int, default=8, choices=range(4,33))
    parser.add_argument("--seed", type=int, default=20261212)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--variant", choices=["initial","refinement","realism"], default="initial")
    args = parser.parse_args()
    if len(set(args.ids)) != len(args.ids) or not 0 <= args.seed < 2**63-20:
        parser.error("Unique ids and bounded nonnegative seed required")
    planned = jobs(args.ids, args.seed,args.variant)
    if args.dry_run:
        print(json.dumps(planned,indent=2)); return
    if not all((args.comfy,args.model_root,args.out)):
        parser.error("--comfy, --model-root and --out are required for inference")
    comfy, modelroot, out = [x.resolve() for x in (args.comfy,args.model_root,args.out)]
    if not (comfy/"nodes.py").is_file() or not (comfy/"comfy").is_dir():
        raise ValueError("Existing ComfyUI installation required")
    names = {
        "diffusion_models":"flux3-image-klein-int8-convrot.safetensors",
        "text_encoders":"flux3/qwen3vl_4b_int8_convrot.safetensors",
        "vae":"klein4b/flux2-vae.safetensors",
    }
    models = {k:modelroot/k/v for k,v in names.items()}
    for p in models.values():
        if not p.is_file(): raise FileNotFoundError(p)
    out.mkdir(parents=True,exist_ok=True)
    for j in planned:
        if any((out/(j["id"]+ext)).exists() for ext in (".png",".json",".png.tmp",".json.tmp")):
            raise FileExistsError("Output already exists: "+j["id"])
    logging.basicConfig(level=logging.INFO,format="%(levelname)s %(message)s")
    # Import installed ComfyUI directly without starting a server, modifying config, or downloading models.
    sys.path.insert(0,str(comfy))
    sys.argv = [sys.argv[0],"--disable-auto-launch","--offline"]
    import comfy.options
    comfy.options.enable_args_parsing()
    import folder_paths
    for k in names:
        folder_paths.add_model_folder_path(k,str(modelroot/k),is_default=True)
    import torch
    import numpy as np
    from PIL import Image
    import nodes
    import comfy.model_management
    import gc
    if not torch.cuda.is_available():
        raise RuntimeError("CUDA required; no silent CPU fallback")
    print("LOAD text encoder",flush=True)
    clip = nodes.CLIPLoader().load_clip(names["text_encoders"],"flux3")[0]
    # Encode all prompts first to avoid swapping the text encoder and diffusion
    # weights between every image. Conditioning tensors reside on CPU.
    conditions = {}
    for j in planned:
        print("ENCODE",j["id"],flush=True)
        with torch.inference_mode():
            encoded = nodes.CLIPTextEncode().encode(clip,j["prompt"])[0]
            conditions[j["id"]] = [[x.detach().cpu(), metadata] for x,metadata in encoded]
    del encoded, clip
    comfy.model_management.unload_all_models()
    gc.collect()
    comfy.model_management.soft_empty_cache()
    print("LOAD diffusion model",flush=True)
    model = nodes.UNETLoader().load_unet(names["diffusion_models"],"default")[0]
    print("LOAD VAE",flush=True)
    vae = nodes.VAELoader().load_vae(names["vae"])[0]
    for j in planned:
        start=time.monotonic()
        print("GENERATE",j["id"],flush=True)
        with torch.inference_mode():
            positive=conditions.pop(j["id"])
            latent={"samples":torch.zeros((1,128,args.size//16,args.size//16))}
            result=nodes.KSampler().sample(model,j["seed"],args.steps,1.0,"euler","simple",positive,positive,latent,1.0)[0]
            pixels=nodes.VAEDecode().decode(vae,result)[0]
            if tuple(pixels.shape)!=(1,args.size,args.size,3) or not torch.isfinite(pixels).all():
                raise RuntimeError("Invalid generated image")
            rgb=np.rint(pixels[0].detach().cpu().numpy().clip(0,1)*255).astype(np.uint8)
        if rgb.std()<2:
            raise RuntimeError("Degenerate image")
        image=out/(j["id"]+".png")
        tmp=out/(j["id"]+".png.tmp")
        Image.fromarray(rgb,"RGB").save(tmp,format="PNG")
        tmp.rename(image)
        report={**j,"origin":"local FLUX.3 generated RGB; visual and rights review pending",
            "model_files":{k:{"name":v,"bytes":models[k].stat().st_size} for k,v in names.items()},
            "size":[args.size,args.size],"steps":args.steps,"cfg":1.0,"sampler":"euler","scheduler":"simple",
            "source_sha256":sha(image),"elapsed_seconds":round(time.monotonic()-start,3),
            "torch":torch.__version__,"adapter":torch.cuda.get_device_name(0),"review_status":"unreviewed"}
        tmp=out/(j["id"]+".json.tmp")
        tmp.write_text(json.dumps(report,indent=2)+"\n")
        tmp.rename(out/(j["id"]+".json"))
        print("SAVED",j["id"],report["source_sha256"],report["elapsed_seconds"],flush=True)

if __name__=="__main__":
    main()
