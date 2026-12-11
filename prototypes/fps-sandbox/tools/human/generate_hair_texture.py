"""Original deterministic strand coverage and shade texture (Pillow)."""

import argparse
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    rng = random.Random(9193)
    width,height = 256,512
    alpha = Image.new("L",(width,height))
    shade = Image.new("L",(width,height),160)
    a,s = ImageDraw.Draw(alpha),ImageDraw.Draw(shade)
    for index in range(24):
        x = 14+index*(width-28)/23+rng.uniform(-3,3)
        tip = rng.randint(310,510)
        shift = rng.uniform(-20,20)
        phase = rng.random()*math.tau
        points = [(x+shift*(y/height)**1.4+1.5*math.sin(y*.025+phase),y)
                  for y in range(0,tip,3)]
        radius = rng.randint(4,8)
        value = rng.randint(130,255)
        a.line(points,fill=255,width=radius)
        s.line(points,fill=value,width=radius)
        a.line(points[-12:],fill=180,width=max(1,radius//2))
    alpha = alpha.filter(ImageFilter.GaussianBlur(0.7))
    Image.merge("RGBA",(shade,shade,shade,alpha)).save(args.output/"strand_card.png",optimize=True)


if __name__ == "__main__":
    main()
