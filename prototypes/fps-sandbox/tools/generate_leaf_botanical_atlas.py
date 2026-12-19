#!/usr/bin/env python3
"""Deterministic original linear data atlas, no external assets or dependencies."""
import math
import struct
import zlib
from pathlib import Path

TILE = 256
PAD = 8
HEIGHT = 512
WIDTH = TILE * 4
TAU = math.tau


def clamp(value):
    return max(0.0, min(1.0, value))


def ridge(phase, width):
    return math.exp(-((phase - round(phase)) / width) ** 2)


def channels(family, u, v):
    x = abs(u - 0.5) * 2
    wave = math.sin(TAU * v * 1.7 + family)
    center = math.exp(-((u - 0.5) / 0.028) ** 2)
    if family < 2:
        # Longitudinal bundles, slight waviness and intercostal fibres.
        phase = u * (9 if family == 0 else 15) + 0.12 * wave
        vein = max(center, 0.62 * ridge(phase, 0.10))
        fine = ridge(phase * 3.0 + 0.12 * math.sin(v * 23), 0.13)
        height = 0.13 + 0.55 * vein + 0.12 * fine
        pigment = 0.48 + 0.15 * wave + 0.14 * vein
        wax = (0.25 if family == 0 else 0.13) + 0.20 * fine
    else:
        # Curving lateral ribs, secondary loops and finer reticulate pattern.
        phase = v * (7 if family == 2 else 9) - 0.95 * x - 0.40 * x * x
        lateral = ridge(phase + 0.08 * math.sin(v * 19 + x * 3), 0.10)
        cross = ridge(v * 16 + x * 5 + 0.20 * math.sin(x * 13 + v * 17), 0.095)
        loop = ridge(x * 6 - 0.45 * math.sin(phase * TAU), 0.11)
        vein = max(center, lateral * (0.80 - 0.26 * x), 0.26 * max(cross, loop))
        height = 0.15 + 0.58 * vein + 0.06 * cross
        pigment = 0.50 + 0.12 * math.sin(v * 21 + u * 11) + 0.14 * vein
        wax = (0.72 if family == 2 else 0.42) + 0.15 * math.sin(u * 27 + v * 15)
    mottling = math.sin(u * 31 + v * 17) * math.cos(u * 19 - v * 37)
    pigment += 0.09 * mottling
    return tuple(round(255 * clamp(k)) for k in (height, pigment, wax))


def generate():
    data = bytearray()
    for y in range(HEIGHT):
        data.append(0)
        v = clamp((y - PAD) / (HEIGHT - 2 * PAD - 1))
        for x in range(WIDTH):
            family, local = divmod(x, TILE)
            u = clamp((local - PAD) / (TILE - 2 * PAD - 1))
            data.extend(channels(family, u, v))
    def chunk(name, body):
        return struct.pack('>I', len(body)) + name + body + struct.pack('>I', zlib.crc32(name + body))
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', WIDTH, HEIGHT, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(data, 9)) + chunk(b'IEND', b''))


if __name__ == '__main__':
    target = Path(__file__).resolve().parents[1] / 'assets/materials/vegetation/botanical_data.png'
    target.write_bytes(generate())
    print(target)
