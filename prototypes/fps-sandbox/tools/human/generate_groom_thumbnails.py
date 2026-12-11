"""Build a thumbnail atlas from the real, fixed-size Groom Lab captures."""
import argparse
from pathlib import Path
from PIL import Image, ImageOps

CELL = 80
COUNTS = (10, 7, 6)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('captures', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--types', action='store_true', help='Use the ten texture reference captures')
    args = parser.parse_args()
    if args.types:
        atlas = Image.new('RGB',(CELL*10,CELL),'#202b34')
        for column in range(10):
            with Image.open(args.captures / f'type-{column:02d}.png') as capture:
                if capture.size != (1280,720):
                    raise ValueError('Expected a 1280x720 Groom Lab capture')
                atlas.paste(ImageOps.fit(capture.convert('RGB').crop((735,95,1015,375)),(CELL,CELL),Image.Resampling.LANCZOS),(column*CELL,0))
        args.output.parent.mkdir(parents=True,exist_ok=True)
        atlas.save(args.output,optimize=True)
        return
    atlas = Image.new('RGB', (CELL * max(COUNTS), CELL * len(COUNTS)), '#202b34')
    for row, count in enumerate(COUNTS):
        for column in range(count):
            with Image.open(args.captures / f'{row+13}-{column+1:02d}.png') as capture:
                if capture.size != (1280,720):
                    raise ValueError('Expected a 1280x720 Groom Lab capture')
                # Different crops prioritize silhouette vs facial hair detail.
                box = (696,60,1060,424) if row == 0 else (755,195,1005,445)
                thumb = ImageOps.fit(capture.convert('RGB').crop(box),(CELL,CELL),Image.Resampling.LANCZOS)
                atlas.paste(thumb,(column*CELL,row*CELL))
    args.output.parent.mkdir(parents=True,exist_ok=True)
    atlas.save(args.output,optimize=True)


if __name__ == '__main__':
    main()
