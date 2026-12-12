extends RefCounted
## Review-only paint wear for centred, metric, UV-mapped chamfered boxes.
## The host supplies the exact local half extents and optional contact zones.
## No geometry discovery, collision, asset mutation or baked lighting.

const SHADER := preload("res://systems/materials/architecture/painted_metal_wear.gdshader")
const Finish := preload("res://systems/materials/architecture/industrial_surface_finish.gd")
const MAX_ZONES := 4
const DEFAULTS := {"strength":0.0,"edge_width_m":0.012,
	"substrate_color":Color(0.65,0.68,0.72),"substrate_roughness":0.38,"scratch_zones":[]}
const ZONE_KEYS := ["position","normal","radius","strength"]

static func _number(value: Variant, lo: float, hi: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=lo and float(value)<=hi

static func validate(half_extents: Vector3, options: Dictionary = {}) -> Dictionary:
	if not half_extents.is_finite() or minf(half_extents.x,minf(half_extents.y,half_extents.z))<0.005 \
			or maxf(half_extents.x,maxf(half_extents.y,half_extents.z))>20.0:
		return {}
	var cfg := DEFAULTS.duplicate()
	cfg.merge(Finish.DEFAULTS)
	for key: Variant in options:
		if not cfg.has(key):
			return {}
		cfg[key] = options[key]
	if not _number(cfg.strength,0,1) or not _number(cfg.edge_width_m,0.001,0.05) \
			or not _number(cfg.substrate_roughness,0.18,0.80):
		return {}
	if not Finish.validate(cfg):
		return {}
	if not cfg.substrate_color is Color:
		return {}
	var c: Color = cfg.substrate_color
	if not _number(c.r,0.35,0.95) or not _number(c.g,0.35,0.95) or not _number(c.b,0.35,0.95) \
			or not is_equal_approx(c.a,1.0):
		return {}
	# At most a small fraction of the broad face, even on narrow parts.
	# The second-largest extent corresponds to the narrowest broad face.
	var median_extent := half_extents.x+half_extents.y+half_extents.z \
		-minf(half_extents.x,minf(half_extents.y,half_extents.z)) \
		-maxf(half_extents.x,maxf(half_extents.y,half_extents.z))
	if float(cfg.edge_width_m)>median_extent*0.40:
		return {}
	var zones: Variant = cfg.scratch_zones
	if not zones is Array or zones.size()>MAX_ZONES:
		return {}
	var positions := PackedVector4Array()
	var directions := PackedVector4Array()
	positions.resize(MAX_ZONES)
	directions.resize(MAX_ZONES)
	for i: int in zones.size():
		var z: Variant = zones[i]
		if not z is Dictionary or z.size()!=ZONE_KEYS.size():
			return {}
		for key: String in ZONE_KEYS:
			if not z.has(key):
				return {}
		if not z.position is Vector3 or not z.normal is Vector3:
			return {}
		var p: Vector3 = z.position
		var n: Vector3 = z.normal
		if not p.is_finite() or not n.is_finite() or absf(n.length()-1.0)>0.001 \
				or not _number(z.radius,0.015,0.35) or not _number(z.strength,0,1):
			return {}
		var outside := p.abs()-half_extents
		if maxf(outside.x,maxf(outside.y,outside.z))>0.015:
			return {}
		# Contact anchor must lie close to its outward support plane.
		var support := n.abs().dot(half_extents)
		if absf(support-p.dot(n))>0.025:
			return {}
		positions[i] = Vector4(p.x,p.y,p.z,float(z.radius))
		directions[i] = Vector4(n.x,n.y,n.z,float(z.strength))
	cfg["half_extents"] = half_extents
	cfg["zone_count"] = zones.size()
	cfg["zone_positions"] = positions
	cfg["zone_directions"] = directions
	return cfg

static func create_material(master: ORMMaterial3D, half_extents: Vector3,
		options: Dictionary = {}) -> ShaderMaterial:
	var cfg := validate(half_extents,options)
	if cfg.is_empty() or master==null or master.albedo_texture==null \
			or master.normal_texture==null or master.orm_texture==null:
		return null
	var size := master.albedo_texture.get_size()
	if size.x<1 or size.y<1 or size.x>4096 or size.y>4096 \
			or master.normal_texture.get_size()!=size or master.orm_texture.get_size()!=size:
		return null
	if not master.uv1_scale.is_finite() or not _number(master.uv1_scale.x,0.01,100.0) \
			or not is_equal_approx(master.uv1_scale.x,master.uv1_scale.y) \
			or not master.uv1_offset.is_zero_approx() or master.uv1_triplanar \
			or not master.normal_enabled or not _number(master.normal_scale,0.0,2.0) \
			or master.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
		return null
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("base_color_map",master.albedo_texture)
	material.set_shader_parameter("normal_map",master.normal_texture)
	material.set_shader_parameter("orm_map",master.orm_texture)
	material.set_shader_parameter("tile_scale",master.uv1_scale.x)
	material.set_shader_parameter("normal_strength",master.normal_scale)
	material.set_shader_parameter("tint",master.albedo_color)
	material.set_shader_parameter("ao_enabled",master.ao_enabled)
	material.set_shader_parameter("base_roughness",master.roughness)
	material.set_shader_parameter("base_metallic",master.metallic)
	material.set_shader_parameter("base_specular",master.metallic_specular)
	material.set_shader_parameter("wear_strength",cfg.strength)
	for key: String in ["half_extents","edge_width_m","substrate_color","substrate_roughness",
			"zone_count","zone_positions","zone_directions"]:
		material.set_shader_parameter(key,cfg[key])
	Finish.apply(material,cfg,master.albedo_color)
	return material

# CPU reference of the shader mask, useful for coverage/bounds validation.
static func _fract(v: float) -> float:
	return v-floorf(v)

static func _hash(p: Vector3) -> float:
	p *= Vector3(0.1031,0.1030,0.0973)
	p = Vector3(_fract(p.x),_fract(p.y),_fract(p.z))
	p += Vector3.ONE*p.dot(Vector3(p.y,p.z,p.x)+Vector3.ONE*33.33)
	return _fract((p.x+p.y)*p.z)

static func _noise(p: Vector3) -> float:
	var cell := p.floor()
	var f := p-cell
	f=f*f*(Vector3.ONE*3.0-2.0*f)
	var a:=lerpf(_hash(cell),_hash(cell+Vector3.RIGHT),f.x)
	var b:=lerpf(_hash(cell+Vector3.UP),_hash(cell+Vector3(1,1,0)),f.x)
	var c:=lerpf(_hash(cell+Vector3.BACK),_hash(cell+Vector3(1,0,1)),f.x)
	var d:=lerpf(_hash(cell+Vector3(0,1,1)),_hash(cell+Vector3.ONE),f.x)
	return lerpf(lerpf(a,b,f.y),lerpf(c,d,f.y),f.z)

static func coverage(p: Vector3, normal: Vector3, cfg: Dictionary, footprint: float=0.0) -> Vector2:
	if cfg.is_empty() or cfg.strength<=0.0:
		return Vector2.ZERO
	var h: Vector3 = cfg.half_extents
	var d := h-p.abs()
	if minf(d.x,minf(d.y,d.z)) < -0.0001:
		return Vector2.ZERO
	var edge_distance := d.x+d.y+d.z-minf(d.x,minf(d.y,d.z))-maxf(d.x,maxf(d.y,d.z))
	var edge := 0.0
	var width: float = cfg.edge_width_m
	if edge_distance<width:
		var shape := 1.0-smoothstep(width*0.25,width,edge_distance)
		var grain := _noise(p/0.009+Vector3(19,31,53))
		var cluster := _noise(p/0.037+Vector3(67,13,41))
		var threshold: float = 0.58+0.12*(1.0-cfg.strength)
		edge=shape*smoothstep(threshold,threshold+0.14,grain)*smoothstep(0.42,0.65,cluster) \
			*(1.0-smoothstep(0.15,0.65,footprint/0.009))
	var scratch := 0.0
	for i: int in cfg.zone_count:
		var a: Vector4 = cfg.zone_positions[i]
		var b: Vector4 = cfg.zone_directions[i]
		var n := Vector3(b.x,b.y,b.z)
		var offset := p-Vector3(a.x,a.y,a.z)
		var facing := smoothstep(0.65,0.95,normal.dot(n))
		var distance := absf(offset.dot(n))
		if facing<=0.0 or distance>=0.02 or offset.length()>=a.w:
			continue
		var u := n.cross(Vector3.UP if absf(n.y)<0.9 else Vector3.RIGHT).normalized()
		var v := n.cross(u)
		var q := Vector2(offset.dot(u),offset.dot(v))
		var zone := (1.0-smoothstep(a.w*0.55,a.w,q.length()))*facing \
			*(1.0-smoothstep(0.005,0.02,distance))*b.w
		for j: int in 3:
			var angle := 0.33+0.69*j+0.41*i
			var axis := Vector2(cos(angle),sin(angle))
			var r := q-Vector2((j-1)*a.w*0.23,(1-j)*a.w*0.12)
			var along := absf(r.dot(axis))
			var across := absf(r.dot(Vector2(-axis.y,axis.x)))
			var half_length := a.w*(0.30+0.07*j)
			var half_width := 0.00035+0.00015*j
			var line := (1.0-smoothstep(half_length*0.65,half_length,along)) \
				*(1.0-smoothstep(half_width*0.35,half_width,across))
			line *= 1.0-smoothstep(0.15,0.65,footprint/(2.0*half_width))
			scratch=maxf(scratch,zone*line)
	var enabled := smoothstep(0.0,0.25,float(cfg.strength))
	return Vector2(clampf(edge*enabled,0,1),clampf(scratch*enabled*cfg.strength,0,1))
