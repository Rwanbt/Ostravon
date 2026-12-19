extends "res://labs/material_lab/industrial_playable.gd"
## Local outdoor test. Reuses the real FPS controller and the established outpost.
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const Details=preload("res://labs/material_lab/cinematic_landscape_details.gd")
const BounceBalance=preload("res://systems/lighting/cinematic_bounce_balance.gd")
const PassageFixtures=preload("res://systems/lighting/cinematic_passage_fixtures.gd")
const LocalBounce=preload("res://systems/lighting/cinematic_local_bounce.gd")
const Indirect=preload("res://systems/lighting/cinematic_indirect.gd")
const LocalFog=preload("res://systems/lighting/cinematic_local_fog.gd")
const Exposure=preload("res://systems/lighting/cinematic_exposure.gd")
const HdrOutput=preload("res://systems/lighting/cinematic_hdr_output.gd")
const CloudReceivers=preload("res://systems/lighting/cinematic_cloud_receivers.gd")
const OUTDOOR_SPAWN:=Vector2(-16,15)
# The landscape expands the passage shadow range from 24 m to 110 m.
# Qualify its bias separately: the passage value causes terrain self-shadowing.
const LANDSCAPE_SHADOW_BIAS:=0.10
var landscape_ready:=false
var indirect:=Indirect.new()
var balanced_bounce:=BounceBalance.new()
var local_bounce:=LocalBounce.new()
var passage_fixtures:=PassageFixtures.new()
var indirect_mode:=0
var exposure_meter:=Exposure.new()
var hdr_output:=HdrOutput.new()
var native_cloud_shadows:=true
var extended_cloud_receivers:=false
var cloud_receivers:=CloudReceivers.new()
var _light_masks:Dictionary={}
const INDIRECT_NAMES:=["OFF","SSR","SDFGI","SDFGI + SSR","SSIL","SSIL + SSR","REBONDS LOCAUX","REBONDS + SSIL","LUMIÈRE SPATIALE"]
var terrain:Node3D
var details:Node3D
var local_fog_enabled:=true
var clouds_enabled:=true
var fog_profiles:Array=[]
var _fog_profile_index:=-2

func _ready()->void:
	super._ready()
	if not ready_ok:
		return
	terrain=Terrain.build(true)
	if terrain==null:
		push_error("Verified landscape terrain unavailable")
		return
	add_child(terrain)
	details=Details.build()
	if details==null:
		push_error("Landscape dressing unavailable")
		return
	add_child(details)
	# Replace the courtyard-only invisible boundary with a near-physics limit.
	var old:=stage.get_node_or_null("PlayableCollision/ReviewBoundary")
	if old!=null:
		old.free()
	_create_boundary()
	player.first_person_camera.far=1800.0
	sun.directional_shadow_max_distance=110.0
	sun.shadow_bias=LANDSCAPE_SHADOW_BIAS
	var y:=Terrain.height_at(OUTDOOR_SPAWN.x,OUTDOOR_SPAWN.y)
	player.set_spawn_transform(Transform3D(Basis(Vector3.UP,-0.18),Vector3(OUTDOOR_SPAWN.x,y+0.04,OUTDOOR_SPAWN.y)))
	cinematic.landscape_scale=true
	fog_profiles=LocalFog.valley_profiles()
	# Near and middle terrain bands: keep all three within the 240m
	# volumetric range. Far mountains use non-volumetric aerial perspective.
	var centers:=[Vector3(-19,0,-55),Vector3(24,0,-115),Vector3(-31,0,-180)]
	var sizes:=[Vector3(100,14,66),Vector3(125,17,76),Vector3(145,20,90)]
	for i in fog_profiles.size():
		fog_profiles[i].position=centers[i]
		fog_profiles[i].size=sizes[i]
		fog_profiles[i].density=[0.009,0.007,0.005][i]
		fog_profiles[i].edge_fade=0.4
	# Align authored volumes to terrain elevation; no independent simulation.
	for profile:Dictionary in fog_profiles:
		var p:Vector3=profile.position
		p.y=Terrain.height_at(p.x,p.z)+float(profile.size.y)*0.52
		profile.position=p
	landscape_ready=true
	if RenderingServer.get_current_rendering_method()=="gl_compatibility": clouds_enabled=false
	set_cinematic_state(0,0.0)
	_refresh_notice()

