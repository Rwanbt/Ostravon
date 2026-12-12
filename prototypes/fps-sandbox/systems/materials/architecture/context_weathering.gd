extends RefCounted
## Opt-in architectural moisture, anchored in world metres.
## The host owns placement; this helper does not discover geometry or cast shadows.

const MAX_ANCHORS := 8
const MAX_COORD := 10000.0
const KEYS := ["position","normal","width","length","strength"]

static func _number(value: Variant, lo: float, hi: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=lo and float(value)<=hi

## Returns an empty dictionary on invalid input. Always pads arrays to eight.
static func validate(anchors: Variant, strength: Variant, splash: Variant, splash_height: Variant) -> Dictionary:
	if not anchors is Array or anchors.size()>MAX_ANCHORS or not _number(strength,0,1) \
			or not _number(splash,0,1) or not _number(splash_height,0.10,0.80):
		return {}
	var positions := PackedVector4Array()
	var directions := PackedVector4Array()
	positions.resize(MAX_ANCHORS)
	directions.resize(MAX_ANCHORS)
	for i: int in anchors.size():
		var a: Variant = anchors[i]
		if not a is Dictionary or a.size()!=KEYS.size():
			return {}
		for key: String in KEYS:
			if not a.has(key):
				return {}
		if not a.position is Vector3 or not a.normal is Vector3:
			return {}
		var p: Vector3 = a.position
		var n: Vector3 = a.normal
		if not p.is_finite() or not n.is_finite():
			return {}
		if absf(p.x)>MAX_COORD or absf(p.y)>MAX_COORD or absf(p.z)>MAX_COORD \
				or absf(n.y)>0.001 or absf(n.length()-1.0)>0.001 \
				or not _number(a.width,0.04,0.80) or not _number(a.length,0.08,3.0) \
				or not _number(a.strength,0,1):
			return {}
		var horizontal := Vector2(n.x,n.z).normalized()
		positions[i] = Vector4(p.x,p.y,p.z,float(a.width))
		directions[i] = Vector4(horizontal.x,horizontal.y,float(a.length),float(a.strength))
	return {"count":anchors.size(),"positions":positions,"directions":directions,
		"strength":float(strength),"splash":float(splash),"splash_height":float(splash_height)}

static func apply(material: ShaderMaterial, config: Dictionary) -> void:
	material.set_shader_parameter("weathering_anchor_count",config.count)
	material.set_shader_parameter("weathering_anchor_positions",config.positions)
	material.set_shader_parameter("weathering_anchor_directions",config.directions)
	material.set_shader_parameter("weathering_strength",config.strength)
	material.set_shader_parameter("weathering_splash",config.splash)
	material.set_shader_parameter("weathering_splash_height",config.splash_height)

## CPU reference for the shader's coverage; no texture samples or lighting.
static func coverage(p: Vector3, normal: Vector3, ground_y: float, config: Dictionary, footprint: float = 0.0) -> float:
	if config.is_empty() or config.strength<=0.0:
		return 0.0
	var side := 1.0-smoothstep(0.25,0.80,absf(normal.y))
	var wet := 0.0
	for i: int in config.count:
		var a: Vector4 = config.positions[i]
		var d: Vector4 = config.directions[i]
		var offset := p-Vector3(a.x,a.y,a.z)
		var down := -offset.y
		var plane := Vector2(d.x,d.y)
		var lateral := Vector2(offset.x,offset.z).dot(Vector2(plane.y,-plane.x))
		var distance := absf(Vector2(offset.x,offset.z).dot(plane))
		var facing := smoothstep(0.65,0.95,Vector2(normal.x,normal.z).dot(plane))
		if down<0.0 or down>d.z or distance>=0.10 or facing<=0.0:
			continue
		var t := down/d.z
		var phase := a.x*1.73+a.y*2.19+a.z*3.11
		var bend := a.w*(0.12*sin(11.0*t+phase)+0.06*sin(23.0*t+phase*1.7))*smoothstep(0.0,0.15,t)
		var half_width := a.w*0.5*(1.0-0.42*t)*(0.85+0.15*sin(17.0*t+phase))
		var spread := 1.0-smoothstep(half_width*0.25,half_width,absf(lateral-bend))
		var envelope := smoothstep(0.0,0.05,t)*(1.0-smoothstep(0.65,1.0,t))
		var irregular := 0.72+0.28*sin(13.0*t+phase)*sin(31.0*t-phase)
		var fade := 1.0-smoothstep(0.15,0.65,footprint/a.w)
		wet = maxf(wet,d.w*facing*(1.0-smoothstep(0.035,0.10,distance))*spread*envelope*irregular*fade)
	var h := p.y-ground_y
	if h>=0.0 and h<config.splash_height:
		var patch := 0.5+0.25*sin(p.x*7.9+p.z*4.3)+0.25*sin(p.x*17.3-p.z*11.7)
		var cap: float = config.splash_height*(0.5+0.5*patch)
		var splash: float = config.splash*(1.0-smoothstep(cap*0.15,cap,h))*(0.55+0.45*patch)
		wet = maxf(wet,splash)
	return clampf(wet*side*config.strength,0.0,1.0)
