"""Original metric running-bond stone paving, with periodic topology.

The layout is evaluated on an infinite staggered grid. Only stone attributes
wrap at the tile period. Shared joint geometry controls all PBR channels.
"""
import numpy as np
from original_recipes import smoothstep, pigment, mix

COLUMNS = 10
ROWS = 10
TILE_M = 1.6
PITCH = TILE_M / COLUMNS


def layout(u, v, warp_x=0.0, warp_y=0.0):
    """Return local coordinates and periodic stone IDs; no edge blending."""
    y = (v + warp_y / TILE_M) * ROWS + .5
    row = np.floor(y).astype(np.int32)
    x = (u + warp_x / TILE_M) * COLUMNS + .25 + (row % 2) * .5
    col = np.floor(x).astype(np.int32)
    return (x - col - .5) * PITCH, (y - row - .5) * PITCH, row % ROWS, col % COLUMNS


def cobble_v2(rng, u, v, n):
    # Subtle continuous deformations: the pose remains aligned and each row
    # retains its half-stone stagger. No arbitrary Voronoi polygons.
    lx, ly, row, col = layout(u, v, (n[9]-.5)*.004, (n[4]-.5)*.003)
    def per_stone(lo, hi):
        return rng.uniform(lo, hi, (ROWS, COLUMNS)).astype(np.float32)[row, col]

    tone = per_stone(0, 1)
    rounding = per_stone(.007, .013)
    width = per_stone(.069, .073)
    length = per_stone(.069, .073)
    elevation = per_stone(-.035, .035)
    tilt_x = per_stone(-.045, .045)
    tilt_y = per_stone(-.045, .045)
    # Rounded stone face, varied dimensions, irregular broken edges.
    qx = np.abs(lx) - (width - rounding)
    qy = np.abs(ly) - (length - rounding)
    d = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx,qy),0) - rounding
    d += (n[119]-.5)*.003 + np.maximum(n[55]-.64,0)*.009
    solid = 1-smoothstep(-.0015,.0015,d)
    bevel = 1-smoothstep(-.012,.0015,d)
    # 1.6 m / 1024 = 1.56 mm/texel. Avoid unresolved sub-texel joint geometry.
    mineral = .42*n[23]+.33*n[55]+.25*n[119]
    micro = .35*n[119]+.4*n[251]+.25*n[503]
    pits = smoothstep(.70,.92,n[251])*(.4+.6*n[503])
    stone = pigment([.28,.29,.29],[.52,.51,.48],np.clip(.47*tone+.53*mineral,0,1),micro)
    stone = mix(stone,[.49,.43,.35],smoothstep(.59,.83,mineral)*.24)
    stone *= 1-.12*pits[...,None]
    mortar = pigment([.24,.23,.21],[.38,.36,.33],n[119],n[503])
    color = mix(mortar,stone,solid)
    height = .14+.045*(n[251]-.5)+solid*(.36+.28*bevel+elevation+
        tilt_x*lx/PITCH+tilt_y*ly/PITCH+.11*(mineral-.5)+.055*(micro-.5)-.08*pits)
    roughness = .89+solid*(-.15+.12*micro+.04*pits)
    ao = .80+.19*bevel
    return color,height,roughness,ao,solid