func _create_boundary()->void:
	var body:=StaticBody3D.new()
	body.name="LandscapeReviewBoundary"
	body.collision_layer=1
	body.collision_mask=0
	add_child(body)
	for i in 4:
		var shape:=BoxShape3D.new()
		shape.size=Vector3(0.3,160,96) if i<2 else Vector3(96,160,0.3)
		var collider:=CollisionShape3D.new()
		collider.shape=shape
		collider.position=Vector3(-48.0 if i==0 else (48.0 if i==1 else 0.0),0,-48.0 if i==2 else (48.0 if i==3 else 0.0))
		body.add_child(collider)

func _refresh_notice()->void:
	super._refresh_notice()
	if is_instance_valid(_notice):
		_notice.text+="   F11 : brume "+("ON" if local_fog_enabled else "OFF")+"   F12 : nuages "+("ON" if clouds_enabled else "OFF")+"   F5 : "+INDIRECT_NAMES[indirect_mode]
		_notice.text+="   Maj+F10 : expo "+(["FIXE/ZONE","AUTO DOUX","AUTO LARGE"][exposure_meter.mode] if exposure_meter.active() else "FIXE/ZONE")
		_notice.text+="   Ctrl+F10 : étalonnage "+("DOUX" if cinematic.soft_grade_active() else "RÉF")
		_notice.text+="   Maj+F12 : nuages "+["RÉF","DÉTAIL","VOLUME 3D","SCULPTÉ","ATMOSPHÉRIQUE"][cinematic.clouds.shape_mode]
		_notice.text+="   Ctrl+F12 : ombre "+("DIFFUSE" if cinematic.clouds.soft_projection else "NETTE")+"   Ctrl+F11 : profondeur "+("ON" if cinematic.depth_profile else "OFF")
		var hdr:=HdrOutput.capabilities(get_window())
		_notice.text+="   Maj+F11 : HDR "+("ACTIF" if hdr.get("enabled",false) else ("SDR (repli)" if hdr_output.active() else "RÉF"))
		_notice.text+="   Ctrl+Maj+F12 : projection "+("CACHE" if cinematic.clouds.cached_projection else "DIRECTE")
		_notice.text+="   Ctrl+Maj+F11 : récepteur "+("NATIF" if native_cloud_shadows else ("PBR CONTINU" if extended_cloud_receivers else "TERRAIN CONTINU"))
		_notice.text+="   Alt+F11 : nuages "+("1/4 RÉSOLUTION" if cinematic.clouds.quarter_resolution else "1/2 RÉSOLUTION")
		_notice.text+="   Alt+F12 : atlas solaire "+("ON" if cinematic.clouds.solar_atlas_enabled else "OFF")
		_notice.text+="   Ctrl+F5 : lumière "+("MODELÉ" if cinematic.key_fill_profile else "RÉF")

