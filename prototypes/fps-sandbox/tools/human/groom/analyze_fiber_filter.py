#!/usr/bin/env python3
"""Measure a fixed-camera subpixel translation sequence (requires Pillow).
Metrics are image-space proxies, not a reconstruction of true optical coverage.
"""
import argparse
import json
from pathlib import Path
from statistics import mean
from PIL import Image, ImageChops, ImageStat


def luma(path):
    with Image.open(path) as im:
        return im.convert("L")


def rms(a, b):
    return ImageStat.Stat(ImageChops.difference(a, b)).rms[0]


def aligned(image, roi, displacement):
    x, y, w, h = roi
    # Positive camera h_offset shifts the image left.
    return image.transform((w, h), Image.Transform.AFFINE,
                           (1, 0, x-displacement, 0, 1, y),
                           resample=Image.Resampling.BILINEAR)


def analyze(folder, record):
    name = f"{record['view'].lower()}-{record['mode']}"
    images = [luma(folder/f"{name}-{i:02d}.png") for i in range(record["frames"])]
    roi = record["roi"]
    step = record["step_px"]
    frames = [aligned(im, roi, i*step) for i, im in enumerate(images)]
    # At integer pixel offsets, no interpolation is involved. Check the
    # expected sign of the physical camera translation against its inverse.
    forward = rms(frames[0], frames[4])
    reverse = rms(frames[0], aligned(images[4], roi, -4*step))
    settled = aligned(luma(folder/f"{name}-settled.png"), roi,
                      (len(images)-1)*step)
    detail = mean(rms(im.crop((0, 0, im.width-1, im.height)),
                      im.crop((1, 0, im.width, im.height))) for im in frames)
    return dict(view=record["view"], mode=record["mode"],
                residual_rms=mean(rms(a,b) for a,b in zip(frames,frames[1:])),
                integer_phase_rms=mean(rms(frames[i],frames[i+4])
                                       for i in range(len(frames)-4)),
                alignment_forward_rms=forward, alignment_reverse_rms=reverse,
                settled_delta_rms=rms(frames[-1],settled),
                detail_gradient_rms=detail,
                mean_luma=mean(ImageStat.Stat(im).mean[0] for im in frames),
                gpu_ms_snapshot=record["gpu_ms_p50"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    folder = parser.parse_args().folder
    manifest = json.loads((folder/"filter-review.json").read_text())
    metrics = [analyze(folder, r) for r in manifest["records"]]
    (folder/"filter-metrics.json").write_text(json.dumps(metrics,indent=2)+"\n")
    for row in metrics:
        print(json.dumps(row))


if __name__ == "__main__":
    main()
