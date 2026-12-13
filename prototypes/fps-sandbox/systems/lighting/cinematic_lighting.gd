extends RefCounted
## Independent lighting director. The caller owns the world and sun.
## No scene, material, camera DOF, global project settings or render backend changes.
const Daylight=preload("res://systems/lighting/cinematic_daylight_balance.gd")
const Presets=preload("res://systems/lighting/cinematic_presets.gd")
const Atmosphere=preload("res://systems/lighting/cinematic_atmosphere.gd")
const Clouds=preload("res://systems/lighting/cinematic_cloud_layer.gd")
const Zones=preload("res://systems/lighting/cinematic_zone.gd")
const SUN_KEYS:=["transform","light_color","light_energy","light_angular_distance"]
const GRADE_KEYS:=["tonemap_agx_contrast","adjustment_enabled","adjustment_brightness","adjustment_contrast","adjustment_saturation","adjustment_color_correction"]
const SOFT_CONTRAST:=1.10
var _world:WorldEnvironment
var _sun:DirectionalLight3D
var _reference:Environment
var _env:Environment
var _original:Dictionary={}
var _desktop:=false
var _current:Dictionary={}
var _from:Dictionary={}
var _target:Dictionary={}
var _duration:=0.0
var _elapsed:=0.0
var _interval:=0.0
var _zone:Dictionary={"weight":0.0,"exposure_ev":0.0,"fog_multiplier":1.0}
var zones:Array=[]
var preset_index:=0
var active:=false
## Outdoor scale for kilometre-sized review scenes; set before start.
var landscape_scale:=false
var clouds:=Clouds.new()
var _cloud_parent:Node3D
var _grade_reference:Dictionary={}
var depth_profile:=false
var key_fill_profile:=false
var daylight_profile:=false
var _contact_reference:Dictionary={}
const CONTACT_KEYS:=["ssao_enabled","ssao_radius","ssao_intensity","ssao_power","ssao_detail","ssao_horizon","ssao_sharpness","ssao_light_affect","ssao_ao_channel_affect"]

func start(world:WorldEnvironment,sun:DirectionalLight3D,index:int,desktop:bool)->bool:
	if active or not is_instance_valid(world) or not is_instance_valid(sun) or world.environment==null:
		return false
	var p:=Presets.profile(index)
	if p.is_empty() or world.environment.sdfgi_enabled or world.environment.ssr_enabled: return false
	_world=world
	_sun=sun
	_reference=world.environment
	_env=_reference.duplicate(false) as Environment
	_desktop=desktop
	for key in SUN_KEYS:
		_original[key]=sun.get(key)
	_current=p
	_target=p.duplicate(true)
	_from=p.duplicate(true)
	_zone={"weight":0.0,"exposure_ev":0.0,"fog_multiplier":1.0}
	_elapsed=0.0
	_duration=0.0
	_interval=0.0
	preset_index=index
	if not _apply_profile():
		_env=null
		_reference=null
		return false
	_world.environment=_env
	active=true
	return true

func select(index:int,seconds:float=2.5)->bool:
	var p:=Presets.profile(index)
	if not active or p.is_empty() or not is_finite(seconds) or seconds<0.0 or seconds>60.0:
		return false
	_from=_current.duplicate(true)
	_target=p
	_duration=seconds
	_elapsed=0.0
	_interval=0.0
	preset_index=index
	if seconds==0.0:
		_current=p.duplicate(true)
		return _apply_profile()
	return true

## Lab edits replace the active weather target atomically, not the presets.
func set_manual_overrides(index:int,overrides:Dictionary)->bool:
	if not active: return false
	var next:=Presets.with_overrides(index,overrides)
	if next.is_empty(): return false
	var previous:=_current
	_current=next
	if not _apply_profile():
		_current=previous
		_apply_profile()
		return false
	_target=next.duplicate(true)
	_from=next.duplicate(true)
	_duration=0.0
	_elapsed=0.0
	_interval=0.0
	preset_index=index
	return true

