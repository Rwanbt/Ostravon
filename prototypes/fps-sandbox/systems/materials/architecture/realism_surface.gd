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
	"weathering_anchors":[],"weathering_strength":0.0,"weathering_splash":0.0,"weathering_splash_height":0.32}


static func _number(value: Variant, lo: float, hi: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=lo and float(value)<=hi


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
	return result