func _unhandled_key_input(event:InputEvent)->void:
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.alt_pressed and event.physical_keycode==KEY_F11:
		cinematic.clouds.set_quarter_resolution(not cinematic.clouds.quarter_resolution)
		_refresh_notice()
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.alt_pressed and event.physical_keycode==KEY_F12:
		cinematic.clouds.set_solar_atlas(not cinematic.clouds.solar_atlas_enabled)
		_refresh_notice()
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.physical_keycode==KEY_F5:
		cinematic.set_key_fill_profile(not cinematic.key_fill_profile)
		_refresh_notice()
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.shift_pressed and event.physical_keycode==KEY_F11:
		if native_cloud_shadows: set_native_cloud_shadows(false)
		elif not extended_cloud_receivers: set_extended_cloud_receivers(true)
		else: set_native_cloud_shadows(true)
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.shift_pressed and event.physical_keycode==KEY_F12:
		cinematic.clouds.set_cached_projection(not cinematic.clouds.cached_projection)
		_refresh_notice()
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.shift_pressed and not event.ctrl_pressed and event.physical_keycode==KEY_F11:
		if hdr_output.active(): hdr_output.restore()
		else: hdr_output.apply(get_window(),RenderingServer.get_current_rendering_method()=="forward_plus")
		_refresh_notice()
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.physical_keycode==KEY_F12:
		cinematic.clouds.set_soft_projection(not cinematic.clouds.soft_projection)
		_refresh_notice()
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.physical_keycode==KEY_F11:
		cinematic.set_depth_profile(not cinematic.depth_profile)
		_refresh_notice()
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F12 and event.shift_pressed:
		cinematic.clouds.set_shape_mode((cinematic.clouds.shape_mode+1)%5)
		_refresh_notice()
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F10 and event.ctrl_pressed:
		cinematic.set_soft_grade(not cinematic.soft_grade_active())
		_refresh_notice()
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F10 and event.shift_pressed:
		var next_mode: int=(exposure_meter.mode+1)%3 if exposure_meter.active() else Exposure.Mode.COMFORT
		set_adaptive_exposure(next_mode!=Exposure.Mode.FIXED,next_mode)
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F5:
		set_indirect_mode((indirect_mode+1)%INDIRECT_NAMES.size())
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F11:
		set_local_fog(not local_fog_enabled)
		get_viewport().set_input_as_handled()
		return
	if landscape_ready and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F12:
		set_clouds_enabled(not clouds_enabled)
		get_viewport().set_input_as_handled()
		return
	super._unhandled_key_input(event)

func set_cinematic_state(index:int,seconds:float=2.5)->bool:
	if index<0:
		cloud_receivers.restore()
		extended_cloud_receivers=false
		exposure_meter.restore()
		set_indirect_mode(0)
		_set_cloud_light_masks(false)
	var ok:=super.set_cinematic_state(index,seconds)
	if ok and landscape_ready:
		_update_local_fog()
		if index>=0 and clouds_enabled and not _activate_clouds():
			push_warning("Cloud layer unavailable")
			clouds_enabled=false
	return ok

func set_adaptive_exposure(enabled:bool,profile:int=Exposure.Mode.COMFORT)->bool:
	if not enabled:
		exposure_meter.restore()
		_refresh_notice()
		return true
	if not landscape_ready or not cinematic.active: return false
	if profile not in [Exposure.Mode.COMFORT,Exposure.Mode.WIDE]: return false
	var ok:=exposure_meter.select(profile) if exposure_meter.active() else exposure_meter.apply(player.first_person_camera,RenderingServer.get_current_rendering_method()=="forward_plus",profile)
	_refresh_notice()
	return ok

func set_indirect_mode(mode:int)->bool:
	if mode<0 or mode>=INDIRECT_NAMES.size(): return false
	if mode==0:
		passage_fixtures.restore()
		local_bounce.restore()
		balanced_bounce.restore()
		indirect.restore()
		indirect_mode=0
		_refresh_notice()
		return true
	if not landscape_ready or not cinematic.active: return false
	var world:WorldEnvironment
	for child in get_children():
		if child is WorldEnvironment: world=child
	if world==null: return false
	var desktop:=RenderingServer.get_current_rendering_method()=="forward_plus"
	if not desktop: return false
	passage_fixtures.restore()
	local_bounce.restore()
	balanced_bounce.restore()
	indirect.restore()
	var ok:bool
	if mode>=6:
		ok=local_bounce.start(stage,desktop,mode==8)
		if ok and mode==8: ok=passage_fixtures.start(stage,desktop)
		if ok and mode==7: ok=balanced_bounce.apply(world.environment,false,desktop)
		if ok: local_bounce.tick(0.1,sun,world.environment,cinematic.clouds)
		else:
			passage_fixtures.restore()
			local_bounce.restore()
	else:
		ok=balanced_bounce.apply(world.environment,mode==5,desktop) if mode>=4 else indirect.apply(world.environment,mode,desktop)
	indirect_mode=mode if ok else 0
	_refresh_notice()
	return ok

