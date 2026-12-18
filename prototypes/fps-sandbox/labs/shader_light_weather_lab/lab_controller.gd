extends RefCounted
const Budget=preload("res://labs/shader_light_weather_lab/render_budget.gd")
var capability_changes:Array[String]=[]
const Adaptive=preload("res://labs/shader_light_weather_lab/adaptive_quality.gd")
var adaptive:=Adaptive.new()
var adaptive_values:Dictionary={}
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
const Cold=preload("res://systems/lighting/cinematic_cold.gd")
var cold:=Cold.new()
const Melt=preload("res://systems/lighting/cinematic_melt.gd")
var melt:=Melt.new()
var _cold_elapsed:=0.0
const Vegetation=preload("res://systems/lighting/cinematic_vegetation.gd")
var vegetation:=Vegetation.new()
const VegetationLOD=preload("res://systems/lighting/cinematic_vegetation_lod.gd")
var vegetation_lod:=VegetationLOD.new()
const ShadowLOD=preload("res://systems/lighting/cinematic_vegetation_shadow_lod.gd")
var vegetation_shadow_lod:=ShadowLOD.new()
const Climate=preload("res://systems/lighting/cinematic_climate.gd")
const Ripples=preload("res://systems/lighting/cinematic_ripples.gd")
var ripples:=Ripples.new()
const Rain=preload("res://systems/lighting/cinematic_rain.gd")
var climate:=Climate.new()
var rain:=Rain.new()
const Snow=preload("res://systems/lighting/cinematic_snow.gd")
var snow:=Snow.new()
const Splash=preload("res://systems/lighting/cinematic_splash.gd")
var splash:=Splash.new()
var _climate_elapsed:=0.0
var settings:Dictionary={}
var last_error:=""
var _scene:Node3D
var _terrain:MeshInstance3D
var _base_material:ShaderMaterial
var _base_uniforms:Dictionary={}
var _litter_texture:Texture2D
var _organic_detail_lod:=false
var _terrain_sparse_layers:=false

func start(scene:Node3D)->bool:
	if not is_instance_valid(scene) or not scene.landscape_ready: return false
	_scene=scene
	_terrain=scene.terrain.get_node_or_null("Landscape") as MeshInstance3D
	if _terrain==null or not _terrain.material_override is ShaderMaterial: return false
	_base_material=_terrain.material_override
	for key in ["normal_strengths","roughness_factors","tile_scales"]:
		_base_uniforms[key]=_base_material.get_shader_parameter(key)
	if not climate.attach(scene.stage): return false
	if not vegetation.attach(scene.details): return false
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		climate.attach_rocks(scene.details)
		vegetation_shadow_lod.attach(scene.details)
		if vegetation_lod.attach(scene.details): vegetation_lod.update(scene.player.first_person_camera.global_position,10000)
		var field:Image=scene.details.get_meta("litter_field",null)
		if field!=null: _litter_texture=ImageTexture.create_from_image(field)
	if not rain.start(scene) or not snow.start(scene) or not splash.start(scene): return false
	return apply(Profile.defaults())

