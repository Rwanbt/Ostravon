"""Periodic masonry relief study. No external pixels or measured scan.

The fixed running bond is retained; dimensions, corner losses and crown vary
per element. All channels use one analytic distance field. The shape stays
strictly inside its own cell, including the antialias transition.
"""
import numpy as np
from original_recipes import fields, smoothstep, pigment, mix
from structured_pavers import layout as paving_layout
from original_pbr import quantize, normal_from_height

SPECS = {
    "cobble_stone": (10, 10, .16, .16, .018, 28720),
    "brick_red": (8, 20, .20, .08, .012, 17322),
}
TILE_M = 1.6


def geometry(mid, u, v, strength=1.0):
    if mid not in SPECS or not np.isfinite(strength) or not 0 <= strength <= 1:
        raise ValueError("Invalid relief recipe")
    cols, rows, pitch_x, pitch_y, relief, seed = SPECS[mid]
    rng = np.random.default_rng(seed)
    n = fields(rng, u, v)
    if mid == "cobble_stone":
        lx, ly, row, col = paving_layout(u, v)
    else:
        yy = v * rows
        row = np.floor(yy).astype(np.int32)
        xx = u * cols + (row % 2)*.5
        col = np.floor(xx).astype(np.int32)
        lx, ly = (xx-col-.5)*pitch_x, (yy-row-.5)*pitch_y
        row, col = row % rows, col % cols

    def attr(lo, hi):
        return rng.uniform(lo, hi, (rows, cols))[row, col]

    stone = mid == "cobble_stone"
    # Small element shifts and rotations. All visible geometry is also clipped
    # by a fixed protected joint corridor, so neighbours cannot overlap.
    shift_x = strength*attr(-.003, .003)
    shift_y = strength*attr(-.002, .002)
    theta = strength*attr(-.055, .055)
    x0, y0 = lx-shift_x, ly-shift_y
    x = x0*np.cos(theta)+y0*np.sin(theta)
    y = -x0*np.sin(theta)+y0*np.cos(theta)
    hw = (.071 if stone else .094) + strength*attr(-.005, .003)
    hh = (.071 if stone else .034) + strength*attr(-.004, .002)
    radius = (.010 if stone else .0035) + strength*attr(-.002, .006)
    qx, qy = np.abs(x)-(hw-radius), np.abs(y)-(hh-radius)
    dist = np.hypot(np.maximum(qx,0),np.maximum(qy,0))+np.minimum(np.maximum(qx,qy),0)-radius
    # Two local fractures, with different corner locations and bounded size.
    # A fracture subtracts material rather than painting a dark spot.
    for _ in range(2):
        sx = np.where(attr(0,1)<.5,-1.,1.)
        sy = np.where(attr(0,1)<.5,-1.,1.)
        cx = sx*(hw-attr(0,.004))
        cy = sy*(hh-attr(0,.003))
        rx = attr(.004,.012 if stone else .009)
        ry = attr(.003,.010 if stone else .007)
        cut = (1-np.hypot((x-cx)/rx,(y-cy)/ry))*np.minimum(rx,ry)
        active = attr(0,1)<.65
        dist = np.maximum(dist, np.where(active,cut*strength-(1-strength)*.025,-.025))
    dist += strength*((n[119]-.5)*.002+np.maximum(n[55]-.64,0)*.006)
    # Reserve a 10 mm cell-boundary corridor before antialiasing.
    # This leaves a resolved mortar core even at 1K when deriving normals.
    corridor = np.maximum(np.abs(lx)-(pitch_x*.5-.005),
                          np.abs(ly)-(pitch_y*.5-.005))
    dist = np.maximum(dist,corridor)
    solid = 1-smoothstep(-.0012,.0012,dist)
    bevel_width = (.009 if stone else .006)+strength*attr(-.003,.004)
    # smoothstep supports per-pixel lower bounds, continuous at each edge.
    bevel = 1-smoothstep(-bevel_width,.0012,dist)
    elevation = strength*attr(-.07,.07)
    tx,ty = strength*attr(-.07,.07),strength*attr(-.07,.07)
    crown = strength*attr(.015,.10)*(1-np.clip((x/hw)**2+(y/hh)**2,0,1))
    pores = smoothstep(.72,.93,n[251])*(.45+.55*n[503])
    grain = .45*n[119]+.35*n[251]+.20*n[503]
    floor = .12+.035*(n[251]-.5)
    height = floor+solid*(.36+.26*bevel+elevation+tx*x/pitch_x+ty*y/pitch_y+crown+.07*(grain-.5)-.065*pores)
    tone = np.clip(.55*attr(0,1)+.45*n[23],0,1)
    face = pigment([.28,.29,.29] if stone else [.29,.115,.065],
                   [.52,.51,.48] if stone else [.62,.31,.17],tone,grain)
    # Colour is material variation, not baked directional lighting.
    mortar = pigment([.24,.23,.21],[.38,.36,.33],n[119],n[503])
    color = mix(mortar,face,solid)
    roughness = .89+solid*(-.15+.12*grain+.04*pores)
    ao = .80+.19*bevel
    return color,height,roughness,ao,solid,dist


def compute(mid, size=1024, strength=1.0, rows=64):
    if size not in (64,128,256,512,1024,2048) or not 1<=rows<=128:
        raise ValueError("Unsupported raster size or block size")
    axis=(np.arange(size,dtype=np.float64)+.5)/size
    albedo=np.empty((size,size,3),np.uint8)
    height=np.empty((size,size),np.uint16)
    orm=np.empty_like(albedo); mask=np.empty((size,size),np.uint8)
    for start in range(0,size,rows):
        end=min(start+rows,size)
        u,v=np.meshgrid(axis,axis[start:end])
        c,h,r,a,s,_=geometry(mid,u,v,strength)
        albedo[start:end]=quantize(c)
        height[start:end]=quantize(h,16)
        mask[start:end]=quantize(s)
        orm[start:end,:,0]=quantize(a)
        orm[start:end,:,1]=quantize(r)
        orm[start:end,:,2]=0
    h=height.astype(np.float32)/65535
    normal=quantize(normal_from_height(h,[TILE_M,TILE_M],SPECS[mid][4])*.5+.5)
    return {"albedo.png":albedo,"height16.png":height,"mask.png":mask,
            "orm.png":orm,"normal.png":normal,"depth.png":quantize(1-h)}
