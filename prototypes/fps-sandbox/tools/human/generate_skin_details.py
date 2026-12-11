"""Reproduce the original procedural skin detail maps for the HM08 UV atlas.

Requires Pillow. MPFB's CC0 anatomical masks are used as source data.
Coordinates below refer to the 1024-pixel reference UV atlas, not world space.
"""

import argparse
import hashlib
import json
import math
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps


SIZE = 2048
SEED = 73191


def load_mask(path, name):
    return Image.open(path / name).convert("L").resize((SIZE, SIZE), Image.Resampling.LANCZOS)


def ellipse(draw, x, y, rx, ry, value):
    s = SIZE / 1024
    draw.ellipse(((x-rx)*s, (y-ry)*s, (x+rx)*s, (y+ry)*s), fill=value)


def line(draw, points, width, value):
    s = SIZE / 1024
    draw.line([(round(x*s), round(y*s)) for x, y in points],
              fill=value, width=max(1, round(width*s)), joint="curve")


def gaussian(x, y, cx, cy, sx, sy):
    return math.exp(-0.5 * (((x-cx)/sx)**2 + ((y-cy)/sy)**2))


def mask_maps(source):
    face = load_mask(source, "mpfb_face.jpg")
    lips = ImageChops.multiply(load_mask(source, "mpfb_lips.jpg"), face)
    eyelids = ImageChops.multiply(load_mask(source, "mpfb_eyelids.jpg"), face)
    flush = Image.new("L", (SIZE, SIZE))
    d = ImageDraw.Draw(flush)
    for y in (475, 585):
        ellipse(d, 895, y, 35, 29, 230)
    ellipse(d, 900, 530, 22, 23, 140)
    flush = ImageChops.multiply(flush.filter(ImageFilter.GaussianBlur(25)), face)
    return Image.merge("RGBA", (lips, face, flush, eyelids))


def freckle_map(rng):
    result = Image.new("L", (SIZE, SIZE))
    d = ImageDraw.Draw(result)
    for _ in range(1200):
        x, y = rng.uniform(853, 937), rng.uniform(440, 620)
        p = max(gaussian(x,y,895,480,19,24),
                gaussian(x,y,895,580,19,24),
                0.8*gaussian(x,y,892,530,16,24))
        if rng.random() > p * 0.48:
            continue
        r = rng.uniform(0.35, 1.65)
        ellipse(d, x, y, r, r*rng.uniform(0.7,1.3), rng.randint(55, 215))
    return result.filter(ImageFilter.GaussianBlur(0.6))


def wrinkle_map(rng):
    result = Image.new("L", (SIZE, SIZE))
    d = ImageDraw.Draw(result)
    # Forehead: curved transverse creases; the head UV is rotated 90 degrees.
    for i in range(5):
        x = 790 + i*10
        points = [(x+7*((y-530)/75)**2+1.4*math.sin(y*0.095+i),
                   y) for y in range(466+i*3, 595-i*3)]
        line(d, points, rng.uniform(0.6, 1.4), rng.randint(75, 155))
    # Crow's feet, under-eye folds, and nasolabial contours.
    for side in (-1, 1):
        cy = 530 + side*50
        for i in range(3):
            line(d, [(865,cy+side*10), (874+i*4,cy+side*(21+i*4)),
                     (882+i*4,cy+side*(33+i*5))], 0.75, 120-i*20)
            line(d, [(874+i*3,cy-side*16), (880+i*3,cy),
                     (875+i*3,cy+side*17)], 0.7, 85-i*12)
        line(d, [(896,530+side*15),(911,530+side*24),
                 (931,530+side*31),(950,530+side*35)], 1.1, 140)
    return result.filter(ImageFilter.GaussianBlur(0.8))


def random_height(rng):
    # Reproducible band-limited texture; not a measured skin scan.
    n = 1024
    fine = Image.frombytes("L", (n, n), rng.randbytes(n*n))
    coarse = Image.frombytes("L", (128,128), rng.randbytes(128*128))
    coarse = coarse.resize((n,n), Image.Resampling.BICUBIC)
    return Image.blend(fine.filter(ImageFilter.GaussianBlur(0.7)), coarse, 0.28)


def normal_map(height, strength):
    w, h = height.size
    pixels = height.load()
    buf = bytearray(w*h*3)
    for y in range(h):
        for x in range(w):
            dx = (pixels[(x+1)%w,y]-pixels[(x-1)%w,y])*strength/255
            dy = (pixels[x,(y+1)%h]-pixels[x,(y-1)%h])*strength/255
            inv = 1/math.sqrt(1+dx*dx+dy*dy)
            i = (y*w+x)*3
            buf[i:i+3] = bytes((round(127.5*(1-dx*inv)),
                                 round(127.5*(1+dy*inv)), round(127.5*(1+inv))))
    return Image.frombytes("RGB", (w,h), bytes(buf))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--mpfb-textures", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    rng = random.Random(SEED)
    masks = mask_maps(args.mpfb_textures)
    freckles = ImageChops.multiply(freckle_map(rng), masks.getchannel("G"))
    wrinkles = ImageChops.multiply(wrinkle_map(rng), masks.getchannel("G"))
    height = random_height(rng)
    # Use a lower-frequency independently tiled texture for subtle roughness variation.
    mottling = Image.frombytes("L", (64,64), rng.randbytes(64*64)).resize(
        (SIZE,SIZE), Image.Resampling.BICUBIC)
    micro = height.resize((SIZE,SIZE), Image.Resampling.BICUBIC)
    maps = {
        "skin_regions.png": masks,
        "skin_details.png": Image.merge("RGBA", (freckles, wrinkles, mottling, micro)),
        "skin_pore_normal.png": normal_map(height, 1.7),
        "skin_wrinkle_normal.png": normal_map(ImageOps.invert(wrinkles).resize(
            (1024,1024), Image.Resampling.LANCZOS), 2.4),
    }
    manifest = {"schema": 1, "seed": SEED, "uv_atlas": "MPFB HM08", "maps": {},
                "source_masks": {}, "license": "CC0-1.0",
                "limitations": "Procedural detail approximations, not measured PBR scans."}
    for name in ("mpfb_face.jpg","mpfb_lips.jpg","mpfb_eyelids.jpg"):
        manifest["source_masks"][name] = hashlib.sha256(
            (args.mpfb_textures/name).read_bytes()).hexdigest()
    for name, image in maps.items():
        target = args.output/name
        image.save(target, optimize=True)
        manifest["maps"][name] = {"size": list(image.size),
                                 "sha256": hashlib.sha256(target.read_bytes()).hexdigest()}
    (args.output/"skin_detail_manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print(json.dumps(manifest,indent=2))


if __name__ == "__main__":
    main()