func apply(data:Dictionary,restore_phase:bool=false)->bool:
	last_error=""
	var checked:=Budget.adapt(data,RenderingServer.get_current_rendering_method())
	if checked.is_empty() or not is_instance_valid(_scene) or not _scene.cinematic.active:
		last_error="Profil invalide ou scène indisponible."
		return false
	if adaptive.enabled and not stop_adaptive(): return false
	var previous:=settings.duplicate(true)
	if not _apply(checked,previous) or (restore_phase and not _scene.cinematic.clouds.set_time(checked.cloud_time)):
		var reason:=last_error
		if not previous.is_empty() and not _apply(previous,{}): reason+=" Restauration incomplète."
		last_error=reason
		return false
	capability_changes=Budget.changes(data,checked)
	settings=checked
	if restore_phase or previous.is_empty() or not checked.rain_simulation or previous.rain_simulation!=checked.rain_simulation:
		climate.seed(_manual_soil(checked) if not checked.rain_simulation else checked.wetness,checked.surface_wetness)
	elif checked.wetness!=previous.wetness or checked.surface_wetness!=previous.surface_wetness:
		climate.seed(checked.wetness if checked.wetness!=previous.wetness else climate.soil,checked.surface_wetness if checked.surface_wetness!=previous.surface_wetness else climate.surfaces)
	climate.configure_runoff(checked.runoff,checked.runoff_animation,checked.runoff_strength,checked.runoff_speed,checked.runoff_phase,restore_phase or previous.is_empty() or checked.runoff_phase!=previous.runoff_phase)
	vegetation.configure(checked.vegetation,checked.vegetation_animation,checked.vegetation_wet_response,Vector2(checked.wind_x,checked.wind_z),checked.vegetation_wind_response,checked.vegetation_phase,restore_phase or previous.is_empty() or checked.vegetation_phase!=previous.vegetation_phase,checked.vegetation_senescence)
	if restore_phase or previous.is_empty() or not checked.cold_simulation or previous.cold_simulation!=checked.cold_simulation:
		cold.seed(Vector3(checked.snow_cover,checked.frost_cover,checked.condensation))
	elif checked.snow_cover!=previous.snow_cover or checked.frost_cover!=previous.frost_cover or checked.condensation!=previous.condensation:
		cold.seed(Vector3(checked.snow_cover if checked.snow_cover!=previous.snow_cover else cold.cover.x,checked.frost_cover if checked.frost_cover!=previous.frost_cover else cold.cover.y,checked.condensation if checked.condensation!=previous.condensation else cold.cover.z))
	# Restore only explicit edits or loaded state. Unrelated profile changes
	# must never manufacture water from a manually edited snow cover.
	if restore_phase or previous.is_empty() or checked.melt_water!=previous.melt_water:
		melt.seed(checked.melt_water)
	if restore_phase or previous.is_empty() or checked.cold_simulation!=previous.cold_simulation or checked.cold_enabled!=previous.cold_enabled:
		_cold_elapsed=0.0
	_publish_climate()
	_publish_rain()
	splash.configure(checked.splash_visible,checked.rain_rate,checked.splash_quality,effective_soil(),checked.splash_strength,Vector2(checked.wind_x,checked.wind_z),checked.rain_speed,checked.rain_shelter,cold.cover.x if checked.cold_enabled else 0.0,checked.splash_animation,checked.splash_phase,restore_phase or previous.is_empty() or checked.splash_phase!=previous.splash_phase)
	splash.set_light(_scene.sun,_scene.cinematic._env)
	splash.tick(0.0,_scene.player.first_person_camera.global_position)
	ripples.configure(checked.puddles and checked.ripples,checked.ripple_animation,checked.rain_rate,checked.ripple_phase,restore_phase or previous.is_empty() or checked.ripple_phase!=previous.ripple_phase)
	_publish_ripples()
	return true

func _apply(data:Dictionary,previous:Dictionary)->bool:
	if previous.is_empty() or data.preset!=previous.preset:
		if not _scene.set_cinematic_state(data.preset,0.0): return _fail("Ambiance indisponible.")
	if previous.is_empty() or data.preset!=previous.preset or Profile.weather_overrides(data)!=Profile.weather_overrides(previous):
		if not _scene.cinematic.set_manual_overrides(data.preset,Profile.weather_overrides(data)): return _fail("Réglages météo refusés.")
	if not _apply_clouds(data,previous): return false
	if not _apply_lighting(data): return false
	_apply_terrain(data)
	_publish_organic_detail_lod()
	return true

func _apply_clouds(data:Dictionary,previous:Dictionary)->bool:
	var clouds=_scene.cinematic.clouds
	if _scene.clouds_enabled!=data.clouds and not _scene.set_clouds_enabled(data.clouds): return _fail("Nuages indisponibles.")
	if clouds.shape_mode!=data.cloud_shape and not clouds.set_shape_mode(data.cloud_shape): return _fail("Densité indisponible.")
	if clouds.cached_projection!=data.cached: clouds.set_cached_projection(data.cached)
	if clouds.soft_projection!=data.soft_shadows: clouds.set_soft_projection(data.soft_shadows)
	if clouds.shadows_enabled!=data.cloud_shadows: clouds.set_shadows(data.cloud_shadows)
	clouds.animation_enabled=data.cloud_animation
	var wind:=Vector2(data.wind_x,data.wind_z)
	if clouds.wind!=wind and not clouds.set_wind(wind): return _fail("Vent refusé.")
	if clouds.render_steps!=data.cloud_steps and not clouds.set_render_steps(data.cloud_steps): return _fail("Qualité des nuages refusée.")
	if previous.is_empty() or not is_equal_approx(float(data.cloud_time),float(previous.cloud_time)):
		if not clouds.set_time(data.cloud_time): return _fail("Phase refusée.")
	if data.clouds:
		if not _scene.set_native_cloud_shadows(data.receiver==0): return _fail("Projection indisponible.")
		if _scene.extended_cloud_receivers!=(data.receiver==2) and not _scene.set_extended_cloud_receivers(data.receiver==2): return _fail("Récepteurs PBR indisponibles.")
	return true

