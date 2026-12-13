"""Periodic original candidate recipes for the extended material catalogue.

No external pixels, physically declared but art-directed map estimates.
"""
import numpy as np
from original_recipes import grid, noise, smoothstep, pigment, mix

# Relief amplitude in metres. The existing catalogue owns scale and surface ID.
SPECS = {
    "concrete_smooth": (51511, .002),
    "concrete_rough": (51512, .007),
    "asphalt_road": (51513, .008),
    "steel_plate": (51514, .0005),
    "steel_corroded": (51515, .003),
    "soil_dry": (51516, .025),
    "gravel_ground": (51517, .035),
    "rock_natural": (51518, .035),
    "sand_dry": (51519, .012),
    "grass_ground": (51520, .018),
}


def aggregate(rng, u, v, count):
    """Toroidal scattered grains, independent of any architectural grid."""
    cx=rng.uniform(.15,.85,(count,count)).astype(np.float32)
    cy=rng.uniform(.15,.85,(count,count)).astype(np.float32)
    tones=rng.random((count,count),dtype=np.float32)
    x,y=u*count,v*count
    ix,iy=np.floor(x).astype(np.int32),np.floor(y).astype(np.int32)
    nearest=np.full_like(u,np.inf); tone=np.zeros_like(u)
    for dy in (-1,0,1):
        for dx in (-1,0,1):
            row,col=(iy+dy)%count,(ix+dx)%count
            dist=(ix+dx+cx[row,col]-x)**2+(iy+dy+cy[row,col]-y)**2
            better=dist<nearest
            tone=np.where(better,tones[row,col],tone)
            nearest=np.minimum(nearest,dist)
    return np.sqrt(nearest),tone


def generate_extended(key, size):
    rng=np.random.default_rng(SPECS[key][0])
    u,v=grid(size)
    broad=noise(rng,u,v,5)
    patch=noise(rng,u,v,17)
    medium=noise(rng,u,v,71)
    fine=noise(rng,u,v,233)
    grain=noise(rng,u,v,479)
    metal=np.zeros_like(u)
    if key in ("concrete_smooth","concrete_rough"):
        rough=key=="concrete_rough"
        pores=smoothstep(.70,.94,fine)*(.6+.4*grain)
        material=.55*broad+.45*patch
        color=pigment([.32,.32,.30],[.65,.64,.59],material,grain)
        color*=1-(.24 if rough else .13)*pores[...,None]
        height=.52+(.24 if rough else .08)*(medium-.5)+.12*(fine-.5)-(.32 if rough else .18)*pores
        roughness=.67+(.14 if rough else .08)*medium+.08*pores
        ao=1-.18*pores
        mask=pores
    elif key in ("asphalt_road","gravel_ground"):
        count={"asphalt_road":83,"gravel_ground":49}[key]
        dist,tone=aggregate(rng,u,v,count)
        stones=(1-smoothstep(.24,.48,dist+(fine-.5)*.11))
        if key=="asphalt_road":
            floor=pigment([.10,.10,.10],[.24,.24,.23],broad,grain)
            pebble=pigment([.18,.18,.17],[.39,.38,.35],tone,grain)
            height=.32+.44*stones+.10*(fine-.5)
        elif key=="gravel_ground":
            floor=pigment([.23,.20,.17],[.38,.35,.30],patch,grain)
            pebble=pigment([.28,.27,.25],[.63,.60,.55],tone,grain)
            height=.18+stones*(.42+.26*tone)+.12*(medium-.5)
        color=mix(floor,pebble,stones)
        roughness=.91-.13*stones+.04*grain
        ao=.78+.22*stones
        mask=stones
    elif key=="soil_dry":
        # Smooth periodic clods instead of nearest-cell tone discontinuities.
        clods=smoothstep(.35,.8,.65*medium+.35*fine)
        pores=smoothstep(.72,.93,fine)*(.45+.55*grain)
        color=pigment([.19,.12,.075],[.45,.31,.19],.45*broad+.35*patch+.2*clods,grain)
        color*=1-.15*pores[...,None]
        height=.39+.29*clods+.17*(fine-.5)-.12*pores
        roughness=.85+.10*grain
        ao=.87+.13*clods
        mask=clods
    elif key=="grass_ground":
        # Ground-cover prototype (not blades or vegetation geometry).
        vegetation=smoothstep(.27,.72,.55*patch+.45*medium)
        soil=pigment([.19,.13,.08],[.39,.28,.18],broad,grain)
        grass=pigment([.15,.22,.07],[.41,.48,.18],.65*medium+.35*fine,grain)
        color=mix(soil,grass,vegetation)
        height=.40+.24*vegetation+.20*(fine-.5)
        roughness=.84+.12*grain
        ao=.9+.1*medium
        mask=vegetation
    elif key in ("steel_plate","steel_corroded"):
        # Integer-frequency periodic directional brushing, no random UV rotation.
        scratch=.5+.5*np.sin(2*np.pi*(v*137+0.13*np.sin(2*np.pi*u*3)))
        brush=.64*scratch+.36*fine
        base=pigment([.36,.38,.39],[.57,.59,.60],.6*broad+.4*patch,brush)
        if key=="steel_plate":
            color=base
            height=.5+.12*(brush-.5)
            roughness=.27+.24*brush
            metal=np.ones_like(u)
            ao=np.ones_like(u)
            mask=brush
        else:
            oxide=smoothstep(.43,.64,.52*broad+.34*patch+.14*medium)
            rust=pigment([.25,.085,.025],[.61,.27,.09],.55*patch+.45*medium,grain)
            color=mix(base,rust,oxide)
            height=.48+.10*(brush-.5)+oxide*(.12+.20*(medium-.5)+.13*(fine-.5))
            roughness=.30+.12*brush+.43*oxide
            metal=1-oxide
            ao=1-.12*oxide*(1-fine)
            mask=oxide
    elif key=="rock_natural":
        strata=.5+.5*np.sin(2*np.pi*(v*13+u*2+1.6*patch))
        ridge=np.abs(strata*2-1)
        color=pigment([.24,.25,.24],[.55,.55,.51],.45*broad+.25*ridge+.30*medium,grain)
        height=.45+.36*(ridge-.5)+.22*(patch-.5)+.16*(fine-.5)
        roughness=.72+.20*medium
        ao=.85+.15*ridge
        mask=ridge
    elif key=="sand_dry":
        ripples=.5+.5*np.sin(2*np.pi*(v*14+u*2+.6*patch))
        color=pigment([.52,.40,.25],[.75,.65,.46],.55*broad+.45*patch,grain)
        height=.46+.23*(ripples-.5)+.18*(fine-.5)
        roughness=.87+.08*medium
        ao=.93+.07*ripples
        mask=ripples
    else:
        raise ValueError("Unknown extended material")
    return {"albedo":np.clip(color,0,1),"height":np.clip(height,0,1),
            "roughness":np.clip(roughness,0,1),"ao":np.clip(ao,0,1),
            "metallic":np.clip(metal,0,1),"mask":np.clip(mask,0,1)}
