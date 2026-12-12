"""Display-space shadow A/B with an off-repeat control; Pillow only.
This is not calibrated opacity, and full-frame MAE dilutes small hair effects.
"""
import argparse
import json
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageStat


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--input', type=Path, required=True)
    p.add_argument('--sheet', type=Path, required=True)
    a = p.parse_args()
    manifest = json.loads((a.input/'shadow-studio-review.json').read_text())
    pairs = [(light, view) for light in (1, 3) for view in ('front', 'left', 'back')]
    rows = []
    sheet = Image.new('RGB', (1260, len(pairs)*410), (24,24,24))
    draw = ImageDraw.Draw(sheet)
    for index, (light, view) in enumerate(pairs):
        def load(condition):
            with Image.open(a.input/f'light-{light}-{view}-{condition}.png') as im:
                if list(im.size) != manifest['size']:
                    raise ValueError('Unmatched capture size')
                return im.convert('RGB')
        base = load('off')
        row = {'light': light, 'view': view}
        for condition in ('direct','proxy','repeat'):
            im = load(condition)
            delta = ImageChops.difference(base, im)
            row[condition] = {'rgb_mae': sum(ImageStat.Stat(delta).mean)/3,
                              'luma_darkening': ImageStat.Stat(base.convert('L')).mean[0]-ImageStat.Stat(im.convert('L')).mean[0]}
        row['exact_off_repeat'] = row['repeat']['rgb_mae']==0.0
        rows.append(row)
        for col, (label, condition) in enumerate([('Sans ombres cheveux','off'),('Rubans - ombres directes','direct'),('Proxy tubes','proxy')]):
            im = load(condition).crop((180,15,618,425))
            im.thumbnail((420,385))
            x, y = col*420, index*410
            sheet.paste(im,(x+(420-im.width)//2,y+24))
            draw.text((x+8,y+6),f'{light} / {view.upper()} | {label}',fill='white')
    a.sheet.parent.mkdir(parents=True,exist_ok=True)
    sheet.save(a.sheet,quality=90,optimize=True)
    report={'rows':rows,'limits':'Display-space full-frame RGB MAE and signed luma change. Nonidentical off-repeat pairs are inconclusive; no physical shadow transmittance or gameplay qualification.'}
    (a.input/'shadow-comparison.json').write_text(json.dumps(report,indent=2))
    print(json.dumps(report))

if __name__=='__main__':
    main()
