extends RefCounted
## Local environment-only atmosphere for the Forward+ and Mobile renderers.
## The caller owns DirectionalLight3D, camera attributes, presets and transitions.
## A complete validated profile is applied; omitted keys use bounded defaults.
## No global rendering settings, post-process blur, or changes to shared sky assets.

const OWNER_META := &"cinematic_atmosphere_owner"
const DEFAULTS := {
	"exposure":1.0,"agx_contrast":1.25,"agx_white":16.29,
	"rayleigh_coefficient":2.0,"rayleigh_color":Color(0.30,0.405,0.60),
	"mie_coefficient":0.005,"mie_eccentricity":0.80,"mie_color":Color(0.69,0.729,0.812),
	"turbidity":3.0,"sun_disk_scale":1.0,"sky_energy":1.0,"ground_color":Color(0.10,0.07,0.034),
	"ambient_energy":0.85,"ambient_color":Color(0.75,0.82,0.94),"ambient_sky_contribution":1.0,
	"fog_enabled":false,"fog_mode":"exponential","fog_density":0.004,
	"fog_color":Color(0.62,0.68,0.75),"fog_height":0.0,"fog_height_density":0.0,
	"fog_aerial_perspective":0.55,"fog_sun_scatter":0.10,"fog_sky_affect":0.0,
	"fog_depth_begin":10.0,"fog_depth_end":100.0,"fog_depth_curve":1.0,
	"volumetric_enabled":false,"volumetric_density":0.004,
	"volumetric_albedo":Color(0.90,0.94,1.0),"volumetric_anisotropy":0.35,
	"volumetric_length":64.0
}
const LIMITS := {
	"exposure":Vector2(0.25,4.0),"agx_contrast":Vector2(1.0,2.0),"agx_white":Vector2(2.0,16.5),
	"rayleigh_coefficient":Vector2(0.0,8.0),"mie_coefficient":Vector2(0.0,0.08),
	"mie_eccentricity":Vector2(0.0,0.95),"turbidity":Vector2(1.0,20.0),
	"sun_disk_scale":Vector2(0.1,8.0),"sky_energy":Vector2(0.1,4.0),
	"ambient_energy":Vector2(0.0,2.0),"ambient_sky_contribution":Vector2(0.0,1.0),
	"fog_density":Vector2(0.0,0.08),"fog_height":Vector2(-1024.0,1024.0),
	"fog_height_density":Vector2(-0.2,0.2),"fog_aerial_perspective":Vector2(0.0,1.0),
	"fog_sun_scatter":Vector2(0.0,1.0),"fog_sky_affect":Vector2(0.0,1.0),
	"fog_depth_begin":Vector2(0.0,1000.0),"fog_depth_end":Vector2(1.0,2000.0),
	"fog_depth_curve":Vector2(0.1,4.0),"volumetric_density":Vector2(0.0,0.025),
	"volumetric_anisotropy":Vector2(-0.5,0.85),"volumetric_length":Vector2(8.0,160.0)
}
const COLOR_KEYS := ["rayleigh_color","mie_color","ground_color","ambient_color","fog_color","volumetric_albedo"]

static func _number(v: Variant,lo: float,hi: float) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi

static func validate(data: Dictionary) -> Dictionary:
	var cfg := DEFAULTS.duplicate()
	for key: Variant in data:
		if not cfg.has(key):
			return {}
		cfg[key]=data[key]
	for key: String in LIMITS:
		var r: Vector2=LIMITS[key]
		# Use tolerance only for the float32 representation of range endpoints.
		if not _number(cfg[key],r.x-0.00000001,r.y+0.00000001):
			return {}
		cfg[key]=clampf(float(cfg[key]),r.x,r.y)
	for key: String in COLOR_KEYS:
		if not cfg[key] is Color:
			return {}
		var c: Color=cfg[key]
		if not _number(c.r,0.0,1.0) or not _number(c.g,0.0,1.0) or not _number(c.b,0.0,1.0) or not is_equal_approx(c.a,1.0):
			return {}
	for key: String in ["fog_enabled","volumetric_enabled"]:
		if not cfg[key] is bool:
			return {}
	if not cfg.fog_mode is String or cfg.fog_mode not in ["exponential","depth"]:
		return {}
	if cfg.fog_depth_end<=cfg.fog_depth_begin or (cfg.fog_mode=="depth" and cfg.fog_height_density!=0.0):
		return {}
	return cfg

