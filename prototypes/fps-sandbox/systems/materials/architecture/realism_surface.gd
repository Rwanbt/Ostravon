extends RefCounted
## Caller supplies verified matching maps, metric UVs and tangent mesh.
## Null means reject; use the unchanged native material as explicit fallback.
const SHADER := preload("res://systems/materials/architecture/realism_surface.gdshader")
const Weathering := preload("res://systems/materials/architecture/context_weathering.gd")
const DEFAULTS := {"pattern":"structured","macro_strength":0.65,"context_strength":0.45,
	"ground_y":0.0,"contact_height_m":0.65,"contact":1.0,"drip":0.0,"drip_mask":null,
	"relief_m":0.0,"real_geometry":false,"stochastic":false,"pom_steps":12,"vertex_color":false,
	"mineral_strength":0.0,"mineral_grain_m":0.004,"mineral_cluster_m":0.02,
	"base_normal_factor":1.0,"base_albedo_contrast":1.0,"base_albedo_mean":0.35,
	"weathering_anchors":[],"weathering_strength":0.0,"weathering_splash":0.0,"weathering_splash_height":0.32,
	"dust_strength":0.0,"dust_upward":0.65,"dust_splash":0.5,"dust_splash_height":0.24,
	"dust_traffic":Vector4.ZERO,"dust_traffic_strength":0.9}


