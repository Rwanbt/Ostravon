"""Metric, wrap-aware derivation and measurable seam diagnostics."""
import numpy as np


def normal_from_height(height, tile_meters, relief_m):
    height=np.asarray(height,dtype=np.float32)
    # Work in image coordinates, then convert the vertical derivative to +Y up.
    step_x=tile_meters[0]/height.shape[1]
    step_y=tile_meters[1]/height.shape[0]
    dx=(np.roll(height,-1,axis=1)-np.roll(height,1,axis=1))*relief_m/(2*step_x)
    dy=(np.roll(height,-1,axis=0)-np.roll(height,1,axis=0))*relief_m/(2*step_y)
    # UV convention: +V is image-down in Godot; normal map +Y is the opposite
    # (OpenGL green points toward decreasing V). Use +dy for that component.
    n=np.stack((-dx,dy,np.ones_like(dx)),axis=-1)
    return n/np.linalg.norm(n,axis=-1,keepdims=True)


def quantize(value, bits=8):
    return np.rint(np.clip(value,0,1)*((1<<bits)-1)).astype(np.uint16 if bits==16 else np.uint8)


def seam_metrics(image):
    """Diagnostic, not an artistic guarantee. Report wrap value and gradient jumps."""
    a=np.asarray(image,dtype=np.float64)
    result={}
    for axis,label in [(1,"x"),(0,"y")]:
        b=np.moveaxis(a,axis,0)
        dif=np.diff(b,axis=0)
        wrap=b[0]-b[-1]
        grad=np.diff(dif,axis=0)
        p95=float(np.percentile(np.abs(dif),95))
        gp95=float(np.percentile(np.abs(grad),95))
        border=float(np.percentile(np.abs(wrap),95))
        jump=float(np.percentile(np.abs(np.stack((wrap-dif[-1],dif[0]-wrap))),95))
        result[label]={"edge_p95":border,"interior_p95":p95,
            "ratio":border/p95 if p95>1e-8 else None,
            "gradient_edge_p95":jump,"gradient_interior_p95":gp95,
            "gradient_ratio":jump/gp95 if gp95>1e-8 else None}
    return result


def periodic_organic_albedo(rgb, strength=.85, overlap=.12):
    """Experimental organic-only offset crossfade; not a joint solver.

    In linear colour, attenuate a smooth fitted plane conservatively, then
    feather opposite edge neighbourhoods symmetrically. Exact periodic equality
    is not forced at pixel centres. Preserve originals and report both metrics.
    """
    from original_recipes import srgb_to_linear,linear_to_srgb
    a=srgb_to_linear(rgb).astype(np.float32)
    h,w=a.shape[:2]
    # Fit broad row/column drift from robust strip averages, not local pores.
    k=max(2,int(min(h,w)*overlap))
    dx=np.median(a[:,-k:],axis=(0,1))-np.median(a[:,:k],axis=(0,1))
    dy=np.median(a[-k:],axis=(0,1))-np.median(a[:k],axis=(0,1))
    a-=strength*((np.linspace(-.5,.5,w)[None,:,None]*dx)+(np.linspace(-.5,.5,h)[:,None,None]*dy))
    for axis in (0,1):
        b=np.moveaxis(a,axis,0)
        width=max(2,int(len(b)*overlap))
        left=b[:width].copy()
        right=b[-width:][::-1].copy()
        weight=(.5*(1+np.cos(np.linspace(0,np.pi,width)))*.5).reshape((-1,1,1))
        b[:width]=left*(1-weight)+right*weight
        b[-width:]=(right*(1-weight)+left*weight)[::-1]
    return linear_to_srgb(a)