func _set_cloud_light_masks(enabled:bool)->void:
	if enabled:
		if not _light_masks.is_empty(): return
		for node in find_children("*","Light3D",true,false):
			var light:=node as Light3D
			_light_masks[light]=light.shadow_caster_mask
			if light==sun: light.shadow_caster_mask|=1<<19
			else: light.shadow_caster_mask&=~(1<<19)
	else:
		for light in _light_masks:
			if is_instance_valid(light): light.shadow_caster_mask=_light_masks[light]
		_light_masks.clear()

func _activate_clouds()->bool:
	if not cinematic.set_clouds(self,true): return false
	if native_cloud_shadows:
		_set_cloud_light_masks(true)
		var center:=Vector2(player.position.x,player.position.z)
		if cinematic.clouds.attach_native(Terrain.height_at,center): return true
		_set_cloud_light_masks(false)
		cinematic.set_clouds(self,false)
		return false
	var mesh:=terrain.get_node_or_null("Landscape") as MeshInstance3D
	if not cinematic.clouds.attach_terrain(mesh):
		cinematic.set_clouds(self,false)
		return false
	return true

## Explicit terrain-only comparison: never combine its direct attenuation
## with native cloud casters. Other meshes keep their ordinary lighting.
func set_native_cloud_shadows(enabled:bool)->bool:
	if not landscape_ready or not cinematic.active or not clouds_enabled: return false
	if native_cloud_shadows==enabled: return true
	if enabled:
		cloud_receivers.restore()
		extended_cloud_receivers=false
	var previous:=native_cloud_shadows
	native_cloud_shadows=enabled
	if not enabled: _set_cloud_light_masks(false)
	if not _activate_clouds():
		native_cloud_shadows=previous
		_activate_clouds()
		return false
	_refresh_notice()
	return true

func set_extended_cloud_receivers(enabled:bool)->bool:
	if not enabled:
		cloud_receivers.restore()
		extended_cloud_receivers=false
		_refresh_notice()
		return true
	if not landscape_ready or not cinematic.active or not clouds_enabled or native_cloud_shadows or RenderingServer.get_current_rendering_method()!="forward_plus": return false
	if extended_cloud_receivers: return true
	if not cloud_receivers.attach(stage,details):
		cloud_receivers.restore()
		return false
	extended_cloud_receivers=true
	cloud_receivers.update(cinematic.clouds)
	_refresh_notice()
	return true

func set_clouds_enabled(enabled:bool)->bool:
	if enabled and not cinematic.active: return false
	if not (_activate_clouds() if enabled else cinematic.set_clouds(self,false)): return false
	if not enabled:
		cloud_receivers.restore()
		extended_cloud_receivers=false
		_set_cloud_light_masks(false)
	clouds_enabled=enabled
	_refresh_notice()
	return true

func set_local_fog(enabled:bool)->bool:
	local_fog_enabled=enabled
	_fog_profile_index=-2
	_update_local_fog()
	_refresh_notice()
	return true

func _update_local_fog()->void:
	if not landscape_ready: return
	var index:=cinematic_index if local_fog_enabled else -1
	if _fog_profile_index==index: return
	_fog_profile_index=index
	if index<0:
		LocalFog.clear(self)
		return
	var profiles:=fog_profiles.duplicate(true)
	var factor:float=[0.6,1.0,0.85][index]
	for p:Dictionary in profiles:
		p.density=float(p.density)*factor
	if not LocalFog.apply(self,profiles,true,RenderingServer.get_current_rendering_method()=="forward_plus"):
		push_warning("Local fog configuration rejected")

func _process(delta:float)->void:
	super._process(delta)
	if local_bounce.active() and cinematic.active: local_bounce.tick(delta,sun,cinematic._env,cinematic.clouds)
	if extended_cloud_receivers: cloud_receivers.update(cinematic.clouds)
	_update_local_fog()

func _exit_tree()->void:
	passage_fixtures.restore()
	local_bounce.restore()
	cloud_receivers.restore()
	hdr_output.restore()
	exposure_meter.restore()
	_set_cloud_light_masks(false)
	balanced_bounce.restore()
	indirect.restore()
	super._exit_tree()
