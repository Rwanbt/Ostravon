extends RefCounted
## Opt-in finish for coated industrial metal, in local metric coordinates.
## Powder-coat field represents clustered finish, not a measured micro scan.

const DEFAULTS := {"finish_strength":0.0,"finish_palette":null,
	"finish_macro_m":0.45,"finish_grain_m":0.008,"finish_scuff":0.0,"finish_scuff_height":0.25}

static func _number(value: Variant,lo: float,hi: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=lo and float(value)<=hi

static func validate(cfg: Dictionary) -> bool:
	if not _number(cfg.finish_strength,0,1) or not _number(cfg.finish_macro_m,0.12,2.0) \
			or not _number(cfg.finish_grain_m,0.003,0.018) or not _number(cfg.finish_scuff,0,1) \
			or not _number(cfg.finish_scuff_height,0.05,0.8):
		return false
	if cfg.finish_palette==null:
		return true
	if not cfg.finish_palette is Color:
		return false
	var c: Color=cfg.finish_palette
	return _number(c.r,0.06,1.0) and _number(c.g,0.06,1.0) and _number(c.b,0.06,1.0) and is_equal_approx(c.a,1.0)

static func apply(material: ShaderMaterial,cfg: Dictionary,base_tint: Color) -> void:
	for key: String in ["finish_strength","finish_macro_m","finish_grain_m","finish_scuff","finish_scuff_height"]:
		material.set_shader_parameter(key,cfg[key])
	if cfg.finish_strength>0.0 and cfg.finish_palette!=null:
		material.set_shader_parameter("tint",cfg.finish_palette)
	else:
		material.set_shader_parameter("tint",base_tint)

static func _fract(v: float) -> float:
	return v-floorf(v)

static func _hash(p: Vector3) -> float:
	p *= Vector3(0.1031,0.1030,0.0973)
	p = Vector3(_fract(p.x),_fract(p.y),_fract(p.z))
	p += Vector3.ONE*p.dot(Vector3(p.y,p.z,p.x)+Vector3.ONE*33.33)
	return _fract((p.x+p.y)*p.z)

## Same cubic lattice field as shader, analytic derivative in lattice units.
static func field(q: Vector3) -> Vector4:
	var i:=q.floor()
	var t:=q-i
	var f:=t*t*(Vector3.ONE*3.0-2.0*t)
	var df:=6.0*t*(Vector3.ONE-t)
	var a:=_hash(i)
	var b:=_hash(i+Vector3.RIGHT)
	var c:=_hash(i+Vector3.UP)
	var d:=_hash(i+Vector3(1,1,0))
	var e:=_hash(i+Vector3.BACK)
	var g:=_hash(i+Vector3(1,0,1))
	var h:=_hash(i+Vector3(0,1,1))
	var j:=_hash(i+Vector3.ONE)
	var ab:=lerpf(a,b,f.x)
	var cd:=lerpf(c,d,f.x)
	var eg:=lerpf(e,g,f.x)
	var hj:=lerpf(h,j,f.x)
	var lo:=lerpf(ab,cd,f.y)
	var hi:=lerpf(eg,hj,f.y)
	return Vector4(lerpf(lo,hi,f.z),
		lerpf(lerpf(b-a,d-c,f.y),lerpf(g-e,j-h,f.y),f.z)*df.x,
		lerpf(cd-ab,hj-eg,f.z)*df.y,(hi-lo)*df.z)

static func _fade(footprint: float,scale: float) -> float:
	return 1.0-smoothstep(0.12,0.65,footprint/scale)

## CPU reference: x color factor, y roughness delta, z scuff, w grain signal.
## Normal gradient is separately available from field().
static func sample(p: Vector3,n: Vector3,h: Vector3,cfg: Dictionary,footprint: float=0.0) -> Vector4:
	if cfg.finish_strength<=0.0:
		return Vector4(1,0,0,0)
	var scale: float=cfg.finish_macro_m
	var grain_scale: float=cfg.finish_grain_m
	var broad: float=(field(p/scale+Vector3(17,43,11)).x*2.0-1.0)*_fade(footprint,scale)
	var medium: float=(field(p/(scale*0.36)+Vector3(67,11,29)).x*2.0-1.0)*_fade(footprint,scale*0.36)
	var grain: float=(field(p/grain_scale+Vector3(13,71,29)).x-0.5)*_fade(footprint,grain_scale)
	var macro_signal:=0.72*broad+0.28*medium
	var height:=p.y+h.y
	var cap: float=minf(cfg.finish_scuff_height,h.y)
	var patch:=field(p/Vector3(0.12,0.045,0.12)+Vector3(71,13,39)).x
	var scuff: float=cfg.finish_scuff*(1.0-smoothstep(0.25,0.85,absf(n.y))) \
		*(1.0-smoothstep(cap*0.15,cap,height))*smoothstep(0.42,0.78,patch)*_fade(footprint,0.045)
	scuff *= float(height>=0.0)
	var strength: float=cfg.finish_strength
	return Vector4(1.0+strength*(0.30*macro_signal+0.055*grain+0.16*scuff),
		strength*(0.12*macro_signal+0.10*grain-0.12*scuff),scuff*strength,grain*strength)