func _apply_lighting(data:Dictionary)->bool:
	var director=_scene.cinematic
	if director.key_fill_profile!=data.key_fill and not director.set_key_fill_profile(data.key_fill): return _fail("Modelé indisponible.")
	if director.daylight_profile!=data.daylight_balance and not director.set_daylight_profile(data.daylight_balance): return _fail("Irradiance indisponible.")
	if director.depth_profile!=data.depth and not director.set_depth_profile(data.depth): return _fail("Profondeur indisponible.")
	if director.soft_grade_active()!=data.grade and not director.set_soft_grade(data.grade): return _fail("Étalonnage indisponible.")
	if _scene.indirect_mode!=data.indirect and not _scene.set_indirect_mode(data.indirect): return _fail("Éclairage indirect indisponible.")
	if _scene.exposure_meter.mode!=data.exposure_mode and not _scene.set_adaptive_exposure(data.exposure_mode!=0,data.exposure_mode): return _fail("Exposition indisponible.")
	if _scene.local_fog_enabled!=data.local_fog and not _scene.set_local_fog(data.local_fog): return _fail("Brume indisponible.")
	if _scene.hdr_output.active()!=data.hdr:
		if data.hdr:
			if not _scene.hdr_output.apply(_scene.get_window(),true): return _fail("Demande HDR refusée.")
		else: _scene.hdr_output.restore()
	return true

func _apply_terrain(data:Dictionary)->void:
	var materials:Array[ShaderMaterial]=[_base_material]
	if _terrain.material_override!=_base_material: materials.append(_terrain.material_override as ShaderMaterial)
	var values:Dictionary={"snow_relief_enabled":data.snow_relief,"snow_relief_depth":data.snow_relief_depth,"puddles_enabled":data.puddles,"puddle_ripples_enabled":data.ripples,"puddle_ripple_strength":data.ripple_strength,"puddle_shelter":data.rain_shelter,"puddle_retention":data.puddle_retention,"puddle_roughness":data.puddle_roughness,"macro_strength":data.macro,"patch_strength":data.patch,"breakup_strength":data.breakup,"breakup_scale_m":data.breakup_scale,
		"normal_strengths":_base_uniforms.normal_strengths*data.normal_scale,"roughness_factors":_base_uniforms.roughness_factors*data.roughness_scale,"tile_scales":_base_uniforms.tile_scales*data.tile_scale}
	for material in materials:
		for key in values: material.set_shader_parameter(key,values[key])
		material.set_shader_parameter("organic_detail_lod",_organic_detail_lod and _litter_texture!=null)
		material.set_shader_parameter("terrain_sparse_layers",_terrain_sparse_layers)
		material.set_shader_parameter("litter_enabled",data.vegetation and _litter_texture!=null)
		material.set_shader_parameter("litter_senescence",data.vegetation_senescence)
		if _litter_texture!=null: material.set_shader_parameter("litter_field",_litter_texture)

## Internal A/B switch; not a new saved-profile field. Keep native and
## continuous receiver copies synchronized, including after a mode change.
func set_organic_detail_lod(enabled:bool)->void:
	_organic_detail_lod=enabled and RenderingServer.get_current_rendering_method()=="forward_plus" and _litter_texture!=null
	_publish_organic_detail_lod()

func _publish_organic_detail_lod()->void:
	if not is_instance_valid(_scene) or not is_instance_valid(_terrain): return
	var materials:Array[ShaderMaterial]=[_base_material]
	if _terrain.material_override!=_base_material: materials.append(_terrain.material_override as ShaderMaterial)
	for mat in vegetation._materials.values()+climate._rock_materials.values():
		materials.append(mat)
		if _scene.cloud_receivers._variants.has(mat): materials.append(_scene.cloud_receivers._variants[mat])
	for mat in materials:
		if mat.get_shader_parameter("organic_detail_lod")!=_organic_detail_lod: mat.set_shader_parameter("organic_detail_lod",_organic_detail_lod)

