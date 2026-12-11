"""Original, periodic CPU prototypes: oak grain, denim twill and moulded rubber."""
import numpy as np
from original_recipes import grid, noise, smoothstep, pigment, mix

SPECS = {"wood_oak": (51521, .0015), "fabric_denim": (51522, .00055),
         "rubber_industrial": (51523, .006)}


def generate(key, size):
    rng = np.random.default_rng(SPECS[key][0])
    u, v = grid(size)
    broad = noise(rng, u, v, 7)
    medium = noise(rng, u, v, 37)
    fine = noise(rng, u, v, 211)
    grain = noise(rng, u, v, min(479, size // 2))
    if key == "wood_oak":
        # Longitudinal grain. Integral frequencies ensure wrap continuity.
        phase = u * 34 + .55 * np.sin(2*np.pi*v) + .4*broad
        rings = .5 + .5*np.cos(2*np.pi*phase)
        pores = smoothstep(.72,.93,rings) * smoothstep(.58,.85,medium)
        color = pigment([.29,.17,.085],[.67,.49,.30], .48*broad+.52*rings, grain)
        color *= 1-.22*pores[...,None]
        height = .5+.16*(rings-.5)+.07*(fine-.5)-.24*pores
        rough = .53+.20*medium+.13*pores
        ao = 1-.16*pores
        mask = pores
    elif key == "fabric_denim":
        # Continuous periodic approximation of 3/1 diagonal twill, not fibers.
        # 128 yarns per 100 mm swatch gives about 0.78 mm pitch.
        warp = .5+.5*np.cos(2*np.pi*u*128)
        weft = .5+.5*np.cos(2*np.pi*v*128)
        twill = smoothstep(-.30,.30,np.cos(2*np.pi*(u-v)*32)+.28)
        a = pigment([.07,.13,.22],[.17,.29,.43],fine,grain)
        b = pigment([.35,.38,.38],[.61,.64,.64],fine,grain)
        color = mix(b,a,twill)
        height = .23+.49*(warp*twill+weft*(1-twill))+.05*(grain-.5)
        rough = .77+.12*grain
        ao = .84+.15*np.maximum(warp,weft)
        mask = twill
    elif key == "rubber_industrial":
        # Raised rounded rectangular tread on an even staggered grid.
        # Continuous implicit lattice, no nearest-cell random discontinuity.
        rows = 20
        y = v*rows+.5
        row = np.floor(y)
        x = u*20+.25+.5*(row%2)
        lx,ly = np.abs(x-np.floor(x)-.5),np.abs(y-row-.5)
        qx,qy = lx-.27,ly-.28
        d = np.hypot(np.maximum(qx,0),np.maximum(qy,0))+np.minimum(np.maximum(qx,qy),0)-.09
        mask = 1-smoothstep(-.02,.04,d)
        bevel = 1-smoothstep(-.085,.04,d)
        color = pigment([.075,.079,.077],[.16,.17,.16],.6*broad+.4*mask,grain)
        height = .15+.55*bevel+.05*(fine-.5)
        rough = .66+.18*medium-.07*mask
        ao = .83+.16*bevel
    else:
        raise ValueError("Unknown material")
    maps = {k:np.clip(a,0,1) for k,a in {
        "albedo":color,"height":height,"roughness":rough,"ao":ao,
        "metallic":np.zeros_like(u),"mask":mask}.items()}
    # All channels share a cyclic phase. The chosen native 1K cuts avoid
    # crossing steep yarn/grain gradients at the wrap; no filtering or repaint.
    # This is a seam diagnostic improvement, not evidence of greater realism.
    cut = {"wood_oak": (28,147), "fabric_denim": (105,7)}.get(key,(0,0))
    shift = tuple(-round(x*size/1024) for x in cut)
    return {k:np.roll(a,shift,axis=(0,1)) for k,a in maps.items()}
