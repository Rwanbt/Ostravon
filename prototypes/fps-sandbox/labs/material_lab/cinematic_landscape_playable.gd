extends "res://labs/material_lab/industrial_playable.gd"
## Local outdoor test. Reuses the real FPS controller and the established outpost.
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const Details=preload("res://labs/material_lab/cinematic_landscape_details.gd")
const LocalFog=preload("res://systems/lighting/cinematic_local_fog.gd")
const OUTDOOR_SPAWN:=Vector2(-16,15)
var landscape_ready:=false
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
		_notice.text+="   F11 : brume "+("ON" if local_fog_enabled else "OFF")+"   F12 : nuages "+("ON" if clouds_enabled else "OFF")

func _unhandled_key_input(event:InputEvent)->void:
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
	var ok:=super.set_cinematic_state(index,seconds)
	if ok and landscape_ready:
		_update_local_fog()
		if index>=0 and clouds_enabled and not _activate_clouds():
			push_warning("Cloud layer unavailable")
			clouds_enabled=false
	return ok

func _activate_clouds()->bool:
	if not cinematic.set_clouds(self,true): return false
	var mesh:=terrain.get_node_or_null("Landscape") as MeshInstance3D
	if not cinematic.clouds.attach_terrain(mesh):
		cinematic.set_clouds(self,false)
		return false
	return true

func set_clouds_enabled(enabled:bool)->bool:
	if enabled and not cinematic.active: return false
	if not (_activate_clouds() if enabled else cinematic.set_clouds(self,false)): return false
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
	_update_local_fog()

func _exit_tree()->void:
	super._exit_tree()