func set_terrain_sparse_layers(enabled:bool)->void:
	_terrain_sparse_layers=enabled and RenderingServer.get_current_rendering_method()=="forward_plus"
	if not is_instance_valid(_terrain): return
	for mat in [_base_material,_terrain.material_override]:
		if mat is ShaderMaterial: mat.set_shader_parameter("terrain_sparse_layers",_terrain_sparse_layers)

func _manual_soil(data:Dictionary)->float:
	return float(_scene.cinematic.state().profile.wetness) if data.weather_wetness else float(data.wetness)

func effective_soil()->float:
	return melt.ground_wetness(climate.soil) if settings.get("cold_enabled",false) and settings.get("melt_enabled",false) else climate.soil

func _publish_climate()->void:
	var soil:=effective_soil()
	for material in [_base_material,_terrain.material_override]:
		if material is ShaderMaterial and material.get_shader_parameter("wetness")!=soil:
			material.set_shader_parameter("wetness",soil)
	climate.publish(_scene.cloud_receivers,settings.rain_shelter)
	climate.publish_rocks(_scene.cloud_receivers,settings.vegetation)
	vegetation.publish(_scene.cloud_receivers,climate.surfaces)
	_publish_cold()

func _publish_cold()->void:
	cold.publish([_base_material,_terrain.material_override]+climate._published.keys()+vegetation._published,settings.cold_enabled,settings.rain_shelter)
	splash.set_surface(effective_soil(),cold.cover.x if settings.cold_enabled else 0.0)

func tick(delta:float)->void:
	if settings.is_empty() or not is_instance_valid(_scene): return
	rain.tick(delta,_scene.player.first_person_camera.global_position)
	snow.tick(delta,_scene.player.first_person_camera.global_position)
	splash.tick(delta,_scene.player.first_person_camera.global_position)
	if ripples.tick(delta): _publish_ripples()
	climate.tick_runoff(delta)
	vegetation.tick(delta)
	vegetation_lod.tick(delta,_scene.player.first_person_camera.global_position)
	vegetation_shadow_lod.tick(delta,_scene.player.first_person_camera.global_position,_scene.sun.global_basis.z)
	if settings.cold_enabled and settings.cold_simulation:
		_cold_elapsed+=delta
		if _cold_elapsed>=0.1:
			var before:=cold.cover.x
			cold.tick(_cold_elapsed,settings.air_temperature,settings.surface_temperature,settings.relative_humidity,settings.snowfall)
			if settings.melt_enabled:
				melt.advance(_cold_elapsed,before,cold.cover.x,settings.melt_retention,settings.melt_drain_time)
				_publish_climate()
			else:
				_publish_cold()
			_cold_elapsed=0.0
	if settings.rain_simulation:
		_climate_elapsed+=delta
		if _climate_elapsed>=0.1:
			climate.tick(_climate_elapsed,settings.rain_rate,settings.wet_time,settings.dry_time)
			_climate_elapsed=0.0
			_publish_climate()
	var projection=_scene.cinematic.clouds.projection
	var strips:int=adaptive_values.get("projection_strips",settings.projection_strips)
	if projection.state().strips!=strips and not projection.state().pending:
		if not projection.set_strips(strips): last_error="Découpage de projection refusé."

func start_adaptive(target:int)->bool:
	if settings.is_empty() or not is_instance_valid(_scene) or target not in Adaptive.TARGETS: return false
	if adaptive.enabled and not stop_adaptive(): return false
	if not adaptive.start(target): return false
	adaptive_values=Adaptive.effective(settings,2)
	return true

func stop_adaptive()->bool:
	if not adaptive.enabled: return true
	if not _apply_adaptive_values(Adaptive.effective(settings,2)): return _fail("Restauration du budget manuel refusée.")
	adaptive.stop()
	adaptive_values.clear()
	return true

func observe_adaptive(delta:float,gpu_ms:float,valid:bool)->void:
	if not adaptive.enabled: return
	var old_tier:=adaptive.tier
	var next:=adaptive.observe(delta,gpu_ms,valid)
	if next<0: return
	var next_values:=Adaptive.effective(settings,next)
	if next_values==adaptive_values: return
	if not _apply_adaptive_values(next_values):
		_apply_adaptive_values(adaptive_values)
		adaptive.tier=old_tier
		adaptive.transitions-=1
		adaptive.reset_window()
		last_error="Adaptation graphique refusée."
		return
	adaptive_values=next_values

