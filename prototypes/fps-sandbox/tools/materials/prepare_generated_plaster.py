#!/usr/bin/env python3
"""Original organic image to isolated, review-only plaster PBR candidate."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import numpy as np
from PIL import Image, __version__ as PIL_VERSION


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def linear(rgb):
    return np.where(rgb <= .04045, rgb / 12.92, ((rgb + .055) / 1.055) ** 2.4)


def srgb(rgb):
    rgb = np.clip(rgb, 0, 1)
    return np.where(rgb <= .0031308, rgb * 12.92, 1.055 * rgb ** (1 / 2.4) - .055)


def smooth(t):
    return t * t * (3 - 2 * t)


def overlap_axis(a, size, axis):
    """Use contiguous source neighbourhood across wrap; never reflect pixels."""
    b = np.moveaxis(a, axis, 0)
    width = b.shape[0] - size
    if not 16 <= width <= size // 3:
        raise ValueError('Require 16 pixels to 1/3 tile overscan on each axis')
    t = smooth(np.arange(width, dtype=np.float32) / (width - 1))
    t = t.reshape((width,) + (1,) * (b.ndim - 1))
    out = b[:size].copy()
    out[:width] = b[size:size + width] * (1 - t) + b[:width] * t
    return np.moveaxis(out, 0, axis)


def wrap_blur(a, radius):
    """Circular box filter via cumulative sums; retains periodic coordinates."""
    for axis in (0, 1):
        b = np.moveaxis(a, axis, 0)
        padded = np.concatenate((b[-radius:], b, b[:radius]), axis=0)
        sums = np.concatenate((np.zeros_like(padded[:1]), np.cumsum(padded, axis=0, dtype=np.float64)), axis=0)
        a = np.moveaxis(((sums[2*radius+1:] - sums[:-2*radius-1]) / (2*radius+1)).astype(np.float32), 0, axis)
    return a


def quantize(a, bits=8):
    return np.rint(np.clip(a,0,1)*((1<<bits)-1)).astype(np.uint16 if bits==16 else np.uint8)


def seam_metrics(a):
    result = {}
    for axis, name in ((1,'x'),(0,'y')):
        b = np.moveaxis(np.asarray(a,dtype=np.float64), axis, 0)
        dif = np.diff(b,axis=0); wrap=b[0]-b[-1]
        interior=float(np.percentile(np.abs(dif),95)); edge=float(np.percentile(np.abs(wrap),95))
        gi=float(np.percentile(np.abs(np.diff(dif,axis=0)),95))
        ge=float(np.percentile(np.abs(np.stack((wrap-dif[-1],dif[0]-wrap))),95))
        result[name]={'edge_p95':edge,'interior_p95':interior,'ratio':edge/interior if interior>1e-8 else None,
                      'gradient_edge_p95':ge,'gradient_interior_p95':gi,'gradient_ratio':ge/gi if gi>1e-8 else None}
    return result


def normal_from_height(height, tile_m, relief_m):
    dx=(np.roll(height,-1,1)-np.roll(height,1,1))*relief_m/(2*tile_m/height.shape[1])
    dy=(np.roll(height,-1,0)-np.roll(height,1,0))*relief_m/(2*tile_m/height.shape[0])
    n=np.stack((-dx,dy,np.ones_like(dx)),axis=-1)
    return n/np.linalg.norm(n,axis=-1,keepdims=True)


def build_maps(rgb, size=1024, tile_m=2.0, relief_m=.004):
    if rgb.shape != (rgb.shape[0],rgb.shape[0],3) or not np.isfinite(rgb).all() or rgb.min()<0 or rgb.max()>1:
        raise ValueError('Expected finite square RGB in [0,1]')
    if size<128 or size>2048 or not np.isfinite(tile_m) or not np.isfinite(relief_m) or not .1<=tile_m<=10 or not .0001<=relief_m<=.01:
        raise ValueError('Unsupported size or metric relief')
    a=linear(rgb.astype(np.float32))
    # Conservative broad planar detrend, not a claim of physical de-lighting.
    axis=np.linspace(-.5,.5,a.shape[0],dtype=np.float32)
    k=max(8,a.shape[0]//12)
    dx=np.median(a[:,-k:],axis=(0,1))-np.median(a[:,:k],axis=(0,1))
    dy=np.median(a[-k:],axis=(0,1))-np.median(a[:k],axis=(0,1))
    a=np.clip(a-.35*(axis[None,:,None]*dx+axis[:,None,None]*dy),0,1)
    a=overlap_axis(overlap_axis(a,size,1),size,0)
    lum=a @ np.array([.2126,.7152,.0722],dtype=np.float32)
    # Explicit, bounded artistic estimate of micro relief; not physical inference.
    local=lum-wrap_blur(lum,6)
    scale=max(float(np.percentile(np.abs(local),95)),.015)
    signal=np.clip(local/scale,-1,1)
    grain=np.clip(np.sqrt(wrap_blur(local*local,5))/scale,0,1)
    h=np.clip(.5+.18*signal+.06*(wrap_blur(signal,2)),0,1)
    h16=quantize(h,16); h=h16.astype(np.float32)/65535
    rough=np.clip(.78+.14*grain,.70,.94)
    ao=np.clip(1-.07*np.maximum(-signal,0),.9,1)
    return {'albedo.png':quantize(srgb(a)), 'height16.png':h16,
            'normal.png':quantize(normal_from_height(h,tile_m,relief_m)*.5+.5),
            'orm.png':quantize(np.stack((ao,rough,np.zeros_like(ao)),axis=-1)),
            'depth.png':quantize(1-h)}


def prepare(source, destination, origin, rights, size=1024):
    if not source.is_file() or destination.exists() or not origin.strip() or not rights.strip():
        raise ValueError('Require existing source, new destination and provenance')
    with Image.open(source) as image:
        if image.mode!='RGB' or image.width!=image.height or image.width>4096 or image.info.get('icc_profile'):
            raise ValueError('Require square untagged sRGB RGB source, maximum 4096')
        rgb=np.asarray(image,dtype=np.float32)/255
    maps=build_maps(rgb,size)
    destination.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        stage=Path(tmp)/'candidate';stage.mkdir()
        original=stage/('original'+source.suffix.lower());shutil.copyfile(source,original)
        for name,value in maps.items(): Image.fromarray(value).save(stage/name)
        metrics={name:seam_metrics(a.astype(np.float32)/(65535 if name=='height16.png' else 255)) for name,a in maps.items()}
        # Flat channels are permitted, but a discontinuous edge with no interior signal is not.
        passed=all((m['ratio'] is not None and m['ratio']<=1.5 or m['ratio'] is None and m['edge_p95']==0) and
                   (m['gradient_ratio'] is not None and m['gradient_ratio']<=1.5 or m['gradient_ratio'] is None and m['gradient_edge_p95']==0)
                   for axes in metrics.values() for m in axes.values())
        manifest={'schema_version':1,'id':'plaster_aged','status':'candidate','pattern':'organic',
                  'origin_declared':origin,'rights_declared':rights,'source_size':list(rgb.shape[:2]),'runtime_size':[size,size],
                  'tile_meters':[2.,2.],'relief_m':.004,'method':'contiguous overscan crossfade; estimated bounded micro relief, roughness and AO',
                  'warning':'RGB-derived estimates, not measured PBR; rights and artistic qualification pending; no automatic promotion',
                  'tool_versions':{'numpy':np.__version__,'pillow':PIL_VERSION},'recipe_sha256':sha(Path(__file__)),
                  'source_sha256':sha(original),'metrics_before':seam_metrics(rgb),'metrics_after':metrics,
                  'provisional_seam_gate':passed,'files':{p.name:sha(p) for p in sorted(stage.iterdir())}}
        (stage/'manifest.json').write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n')
        stage.rename(destination)
    return manifest


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('source',type=Path);p.add_argument('destination',type=Path)
    p.add_argument('--origin',required=True);p.add_argument('--rights',required=True);p.add_argument('--size',type=int,default=1024)
    p.add_argument('--confirm-original',action='store_true',required=True);a=p.parse_args()
    m=prepare(a.source,a.destination,a.origin,a.rights,a.size)
    print('Candidate saved; provisional seam gate:',m['provisional_seam_gate'])