func tick(delta:float,position:Vector3)->bool:
	if not active or not is_finite(delta) or delta<0.0 or not position.is_finite() or not is_instance_valid(_world) or not is_instance_valid(_sun):
		return false
	_zone=Zones.transition(_zone,Zones.sample(position,zones),delta,2.0,1.0)
	if _elapsed<_duration:
		_elapsed=minf(_elapsed+delta,_duration)
		var t:=_elapsed/_duration
		_current=Presets.blend(_from,_target,t*t*(3.0-2.0*t))
		_interval+=delta
		# Limit sky resource invalidation during a transition; exposure is smooth each frame.
		if _interval>=0.1 or _elapsed==_duration:
			_interval=0.0
			if not _apply_profile(): return false
	_env.tonemap_exposure=clampf(float(_current.exposure)*pow(2.0,float(_zone.exposure_ev)),0.25,4.0)
	clouds.tick(delta,position)
	return true

func _apply_profile()->bool:
	var data:Dictionary={}
	for k in ["sky_energy","turbidity","exposure","ambient_energy","ambient_color","fog_density","fog_color",
		"fog_height_density","fog_aerial_perspective","volumetric_density","volumetric_albedo","volumetric_anisotropy"]:
		data[k]=_current[k]
	data.merge({"fog_enabled":true,"fog_height":1.0,"volumetric_enabled":true,"volumetric_length":64.0,
		"ambient_sky_contribution":0.6},true)
	if soft_grade_active(): data["agx_contrast"]=SOFT_CONTRAST
	if landscape_scale:
		# Distance fog remains visible over hundreds of metres, not just the sas.
		data["sky_energy"]=minf(float(data.sky_energy)*2.65,4.0)
		data["rayleigh_coefficient"]=3.0
		data["mie_coefficient"]=0.015
		data["fog_aerial_perspective"]=0.28
		data["fog_density"]=float(data.fog_density)*0.19
		data["fog_height_density"]=float(data.fog_height_density)*0.06
		data["volumetric_density"]=float(data.volumetric_density)*0.15
		data["volumetric_length"]=240.0
		data["fog_sun_scatter"]=0.18
		if depth_profile:
			data["fog_aerial_perspective"]=0.62
			data["fog_density"]=float(data.fog_density)*1.12
			data["fog_sun_scatter"]=0.26
	var key:Dictionary={"sun_color":_current.sun_color,"sun_energy":_current.sun_energy}
	if key_fill_profile or daylight_profile:
		# Independent opt-in mode; no stacking of two light balance curves.
		var shaped:=Daylight.evaluate(_current) if daylight_profile else key_fill(_current)
		data["ambient_energy"]=shaped.ambient_energy
		data["ambient_color"]=shaped.ambient_color
		data["ambient_sky_contribution"]=shaped.sky_contribution
		key=shaped
	clouds.restore_physical()
	if not Atmosphere.apply_environment(_env,data,_desktop):
		if clouds.active: clouds.reapply(_current)
		return false
	_sun.rotation_degrees=Vector3(-float(_current.sun_elevation),float(_current.sun_azimuth),0)
	_sun.light_color=key.sun_color
	_sun.light_energy=key.sun_energy
	_sun.light_angular_distance=_current.sun_size
	if clouds.active:
		clouds.set_coverage(_cloud_coverage())
		clouds.reapply(_current)
	return true

## Subtle daylight key/fill shaping in light space rather than post grading.
## Overcast light retains a much softer ratio than clear or late-day sun.
static func key_fill(profile:Dictionary)->Dictionary:
	var clear:=1.0-smoothstep(0.43,0.73,float(profile.cloud_coverage))
	var sun_color:Color=profile.sun_color
	var ambient:Color=profile.ambient_color
	return {"sun_color":sun_color.lerp(Color(1.0,0.90,0.76),0.18*clear),
		"sun_energy":float(profile.sun_energy)*lerpf(1.0,1.08,clear),
		"ambient_energy":float(profile.ambient_energy)*lerpf(0.96,0.76,clear),
		"ambient_color":ambient.lerp(Color(0.68,0.78,0.92),0.22*clear),
		"sky_contribution":lerpf(0.60,0.72,clear)}

