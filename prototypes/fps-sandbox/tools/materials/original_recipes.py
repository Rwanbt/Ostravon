"""Original, periodic CPU material recipes. No external image inputs or model weights."""
import numpy as np

RECIPE_VERSION = 1


def smoothstep(lo, hi, value):
    t = np.clip((value - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def grid(size):
    axis = (np.arange(size, dtype=np.float32) + 0.5) / size
    return np.meshgrid(axis, axis)


def noise(rng, u, v, frequency):
    """Toroidal cubic interpolation, sampled at pixel centres."""
    lattice = rng.random((frequency, frequency), dtype=np.float32)
    x, y = u * frequency, v * frequency
    ix, iy = np.floor(x).astype(np.int32), np.floor(y).astype(np.int32)
    fx, fy = x - ix, y - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = lattice[iy % frequency, ix % frequency]
    b = lattice[iy % frequency, (ix + 1) % frequency]
    c = lattice[(iy + 1) % frequency, ix % frequency]
    d = lattice[(iy + 1) % frequency, (ix + 1) % frequency]
    return ((a * (1-fx) + b*fx)*(1-fy) + (c*(1-fx) + d*fx)*fy).astype(np.float32)


def fields(rng, u, v):
    return {f: noise(rng, u, v, f) for f in (4, 9, 23, 55, 119, 251, 503)}


def mix(a, b, weight):
    return np.asarray(a) * (1 - weight[..., None]) + np.asarray(b) * weight[..., None]


def srgb_to_linear(rgb):
    rgb = np.asarray(rgb, dtype=np.float32)
    return np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(rgb):
    rgb = np.clip(rgb, 0, 1)
    return np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * rgb ** (1 / 2.4) - 0.055)


def pigment(a, b, weight, fine):
    linear = mix(srgb_to_linear(a), srgb_to_linear(b), weight)
    return linear_to_srgb(linear * (0.78 + 0.44 * fine[..., None]))


def brick(rng, u, v, n):
    # 8 by 20 bricks, 200 x 80 mm module at 1.6 m; even row count closes stagger.
    columns, rows = 8, 20
    y = v * rows
    row = np.floor(y).astype(np.int32)
    x = u * columns + (row % 2) * 0.5
    col = np.floor(x).astype(np.int32) % columns
    palette = rng.random((rows, columns), dtype=np.float32)
    tone = palette[row % rows, col]
    lx, ly = (x - np.floor(x) - .5) * .2, (y-row-.5)*.08
    # Roughened rounded rectangle in metre units, with strictly periodic chipping.
    qx, qy = np.abs(lx)-.091, np.abs(ly)-.031
    distance = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - .003
    distance += (n[119]-.5)*.003 + np.maximum(n[55]-.64, 0)*.013
    solid = 1 - smoothstep(-.001, .002, distance)
    bevel = 1 - smoothstep(-.009, .0005, distance)
    pores = smoothstep(.72, .94, n[251]) * (.45 + .55*n[503])
    brick_color = pigment([.29,.115,.065],[.62,.31,.17], np.clip(tone*.55+n[23]*.25+n[55]*.2,0,1),n[503])
    mineral = smoothstep(.55,.83,n[23]*.55+n[119]*.45)
    brick_color = mix(brick_color, [.56,.38,.28], mineral*.32)
    brick_color *= (1-.18*pores[...,None])
    mortar = pigment([.27,.25,.22],[.47,.43,.36],n[55],n[503])
    color = mix(mortar, brick_color, solid)
    height = .12 + .04*(n[251]-.5) + solid*(.48 + .27*bevel + .12*(n[55]-.5) - .12*pores)
    roughness = .86 + solid*(-.13+.14*n[119])
    ao = .77 + .22*bevel
    return color, height, roughness, ao, solid


def cobble(rng, u, v, n):
    # Jittered periodic Voronoi centres, exact metric distances across the torus.
    columns, rows = 9, 10
    cx = rng.uniform(.26,.74,(rows,columns)).astype(np.float32)
    cy = rng.uniform(.26,.74,(rows,columns)).astype(np.float32)
    tone_table = rng.random((rows,columns),dtype=np.float32)
    x,y=u*columns,v*rows
    ix,iy=np.floor(x).astype(np.int32),np.floor(y).astype(np.int32)
    best=np.full_like(u,np.inf); second=best.copy()
    bx=np.zeros_like(u); by=bx.copy(); sx=bx.copy(); sy=bx.copy(); tone=bx.copy()
    for dy in (-2,-1,0,1,2):
        for dx in (-2,-1,0,1,2):
            col,row=(ix+dx)%columns,(iy+dy)%rows
            vx=(ix+dx+cx[row,col]-x)*(1.6/columns)
            vy=(iy+dy+cy[row,col]-y)*(1.6/rows)
            d=vx*vx+vy*vy
            first=d<best
            runner=(~first)&(d<second)
            sx=np.where(first,bx,np.where(runner,vx,sx))
            sy=np.where(first,by,np.where(runner,vy,sy))
            second=np.where(first,best,np.where(runner,d,second))
            bx=np.where(first,vx,bx); by=np.where(first,vy,by)
            tone=np.where(first,tone_table[row,col],tone)
            best=np.minimum(d,best)
    edge=(second-best)/(2*np.maximum(np.hypot(bx-sx,by-sy),1e-6))
    edge += (n[119]-.5)*.0035 + (n[55]-.5)*.004
    solid=smoothstep(.002,.006,edge)
    bevel=smoothstep(.004,.020,edge)
    pits=smoothstep(.72,.93,n[251])*.10
    stone=pigment([.22,.235,.24],[.55,.53,.49],np.clip(tone*.55+n[23]*.25+n[55]*.2,0,1),n[503])
    stone=mix(stone,[.42,.39,.33],smoothstep(.59,.82,n[55])*.24)
    mortar=pigment([.21,.19,.16],[.37,.34,.29],n[119],n[503])
    color=mix(mortar,stone,solid)
    height=.12+.05*(n[251]-.5)+solid*(.36+.30*bevel+.18*tone+.12*(n[55]-.5)-pits)
    roughness=.91-solid*(.14-.09*n[119])
    ao=.76+.24*bevel
    return color,height,roughness,ao,solid


def plaster(rng, u, v, n):
    patches=smoothstep(.32,.68,n[9]*.4+n[23]*.6)
    grain=n[119]*.4+n[251]*.35+n[503]*.25
    pits=smoothstep(.72,.91,n[251])*(.3+.7*n[503])
    flaking=smoothstep(.65,.82,n[23]*.65+n[55]*.35)
    color=pigment([.42,.40,.36],[.74,.71,.64],patches,grain)
    color=mix(color,[.46,.42,.34],flaking*.45)
    color*=1-.15*pits[...,None]
    height=.48+.22*(n[55]-.5)+.19*(grain-.5)-.16*pits-.16*flaking
    roughness=.72+.18*grain+.04*flaking
    ao=1-.08*pits
    return color,height,roughness,ao,flaking


def structured_cobble(rng, u, v, n):
    # Lazy import keeps the shared procedural primitives independent of recipes.
    from structured_pavers import cobble_v2
    return cobble_v2(rng, u, v, n)


RECIPES = {"aged_brick_v1": brick, "cobble_v1": cobble, "cobble_v2": structured_cobble,
           "plaster_v1": plaster}


def generate(recipe, size, seed):
    rng=np.random.default_rng(seed)
    u,v=grid(size)
    color,height,roughness,ao,mask=RECIPES[recipe](rng,u,v,fields(rng,u,v))
    return {"albedo":np.clip(color,0,1), "height":np.clip(height,0,1),
            "roughness":np.clip(roughness,0,1),"ao":np.clip(ao,0,1),
            "metallic":np.zeros_like(u),"mask":np.clip(mask,0,1)}
