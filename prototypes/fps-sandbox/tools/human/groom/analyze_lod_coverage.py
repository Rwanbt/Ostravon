"""Compare rendered LODs with matched full-density and bare-body images.
Measures display-space RGB residual, not optical depth or perceived realism.
The reference-effect mask and normalization remain fixed across candidates.
Requires Pillow, no external assets or changes to source renders.
"""
import argparse
import json
from pathlib import Path
from PIL import Image, ImageChops, ImageStat, ImageDraw


def maximum_channel(im):
    r, g, b = im.split()
    return ImageChops.lighter(ImageChops.lighter(r, g), b)


def difference(a, b):
    return ImageChops.difference(a, b)


def sum_rgb(im, mask=None):
    return sum(ImageStat.Stat(im, mask=mask).sum)


def compare(bare, reference, candidates):
    if bare.size != reference.size or any(im.size != reference.size for im in candidates.values()):
        raise ValueError('Unmatched image dimensions')
    signal = difference(reference, bare)
    norm = sum_rgb(signal)
    mask = maximum_channel(signal).point(lambda v: 255 if v > 8 else 0)
    pixels = mask.histogram()[255]
    if norm <= 0 or pixels <= 0:
        raise ValueError('Empty reference effect')
    outside = ImageChops.invert(mask)
    rows = {}
    for key, candidate in candidates.items():
        error = difference(candidate, reference)
        effect = difference(candidate, bare)
        rows[key] = {
            'normalized_full_frame_rgb_error': sum_rgb(error) / norm,
            'reference_roi_mae_8bit': sum_rgb(error, mask)/(3*pixels),
            'outside_reference_roi_error_over_signal': sum_rgb(error, outside)/norm,
            'relative_effect_sum': sum_rgb(effect)/norm,
        }
    return {'size': list(reference.size), 'reference_effect_pixels': pixels, 'reference_effect_bounds': list(mask.getbbox()), 'reference_effect_sum': norm, 'conditions': rows}


def main():
    p = argparse.ArgumentParser(); p.add_argument('--input', type=Path, required=True); p.add_argument('--sheet', type=Path, required=True); p.add_argument('--selection', action='store_true', help='Compare coverage-aware selection instead of volume'); a = p.parse_args()
    rows = []
    views = ('front','left','back','top') if a.selection else ('front','left')
    pairs = [(distance,view) for distance in (95,210) for view in views]
    key = 'candidate' if a.selection else 'volume'
    label = 'LOD couverture' if a.selection else 'LOD + volume'
    sheet = Image.new('RGB',(960,len(pairs)*276),(24,24,24)); draw = ImageDraw.Draw(sheet)
    for index,(distance,view) in enumerate(pairs):
        def load(condition):
            with Image.open(a.input/f'{distance}-{view}-{condition}.png') as im:
                return im.convert('RGB')
        bare, ref = load('bare'), load('reference')
        candidates = {condition:load(condition) for condition in ('reduced',key)}
        row = compare(bare,ref,candidates); row.update(distance_m=distance/100,view=view); rows.append(row)
        # Same crop for each condition. Integer nearest zoom for subpixel
        # artefacts; this is deliberately not the actual displayed size.
        x0,y0,x1,y1=row['reference_effect_bounds']; cx=(x0+x1)//2;cy=(y0+y1)//2
        crop_size=max(x1-x0,y1-y0)+16; crop_size=max(32,crop_size)
        zoom=max(1,min(4,240//crop_size)); crop_size=min(crop_size,240)
        box=(cx-crop_size//2,cy-crop_size//2,cx-crop_size//2+crop_size,cy-crop_size//2+crop_size)
        for col,(caption,im) in enumerate([('100 %',ref),('LOD nu',candidates['reduced']),(label,candidates[key])]):
            tile=im.crop(box).resize((crop_size*zoom,crop_size*zoom),Image.Resampling.NEAREST)
            x=col*320; y=index*276
            sheet.paste(tile,(x+(320-tile.width)//2,y+26+(240-tile.height)//2)); draw.text((x+10,y+6),f'{distance/100:.2f}m {view.upper()} | {caption} | x{zoom}',fill='white')
    a.sheet.parent.mkdir(parents=True,exist_ok=True); sheet.save(a.sheet,quality=92,optimize=True)
    report={'rows':rows,'limits':'Matched display-space RGB differences, fixed reference effect mask max channel >8. Bare includes same root backing. Crop zoom for inspection only; not optical-depth or perceptual validation.'}
    (a.input/'coverage-comparison.json').write_text(json.dumps(report,indent=2)); print(json.dumps(report))

if __name__=='__main__': main()