## Avoid invalidating the sky's radiance when an identical profile is reapplied.
static func _set_if_changed(resource: Resource,key: String,value: Variant) -> void:
	var old: Variant=resource.get(key)
	if old is float and value is float:
		if is_equal_approx(old,value):
			return
	elif old==value:
		return
	resource.set(key,value)

static func _owned_sky(env: Environment) -> Sky:
	var sky := env.sky
	# A duplicated Environment may still reference another environment's sky.
	# Owner check ensures we never mutate that shared resource.
	if sky!=null and sky.sky_material is PhysicalSkyMaterial \
			and sky.get_meta(OWNER_META,0)==env.get_instance_id() \
			and sky.sky_material.get_meta(OWNER_META,0)==env.get_instance_id():
		return sky
	sky=Sky.new()
	sky.resource_local_to_scene=true
	sky.set_meta(OWNER_META,env.get_instance_id())
	var physical:=PhysicalSkyMaterial.new()
	physical.resource_local_to_scene=true
	physical.set_meta(OWNER_META,env.get_instance_id())
	sky.sky_material=physical
	env.sky=sky
	return sky

static func apply_environment(env: Environment,data: Dictionary,desktop: bool) -> bool:
	if env==null:
		return false
	var cfg := validate(data)
	if cfg.is_empty():
		return false
	var sky := _owned_sky(env)
	var physical := sky.sky_material as PhysicalSkyMaterial
	# Incremental cubemap processing avoids a synchronous high-resolution
	# bake. The caller should avoid animating scattering parameters every frame.
	_set_if_changed(sky,"process_mode",Sky.PROCESS_MODE_INCREMENTAL)
	_set_if_changed(sky,"radiance_size",Sky.RADIANCE_SIZE_128 if desktop else Sky.RADIANCE_SIZE_64)
	for key: String in ["rayleigh_coefficient","rayleigh_color","mie_coefficient","mie_eccentricity",
			"mie_color","turbidity","sun_disk_scale","ground_color"]:
		_set_if_changed(physical,key,cfg[key])
	_set_if_changed(physical,"energy_multiplier",cfg.sky_energy)
	_set_if_changed(physical,"use_debanding",true)
	env.background_mode=Environment.BG_SKY
	env.background_energy_multiplier=1.0
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=cfg.ambient_color
	env.ambient_light_energy=cfg.ambient_energy
	env.ambient_light_sky_contribution=cfg.ambient_sky_contribution
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode=Environment.TONE_MAPPER_AGX
	env.tonemap_exposure=cfg.exposure
	env.tonemap_agx_contrast=cfg.agx_contrast
	env.tonemap_agx_white=cfg.agx_white
	# Regular exponential fog supports both distance and a height falloff.
	# Depth mode is a separate alternative; it does not support height fog.
	# Mobile fallback does not try to simulate volumetric light shafts.
	var fallback: bool=not desktop and cfg.volumetric_enabled and not cfg.fog_enabled and cfg.volumetric_density>0.0
	env.fog_enabled=cfg.fog_enabled or fallback
	env.fog_mode=Environment.FOG_MODE_EXPONENTIAL if fallback or cfg.fog_mode=="exponential" else Environment.FOG_MODE_DEPTH
	env.fog_density=minf(float(cfg.volumetric_density),0.015) if fallback else float(cfg.fog_density)
	env.fog_light_color=cfg.fog_color
	env.fog_light_energy=1.0
	env.fog_height=cfg.fog_height
	env.fog_height_density=0.0 if fallback else float(cfg.fog_height_density)
	env.fog_aerial_perspective=cfg.fog_aerial_perspective
	env.fog_sun_scatter=cfg.fog_sun_scatter
	env.fog_sky_affect=cfg.fog_sky_affect
	env.fog_depth_begin=cfg.fog_depth_begin
	env.fog_depth_end=cfg.fog_depth_end
	env.fog_depth_curve=cfg.fog_depth_curve
	# Caller capability switch, not a global renderer change. No emissive
	# fog or GI injection boost; regular fog remains independently authored.
	env.volumetric_fog_enabled=desktop and cfg.volumetric_enabled and cfg.volumetric_density>0.0
	env.volumetric_fog_density=cfg.volumetric_density if desktop else 0.0
	env.volumetric_fog_albedo=cfg.volumetric_albedo
	env.volumetric_fog_anisotropy=cfg.volumetric_anisotropy
	env.volumetric_fog_length=cfg.volumetric_length
	env.volumetric_fog_emission=Color.BLACK
	env.volumetric_fog_emission_energy=0.0
	env.volumetric_fog_gi_inject=1.0
	env.volumetric_fog_ambient_inject=0.0
	env.volumetric_fog_sky_affect=0.0
	return true
