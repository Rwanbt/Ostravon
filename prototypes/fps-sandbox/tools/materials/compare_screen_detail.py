#!/usr/bin/env python3
"""Compare matched render ablations. Not a realism or aliasing score."""
import argparse
import json
from pathlib import Path
import numpy as np
from PIL import Image
from audit_material_detail import luminance
from build_originals import sha

VIEWS = ("near", "mid", "far", "grazing")
MODES = ("import_aniso", "import_trilinear", "import_no_mip", "raw_aniso")
MATERIALS = ("brick_red", "cobble_stone", "plaster_aged")


def crop_pixels(path, resolution):
    with Image.open(path) as im:
        if list(im.size) != resolution:
            raise ValueError(f"Unexpected capture resolution: {path}")
        w,h=im.size
        # Central 40% of view: stays on the plane in all prescribed views.
        return np.asarray(im.convert("RGB").crop((w*3//10,h*3//10,w*7//10,h*7//10))).copy()


def contrast(rgb):
    a=luminance(rgb)
    if a.ndim!=2 or min(a.shape)<2:
        raise ValueError("Invalid crop")
    return {"rms_luma":float(a.std()),"mean_luma":float(a.mean()),
            "gradient_x_rms":float(np.sqrt(np.mean(np.diff(a,axis=1)**2))),
            "gradient_y_rms":float(np.sqrt(np.mean(np.diff(a,axis=0)**2)))}


def compare(a,b):
    if a.shape!=b.shape:
        raise ValueError("Matched dimensions required")
    x,y=luminance(a),luminance(b)
    return {"linear_luma_rmse":float(np.sqrt(np.mean((x-y)**2))),
            "mean_abs_rgb_8bit":np.mean(np.abs(a.astype(np.float32)-b.astype(np.float32)),axis=(0,1)).tolist()}


def run(folder):
    folder=Path(folder)
    meta=json.loads((folder/"cases.json").read_text())
    res=meta["resolution"]
    if res!=[640,360] or meta.get("viewport_scale")!=1.0 or meta.get("taa") is not False:
        raise ValueError("Unexpected capture settings")
    records={c["id"]:c for c in meta["cases"]}
    expected={f"{key}_{view}_{mode}" for key in MATERIALS for view in VIEWS for mode in MODES}
    expected|={f"{key}_near_pbr_lit_{light}" for key in MATERIALS for light in range(3)}
    expected|={f"{key}_grazing_{mode}_shift" for key in MATERIALS for mode in ("import_aniso","import_no_mip")}
    selected=meta.get("selected_material","")
    if selected:
        if selected not in MATERIALS:raise ValueError("Unknown selected material")
        expected={k for k in expected if k.startswith(selected+"_")}
    if not records or len(records)!=len(meta["cases"]) or not set(records)<=expected:
        raise ValueError("Unexpected or duplicated capture matrix")
    if meta.get("complete") is True and set(records)!=expected:
        raise ValueError("Manifest claims completeness but captures missing")
    meta["missing_cases"]=sorted(expected-set(records))
    images={}
    for key,c in records.items():
        path=folder/(key+".png")
        a=crop_pixels(path,res)
        images[key]=a
        c["roi_metrics"]=contrast(a)
        digest=sha(path)
        if c.get("sha256") and c["sha256"]!=digest:raise ValueError("Capture hash mismatch: "+key)
        c["sha256"]=digest
    comparisons={}
    for key in MATERIALS:
        for view in VIEWS:
            p=f"{key}_{view}_"
            if p+"import_aniso" not in images:continue
            baseline=images[p+"import_aniso"]
            for mode in MODES[1:]:
                if p+mode in images:comparisons[p+mode]=compare(baseline,images[p+mode])
        for light in (1,2):
            a,b=f"{key}_near_pbr_lit_0",f"{key}_near_pbr_lit_{light}"
            if a in images and b in images:comparisons[f"{key}_light_{light}"]=compare(images[a],images[b])
        for mode in ("import_aniso","import_no_mip"):
            p=f"{key}_grazing_{mode}"
            if p in images and p+"_shift" in images:comparisons[p+"_shift"]=compare(images[p],images[p+"_shift"])
    meta["roi"]="central 40% of image, 256 x 144 px; excludes plane silhouettes"
    meta["comparisons"]=comparisons
    meta["warning"]="Matched images, not a realism or aliasing score. No-mip bypass is a diagnostic only. Raw/import contrast includes mip generation differences. Shift comparisons include genuine scene motion. Software rendering does not establish hardware performance."
    (folder/"comparison.json").write_text(json.dumps(meta,indent=2,sort_keys=True)+"\n")
    page=['<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Ostravon — Diagnostic du rendu</title><style>body{background:#151a20;color:#e8edf0;font:16px system-ui;margin:28px}p{max-width:950px;color:#c0cbd2}section{border-top:1px solid #48545e;padding:20px 0}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(300px,1fr));gap:12px}figure{margin:0}img{width:100%;height:auto;display:block}figcaption{padding:7px 0;color:#c0cbd2}a{color:#9ed2e1}</style><h1>Diagnostic du rendu — filtres et lumière</h1><p>Captures Godot 640 × 360, à réglages identiques entre variantes. Cliquer pour ouvrir la vraie capture à sa taille native. Les variantes sans mipmaps servent uniquement à isoler leur effet. Le bruit et le scintillement ne sont pas un gain de réalisme.</p><p><a href="comparison.json">Données et empreintes</a></p>']
    labels={"import_aniso":"Import anisotrope","import_trilinear":"Import trilinéaire","import_no_mip":"Import sans mipmaps (diagnostic)","raw_aniso":"PNG non compressé + mipmaps générées"}
    for key in MATERIALS:
        if not any(k.startswith(key+'_') for k in records):continue
        page.append(f'<section><h2>{key}</h2>')
        for view in VIEWS:
            p=f"{key}_{view}_"
            if p+"import_aniso" not in records:continue
            c=records[p+"import_aniso"]
            page.append(f'<h3>{view} — {c["distance_m"]} m / {c["angle_deg"]}°</h3><div class="grid">')
            for mode in MODES:
                if p+mode not in records:continue
                name=p+mode+".png"
                page.append(f'<figure><a href="{name}"><img loading="lazy" src="{name}"></a><figcaption>{labels[mode]}</figcaption></figure>')
            page.append("</div>")
        page.append('<h3>Éclairage PBR — même position</h3><div class="grid">')
        for light,label in enumerate(("Direct","Couvert","Intérieur")):
            if f"{key}_near_pbr_lit_{light}" not in records:continue
            name=f"{key}_near_pbr_lit_{light}.png"
            page.append(f'<figure><a href="{name}"><img loading="lazy" src="{name}"></a><figcaption>{label}</figcaption></figure>')
        page.append("</div></section>")
    (folder/"index.html").write_text("".join(page)+"</html>")
    print("Validated",len(records),"captures;",len(comparisons),"matched comparisons")
    for key in MATERIALS:
        p=key+"_grazing_"
        if p+MODES[1] in comparisons:print(key,"grazing RMSE tri/no mip/raw",*[round(comparisons[p+m]["linear_luma_rmse"],5) if p+m in comparisons else None for m in MODES[1:]])
    return meta


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("folder",type=Path)
    run(p.parse_args().folder)
