"""Periodic artistic refinement of existing RGB-derived maps, never a physical scan."""
from dataclasses import dataclass

import numpy as np

from prepare_generated_plaster import linear, srgb, wrap_blur, quantize, normal_from_height
from prepare_organic_rgb import PROFILES as ORGANIC
from prepare_terrain_rgb import PROFILES as TERRAIN
from prepare_equipment_rgb import PROFILES as EQUIPMENT


@dataclass(frozen=True)
class Policy:
    broad_strength: float
    max_gain: float
    outline_lift: float = 0.
    height_scale: float = 1.
    rust_desaturation: float = 0.


# Gain is bounded in linear light. Broad corrections retain local grain and hue.
POLICIES = {
    "asphalt_road": Policy(.30,.14,.40,.65),
    "soil_dry": Policy(.60,.24),
    "rock_natural": Policy(.48,.22),
    "sand_dry": Policy(.68,.24),
    "grass_ground": Policy(.42,.18),
    "concrete_rough": Policy(.32,.14,0.,.90),
    "concrete_smooth": Policy(.25,.12),
    "steel_corroded": Policy(.20,.10,rust_desaturation=.32),
    "leather": Policy(.20,.10),
}
METRIC_PROFILES = {mid: profile[:2] for group in (ORGANIC,TERRAIN,EQUIPMENT)
                   for mid, profile in group.items() if mid in POLICIES}
MAPS = {"albedo.png","normal.png","orm.png","height16.png","depth.png"}
LUMA = np.array([.2126,.7152,.0722],dtype=np.float32)


def validate_maps(maps):
    if set(maps)!=MAPS or not all(isinstance(v,np.ndarray) for v in maps.values()):
        raise ValueError("Expected five parent map arrays")
    height = maps["height16.png"]
    if height.ndim!=2 or height.shape[0]!=height.shape[1] or not 128<=height.shape[0]<=2048:
        raise ValueError("Expected bounded square parent maps")
    size = height.shape[0]
    for name,value in maps.items():
        dtype = np.uint16 if name=="height16.png" else np.uint8
        shape = (size,size) if name in ("height16.png","depth.png") else (size,size,3)
        if value.shape!=shape or value.dtype!=dtype:
            raise ValueError("Invalid parent map: "+name)
    return size


def correct_broad(rgb, policy, size):
    lum = rgb @ LUMA
    # Two circular box passes approximate a gentle low-pass; support scales
    # with tile resolution, so grain-scale contrast is not a correction target.
    radius = max(4, round(size/16))
    broad = wrap_blur(wrap_blur(lum,radius),radius)
    target = float(np.mean(broad,dtype=np.float64))
    gain = 1 + np.clip(policy.broad_strength*(target-broad)/np.maximum(broad,.025),
                       -policy.max_gain,policy.max_gain)
    return np.clip(rgb*gain[:,:,None],0,1)


def lift_outlines(rgb, strength, size):
    lum = rgb @ LUMA
    neighbourhood = wrap_blur(lum,max(1,round(size/170)))
    deficit = np.maximum(neighbourhood-lum,0)
    # Only lift dark local deviations. The absolute and relative limits protect
    # dark bitumen from turning into a uniformly gray surface.
    lift = np.minimum(strength*deficit,np.minimum(.025,.35*lum))
    gain = 1+lift/np.maximum(lum,.002)
    return np.clip(rgb*gain[:,:,None],0,1)


def moderate_rust(rgb, orm, strength):
    # Use the parent's artist-assigned oxidation mask. Never infer a new
    # metallic region from the adjusted color or modify the ORM itself.
    rust = 1-orm[:,:,2].astype(np.float32)/255
    lum = rgb @ LUMA
    return rgb + strength*rust[:,:,None]*(lum[:,:,None]-rgb)


def refine(mid, maps):
    """Return independent arrays; preserve ORM, update metric normal/depth with height."""
    if mid not in POLICIES:
        raise ValueError("Unsupported refinement material: "+str(mid))
    size = validate_maps(maps)
    policy = POLICIES[mid]
    result = {name:value.copy() for name,value in maps.items()}
    rgb = linear(maps["albedo.png"].astype(np.float32)/255)
    rgb = correct_broad(rgb,policy,size)
    if policy.outline_lift:
        rgb = lift_outlines(rgb,policy.outline_lift,size)
    if policy.rust_desaturation:
        rgb = moderate_rust(rgb,maps["orm.png"],policy.rust_desaturation)
    result["albedo.png"] = quantize(srgb(rgb))
    if policy.height_scale!=1:
        tile,relief = METRIC_PROFILES[mid]
        height = maps["height16.png"].astype(np.float32)/65535
        height16 = quantize(.5+policy.height_scale*(height-.5),16)
        height = height16.astype(np.float32)/65535
        result["height16.png"] = height16
        result["normal.png"] = quantize(normal_from_height(height,tile,relief)*.5+.5)
        result["depth.png"] = quantize(1-height)
    return result