func set_key_fill_profile(enabled:bool)->bool:
	if not active: return false
	if enabled==key_fill_profile: return true
	key_fill_profile=enabled
	return _apply_profile()

func set_daylight_profile(enabled:bool)->bool:
	if not active: return false
	if enabled==daylight_profile: return true
	daylight_profile=enabled
	if _apply_profile(): return true
	daylight_profile=not enabled
	_apply_profile()
	return false

## Independent reversible depth/contact-lighting experiment. No production settings.
func set_depth_profile(enabled:bool)->bool:
	if not active or (enabled and not _desktop): return false
	if enabled==depth_profile: return true
	if enabled:
		for key in CONTACT_KEYS: _contact_reference[key]=_env.get(key)
		_env.ssao_enabled=true
		_env.ssao_radius=0.65
		_env.ssao_intensity=1.15
		_env.ssao_power=1.2
		_env.ssao_detail=0.45
		_env.ssao_horizon=0.06
		_env.ssao_sharpness=0.85
		_env.ssao_light_affect=0.0
		_env.ssao_ao_channel_affect=0.0
	else:
		for key in _contact_reference: _env.set(key,_contact_reference[key])
		_contact_reference.clear()
	depth_profile=enabled
	clouds.set_cinematic_scatter(enabled)
	return _apply_profile()

## The grade is an independent lab comparison, not a production preset.
func set_soft_grade(enabled:bool)->bool:
	if not active: return false
	if enabled:
		if _grade_reference.is_empty():
			for key in GRADE_KEYS: _grade_reference[key]=_env.get(key)
		_apply_grade()
	elif not _grade_reference.is_empty():
		for key in GRADE_KEYS: _env.set(key,_grade_reference[key])
		_grade_reference.clear()
	return true

func soft_grade_active()->bool:
	return not _grade_reference.is_empty()

func _apply_grade()->void:
	_env.tonemap_agx_contrast=SOFT_CONTRAST
	_env.adjustment_brightness=1.0
	_env.adjustment_contrast=1.0
	_env.adjustment_saturation=1.06
	_env.adjustment_color_correction=null
	_env.adjustment_enabled=true

func _cloud_coverage()->float:
	# Use a dedicated weather parameter, independent of sun luminance.
	return float(_current.get("cloud_coverage",0.43))

func set_clouds(parent:Node3D,enabled:bool)->bool:
	if not enabled:
		clouds.stop()
		_cloud_parent=null
		return true
	if not active or not landscape_scale or not is_instance_valid(parent):
		return false
	if clouds.active: return true
	_cloud_parent=parent
	if not clouds.start(parent,_env,_sun,_desktop):
		_cloud_parent=null
		return false
	clouds.set_coverage(_cloud_coverage())
	clouds.reapply(_current)
	return true

func state()->Dictionary:
	return {"active":active,"preset":preset_index,"transition":0.0 if _duration<=0.0 else _elapsed/_duration,
		"exposure":_env.tonemap_exposure if active else 1.0,"zone":_zone.duplicate(true),"profile":_current.duplicate(true)}

func stop()->void:
	if not active: return
	# Stop cloud projection before restoring profiles: at scene exit the sun
	# may already be detached, so do not reapply cloud world transforms.
	clouds.stop()
	set_daylight_profile(false)
	set_key_fill_profile(false)
	set_depth_profile(false)
	set_soft_grade(false)
	_cloud_parent=null
	if is_instance_valid(_world): _world.environment=_reference
	if is_instance_valid(_sun):
		for k in _original: _sun.set(k,_original[k])
	active=false
	_env=null
	_reference=null
	_original.clear()