func _apply_adaptive_values(values:Dictionary)->bool:
	# Only the five budget fields are touched. No full profile apply, reseed,
	# weather time reset, or renderer/lighting mode changes.
	var clouds=_scene.cinematic.clouds
	var wind:=Vector2(settings.wind_x,settings.wind_z)
	if not clouds.set_render_steps(values.cloud_steps): return false
	if not clouds.set_adaptive_sampling_scale(float(values.cloud_steps)/float(settings.cloud_steps)): return false
	if not rain.configure(settings.rain_visible,settings.rain_rate,values.rain_quality,wind,settings.rain_speed,settings.rain_opacity,settings.rain_shelter): return false
	if not snow.configure(settings.snow_visible,settings.snowfall,values.snow_quality,wind,settings.snow_speed,settings.snow_opacity,settings.rain_shelter): return false
	if not splash.configure(settings.splash_visible,settings.rain_rate,values.splash_quality,effective_soil(),settings.splash_strength,wind,settings.rain_speed,settings.rain_shelter,cold.cover.x if settings.cold_enabled else 0.0,settings.splash_animation,settings.splash_phase,false): return false
	var projection=clouds.projection
	if not projection.state().pending and not projection.set_strips(values.projection_strips): return false
	return true

func snapshot()->Dictionary:
	var result:=settings.duplicate(true)
	if not result.is_empty():
		result.cloud_time=clampf(float(_scene.cinematic.clouds.state().time),0.0,7200.0)
		result.ripple_phase=ripples.phase
		result.runoff_phase=climate.runoff_phase
		result.vegetation_phase=vegetation.phase
		result.melt_water=melt.water
		result.splash_phase=splash.state().phase
	if not result.is_empty() and result.rain_simulation:
		result.wetness=climate.soil
		result.surface_wetness=climate.surfaces
	if not result.is_empty() and result.cold_simulation:
		result.snow_cover=cold.cover.x
		result.frost_cover=cold.cover.y
		result.condensation=cold.cover.z
	return result

func _publish_ripples()->void:
	var materials:Array[ShaderMaterial]=[_base_material]
	if _terrain.material_override!=_base_material: materials.append(_terrain.material_override as ShaderMaterial)
	for material in materials:
		material.set_shader_parameter("puddle_ripple_phase",ripples.phase)
		material.set_shader_parameter("puddle_ripple_rate",ripples.rate)

func restore()->void:
	set_organic_detail_lod(false)
	set_terrain_sparse_layers(false)
	adaptive.stop()
	adaptive_values.clear()
	rain.stop()
	snow.stop()
	splash.stop()
	cold.restore()
	vegetation_shadow_lod.restore()
	vegetation_lod.restore()
	vegetation.restore()
	climate.restore()

func _publish_rain()->void:
	rain.configure(settings.rain_visible,settings.rain_rate,settings.rain_quality,Vector2(settings.wind_x,settings.wind_z),settings.rain_speed,settings.rain_opacity,settings.rain_shelter)
	rain.set_light(_scene.sun,_scene.cinematic._env)
	rain.tick(0.0,_scene.player.first_person_camera.global_position)
	# Snowfall is an explicit artist input, independent of rain. Cold simulation
	# uses the same rate but determines whether deposited snow can persist.
	snow.configure(settings.snow_visible,settings.snowfall,settings.snow_quality,Vector2(settings.wind_x,settings.wind_z),settings.snow_speed,settings.snow_opacity,settings.rain_shelter)
	snow.set_light(_scene.sun,_scene.cinematic._env)
	snow.tick(0.0,_scene.player.first_person_camera.global_position)

func change_preset(data:Dictionary,index:int)->Dictionary:
	var result:=data.duplicate(true)
	var defaults:=Profile.defaults(index)
	if defaults.is_empty(): return {}
	for key in Profile.WEATHER_NUMBERS: result[key]=defaults[key]
	for key in Profile.COLORS: result[key]=defaults[key]
	result.preset=index
	return result

func _fail(reason:String)->bool:
	last_error=reason
	return false