static func _number(value: Variant, lo: float, hi: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=lo and float(value)<=hi

static func _valid_dust(cfg: Dictionary) -> bool:
	for key: String in ["dust_strength","dust_upward","dust_splash","dust_traffic_strength"]:
		if not _number(cfg[key],0.0,1.0):
			return false
	if not _number(cfg["dust_splash_height"],0.08,0.8) or not cfg["dust_traffic"] is Vector4:
		return false
	var traffic: Vector4 = cfg["dust_traffic"]
	return traffic.is_finite() and absf(traffic.x)<=10000.0 and absf(traffic.y)<=10000.0 \
		and ((traffic.z==0.0 and traffic.w==0.0) or (traffic.z>=0.05 and traffic.z<=30.0 and traffic.w>=0.05 and traffic.w<=30.0))

## CPU reference for geometric coverage given the two filtered noise samples.
## This deliberately does not pretend to reproduce the GPU hash or shading.
static func dust_coverage(p: Vector3, normal: Vector3, roughness: float, options: Dictionary = {},
		broad: float = 0.5, fine: float = 0.5, footprint: float = 0.0) -> float:
	var cfg := DEFAULTS.duplicate()
	cfg.merge(options,true)
	if not _valid_dust(cfg) or not _number(cfg["ground_y"],-10000.0,10000.0) \
			or not p.is_finite() or not normal.is_finite() or not _number(roughness,0,1) \
			or not _number(broad,0,1) or not _number(fine,0,1) or not _number(footprint,0,10000):
		return 0.0
	var h := p.y-float(cfg["ground_y"])
	var up := smoothstep(0.45,0.88,normal.y)
	var side := 1.0-smoothstep(0.20,0.75,absf(normal.y))
	var cap := float(cfg["dust_splash_height"])*(0.5+0.5*broad)
	var splash := side*float(cfg["dust_splash"])*(1.0-smoothstep(cap*0.12,cap,h)) if h>=0.0 else 0.0
	var floor_dust := up*float(cfg["dust_upward"])
	var t: Vector4 = cfg["dust_traffic"]
	if t.z>0.0 and t.w>0.0:
		var q := (Vector2(p.x,p.z)-Vector2(t.x,t.y)).abs()
		var edge := Vector2(minf(t.z*0.5,maxf(0.08,footprint)),minf(t.w*0.5,maxf(0.08,footprint)))
		var inside := (1.0-smoothstep(t.z-edge.x,t.z,q.x))*(1.0-smoothstep(t.w-edge.y,t.w,q.y))
		floor_dust *= 1.0-float(cfg["dust_traffic_strength"])*inside*(1.0-smoothstep(0.06,0.22,absf(h)))
	return clampf(float(cfg["dust_strength"])*maxf(floor_dust,splash)*(0.25+0.75*(0.65*broad+0.35*fine))*lerpf(0.65,1.0,roughness),0.0,1.0)


static func create_material(master: ORMMaterial3D, depth: Texture2D = null,
		options: Dictionary = {}) -> ShaderMaterial:
	if master == null or master.albedo_texture == null or master.normal_texture == null or master.orm_texture == null:
		return null
	var size := master.albedo_texture.get_size()
	if size.x<1 or size.y<1 or size.x>4096 or size.y>4096 or master.normal_texture.get_size()!=size or master.orm_texture.get_size()!=size:
		return null
	if not master.uv1_scale.is_finite() or not _number(master.uv1_scale.x,0.01,100.0) \
			or not is_equal_approx(master.uv1_scale.x,master.uv1_scale.y) or not master.uv1_offset.is_zero_approx() \
			or not _number(master.normal_scale,0.0,2.0) or not master.normal_enabled \
			or master.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
		return null
	var cfg := DEFAULTS.duplicate()
	for key: Variant in options:
		if not cfg.has(key):
			return null
		cfg[key] = options[key]
	for key: String in ["macro_strength","context_strength","contact","drip"]:
		if not _number(cfg[key],0.0,1.0):
			return null
	if cfg["pattern"] not in ["organic","structured","directional"] or not cfg["real_geometry"] is bool \
			or not cfg["stochastic"] is bool or not cfg["vertex_color"] is bool or not _number(cfg["ground_y"],-10000.0,10000.0) \
			or not _number(cfg["contact_height_m"],0.1,3.0) or not _number(cfg["relief_m"],0.0,0.05) \
			or not cfg["pom_steps"] is int or not _number(cfg["pom_steps"],8,16):
		return null
	if cfg["stochastic"] and cfg["pattern"]!="organic":
		return null
	if not _number(cfg["mineral_strength"],0.0,1.0) \
			or not _number(cfg["mineral_grain_m"],0.002,0.008) \
			or not _number(cfg["mineral_cluster_m"],0.012,0.04) \
			or not _number(cfg["base_normal_factor"],0.0,1.0) \
			or not _number(cfg["base_albedo_contrast"],0.4,1.0) \
			or not _number(cfg["base_albedo_mean"],0.0,1.0) \
			or (cfg["mineral_strength"]>0.0 and cfg["pattern"]!="organic"):
		return null
	var mask: Variant = cfg["drip_mask"]
	if mask!=null and (not mask is Texture2D or mask.get_width()<1 or mask.get_height()<1 or mask.get_width()>4096 or mask.get_height()>4096):
		return null
	var relief := 0.0 if cfg["real_geometry"] else float(cfg["relief_m"])*master.uv1_scale.x
	if relief>0.05 or (relief>0.0 and (depth==null or depth.get_size()!=size or cfg["stochastic"])):
		return null
	var weathering := Weathering.validate(cfg["weathering_anchors"],cfg["weathering_strength"],
		cfg["weathering_splash"],cfg["weathering_splash_height"])
	if weathering.is_empty():
		return null
	if not _valid_dust(cfg):
		return null
	var result := ShaderMaterial.new()
	result.shader = SHADER
	result.set_shader_parameter("base_color_map",master.albedo_texture)
	result.set_shader_parameter("normal_map",master.normal_texture)
	result.set_shader_parameter("orm_map",master.orm_texture)
	result.set_shader_parameter("tile_scale",master.uv1_scale.x)
	result.set_shader_parameter("normal_strength",master.normal_scale*float(cfg["base_normal_factor"]))
	result.set_shader_parameter("tint",master.albedo_color)
	result.set_shader_parameter("ao_enabled",master.ao_enabled)
	result.set_shader_parameter("realism_macro_strength",cfg["macro_strength"])
	for key: String in ["context_strength","ground_y","contact_height_m","contact","drip","stochastic","pom_steps","vertex_color"]:
		result.set_shader_parameter(key,cfg[key])
	for key: String in ["mineral_strength","mineral_grain_m","mineral_cluster_m","base_albedo_contrast","base_albedo_mean"]:
		result.set_shader_parameter(key,cfg[key])
	result.set_shader_parameter("use_context_mask",mask!=null)
	if mask!=null:
		result.set_shader_parameter("drip_mask",mask)
	result.set_shader_parameter("relief_uv",relief)
	if relief>0.0:
		result.set_shader_parameter("depth_map",depth)
	Weathering.apply(result,weathering)
	for key: String in ["dust_strength","dust_upward","dust_splash","dust_splash_height","dust_traffic","dust_traffic_strength"]:
		result.set_shader_parameter(key,cfg[key])
	return result
