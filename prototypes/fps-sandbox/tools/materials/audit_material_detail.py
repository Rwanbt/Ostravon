#!/usr/bin/env python3
"""Measure source detail at physical scale; never classify photorealism.

A periodic 2x2 box pyramid is a diagnostic approximation, NOT Godot's
compressed mip chain. Native crops are displayed without interpolation.
"""
import argparse
import html
import json
from pathlib import Path
import numpy as np
from PIL import Image
from build_originals import ASSETS, PILOTS, sha
from original_recipes import srgb_to_linear, generate
from original_pbr import quantize


def luminance(rgb):
    return srgb_to_linear(np.asarray(rgb,dtype=np.float32)/255) @ np.array([.2126,.7152,.0722],dtype=np.float32)


def reduce_half(a):
    if a.ndim!=2 or a.shape[0]%2 or a.shape[1]%2:
        raise ValueError("Expected even single-channel raster")
    h,w=a.shape
    return a.reshape(h//2,2,w//2,2).mean(axis=(1,3))


def stats(a):
    if a.ndim!=2 or not np.isfinite(a).all():
        raise ValueError("Expected finite single-channel raster")
    gx=np.roll(a,-1,1)-a;gy=np.roll(a,-1,0)-a
    return {"rms_contrast":float(a.std()),"adjacent_rms_x":float(np.sqrt(np.mean(gx*gx))),
            "adjacent_rms_y":float(np.sqrt(np.mean(gy*gy))),
            "p95_abs_laplacian":float(np.percentile(np.abs(np.roll(a,-1,0)+np.roll(a,1,0)+np.roll(a,-1,1)+np.roll(a,1,1)-4*a),95))}


def inspect(rgb,tile_m):
    if not np.isfinite(tile_m) or tile_m<=0 or rgb.ndim!=3 or rgb.shape[2]!=3:
        raise ValueError("Invalid metric RGB input")
    a=luminance(rgb);out=[]
    for level in range(4):
        row={"level":level,"dimensions":list(a.shape[::-1]),"texels_per_m":a.shape[1]/tile_m,
             "mm_per_texel":1000*tile_m/a.shape[1],**stats(a)}
        if level<3:
            low=reduce_half(a)
            restored=low.repeat(2,0).repeat(2,1)
            row["removed_detail_rms"]=float(np.sqrt(np.mean((a-restored)**2)))
            a=low
        out.append(row)
    return out


def crop(im,size):
    x=(im.width-size)//2;y=(im.height-size)//2
    return im.crop((x,y,x+size,y+size))


def run(output,experiment=False):
    output=Path(output)
    if output.exists():
        raise ValueError("Output directory must be new")
    output.mkdir(parents=True)
    data={"schema_version":1,"qualification":"diagnostic_only","warning":"Source detail and simulated box reduction are not proof of realism or actual GPU filtering. Noise and sharp edges can raise every metric.","materials":{},"native_2k_experiments":{}}
    rows=[]
    for e in json.loads((ASSETS/"catalog.json").read_text())["materials"]:
        if e["visual_kind"]!="original":continue
        key=e["id"];folder=ASSETS/"library"/key
        manifest=json.loads((ASSETS/"source"/key/"manifest.json").read_text())
        paths={name:folder/name for name in ("albedo.png","normal.png","orm.png","depth.png")}
        for name,path in paths.items():
            if sha(path)!=manifest["runtime_files"][name]:
                raise ValueError("Changed original: "+str(path))
        with Image.open(paths["albedo.png"]) as im:
            rgb=np.asarray(im.convert("RGB"));levels=inspect(rgb,e["tile_meters"])
            if list(im.size)!=manifest["resolution"]:
                raise ValueError("Unexpected source resolution")
            c=crop(im.convert("RGB"),256);c.save(output/(key+"_native.png"))
        with Image.open(paths["normal.png"]) as im:
            crop(im.convert("RGB"),256).save(output/(key+"_normal.png"))
        data["materials"][key]={"tile_meters":e["tile_meters"],"pattern":e["pattern"],"source_sha256":manifest["runtime_files"]["albedo.png"],"albedo_pyramid":levels,
          "source_crop_pixels":[256,256],"crop_extent_m":e["tile_meters"]*256/rgb.shape[1]}
        rows.append((key,e["label"],levels[0]["texels_per_m"],levels[0]["mm_per_texel"],data["materials"][key]["crop_extent_m"]))
        if experiment and key in ("brick_red","plaster_aged"):
            maps=generate(e["recipe"],2048,PILOTS[key])
            native=Image.fromarray(quantize(maps["albedo"]))
            del maps
            native.save(output/(key+"_2k_albedo.png"))
            # Same physical window, 2K directly generated versus explicit
            # 2x bilinear enlargement of the 1K crop. No sharpen filter.
            native_crop=crop(native,512)
            old_crop=crop(Image.fromarray(rgb),256).resize((512,512),Image.Resampling.BILINEAR)
            native_crop.save(output/(key+"_2k_crop.png"));old_crop.save(output/(key+"_1k_enlarged_crop.png"))
            diff=luminance(np.asarray(native_crop))-luminance(np.asarray(old_crop))
            data["native_2k_experiments"][key]={"method":"same original procedural recipe evaluated at native 2048; no added source frequencies or external pixels","comparison":"same physical window; explicitly enlarged 1K crop vs native 2K crop","native_resolution":[2048,2048],"texels_per_m":2048/e["tile_meters"],"source_sha256":sha(output/(key+"_2k_albedo.png")),"linear_luma_difference_rms":float(np.sqrt(np.mean(diff*diff))),"native_crop_stats":stats(luminance(np.asarray(native_crop))),"enlarged_1k_crop_stats":stats(luminance(np.asarray(old_crop))),"runtime_promoted":False}
    page=['<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Ostravon — Audit de netteté</title><style>body{background:#151a20;color:#e9edf0;font:16px system-ui;margin:32px}p{max-width:900px;color:#b8c2c9}article{border-top:1px solid #48545e;padding:22px 0}.pair{display:flex;flex-wrap:wrap;gap:12px}figure{margin:0}img{display:block;max-width:none}figcaption{color:#c3cdd5;font-size:14px;padding-top:8px}a{color:#9ed2e1}</style><h1>Audit de netteté — sources originales</h1><p>Recadrages natifs de 256 × 256 pixels, sans redimensionnement CSS ni accentuation. La taille physique du recadrage varie avec la densité métrique. Les mesures de contraste et de gradients ne constituent pas une note de réalisme. Les mipmaps simulés ne sont pas ceux de Godot.</p><p><a href="detail-report.json">Mesures JSON</a></p>']
    for key,label,density,mm,extent in rows:
        page.append(f'<article><h2>{html.escape(label)}</h2><p>{density:.1f} texels/m · {mm:.3f} mm/texel · fenêtre {extent:.3f} m</p><div class="pair"><figure><img width="256" height="256" src="{key}_native.png"><figcaption>Albédo natif</figcaption></figure><figure><img width="256" height="256" src="{key}_normal.png"><figcaption>Normales natives</figcaption></figure></div></article>')
        if key in data["native_2k_experiments"]:
            page.append(f'<article><h3>Expérience 2K : même surface physique</h3><div class="pair"><figure><img width="512" height="512" src="{key}_1k_enlarged_crop.png"><figcaption>1K agrandi 2× (comparaison seulement)</figcaption></figure><figure><img width="512" height="512" src="{key}_2k_crop.png"><figcaption>2K calculé directement, candidat non promu</figcaption></figure></div></article>')
    (output/"detail-report.json").write_text(json.dumps(data,indent=2,sort_keys=True)+"\n")
    (output/"index.html").write_text("".join(page)+"</html>")
    print("AUDIT",len(rows),"original materials;",len(data["native_2k_experiments"]),"native 2K experiments")
    print(output.resolve())
    return data


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("output",type=Path);p.add_argument("--native-2k-experiment",action="store_true")
    args=p.parse_args();run(args.output,args.native_2k_experiment)
