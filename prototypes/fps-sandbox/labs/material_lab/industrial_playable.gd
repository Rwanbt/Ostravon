extends Node3D
## Local FPS visual qualification. Uses the real Ostravon controller and settings.
## No production/network integration, local review textures required.
const Scene=preload("res://labs/material_lab/material_realism_scene.gd")
const Passage=preload("res://labs/material_lab/realism_industrial_passage.gd")
const Art=preload("res://labs/material_lab/industrial_art_direction.gd")
const ArtLight=preload("res://labs/material_lab/industrial_art_lighting.gd")
const Cinematic=preload("res://systems/lighting/cinematic_lighting.gd")
const Bounce=preload("res://labs/material_lab/industrial_bounce_lighting.gd")
const PlayerScene=preload("res://player/fps_player.tscn")
const SPAWN:=Vector3(0,0.04,5.5)
var player:FpsController
var controls:LocalFpsInput
var stage:Node3D
var collision_report:Dictionary={}
var sun:DirectionalLight3D
var hud:PlayerHud
var ready_ok:=false
var gi_enabled:=false
var _notice:Label
var material_weathered:=true
var art_enabled:=false
var cinematic:=Cinematic.new()
var cinematic_index:=-1
var art_report:Dictionary={}
var _review_meshes:Array[MeshInstance3D]=[]
var _clean_materials:Array[Material]=[]
var _aged_materials:Array[Material]=[]

func _ready()->void:
	if not OS.has_feature("editor"):
		push_warning("Industrial walk is local editor review only.")
		return
	var lib:=Scene.load_library()
	if not lib.has_all(Scene.RgbReview.IDS):
		push_error("Pinned local material library unavailable.")
		return
	stage=Passage.build(lib,true,true)
	if stage==null:
		push_error("Industrial passage construction failed.")
		return
	if not _prepare_material_toggle(lib):
		stage.free()
		push_error("Material comparison geometry mismatch.")
		return
	var collision:Script=load("res://labs/material_lab/industrial_playable_collision.gd")
	if collision==null:
		stage.free()
		return
	collision_report=collision.attach(stage)
	if not collision_report.get("ok",false):
		stage.free()
		push_error("Industrial collision preflight failed: "+str(collision_report))
		return
	add_child(stage)
	art_report=Art.prepare(stage,lib,_review_meshes)
	if art_report.is_empty():
		push_error("Art revision unavailable; retaining previous material mode.")
	sun=Passage.lighting(self)
	player=PlayerScene.instantiate() as FpsController
	player.name="Player"
	player.position=SPAWN
	controls=LocalFpsInput.new()
	controls.name="LocalInput"
	controls.process_physics_priority=-10
	player.add_child(controls)
	add_child(player)
	player.set_spawn_transform(Transform3D(Basis.IDENTITY,SPAWN))
	controls.activate()
	var presentation:=player.get_node("Presentation") as FpsPresentation
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	var weapon:=player.get_node("GunplayWeapon") as GunplayWeapon
	weapon.set_equipped(false)
	var pause:=PauseMenu.new()
	pause.setup(controls,null)
	add_child(pause)
	hud=PlayerHud.new()
	hud.player=player
	hud.weapon=weapon
	hud.map_world=self
	add_child(hud)
	var layer:=CanvasLayer.new()
	layer.layer=6
	add_child(layer)
	_notice=Label.new()
	_notice.position=Vector2(12,12)
	_notice.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_notice.add_theme_color_override("font_shadow_color",Color.BLACK)
	_notice.add_theme_constant_override("shadow_offset_x",1)
	_notice.add_theme_constant_override("shadow_offset_y",2)
	layer.add_child(_notice)
	_refresh_notice()
	ready_ok=true
	if not art_report.is_empty():
		set_art_state(true)

func _refresh_notice()->void:
	if _notice!=null:
		_notice.text="REVUE MATIÈRE / FPS LOCAL   F6 : GI "+("ON" if gi_enabled else "OFF")+"   F7 : ATH   F8 : "+("VIEILLI" if material_weathered else "PROPRE")+"   F9 : "+("ART V2" if art_enabled else "ART V1")+"   F10 : "+("CINÉ "+Cinematic.Presets.NAMES[cinematic_index] if cinematic_index>=0 else "CINÉ OFF")+"   Échap : pause"

func _unhandled_key_input(event:InputEvent)->void:
	if not ready_ok or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode==KEY_F6:
		set_cinematic_state(-1)
		if art_enabled: set_art_state(false)
		if Bounce.apply(sun,not gi_enabled):
			gi_enabled=not gi_enabled
			_refresh_notice()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode==KEY_F7:
		hud.visible=not hud.visible
		_notice.visible=hud.visible
		get_viewport().set_input_as_handled()

	elif event.physical_keycode==KEY_F8:
		set_material_state(not material_weathered)
		get_viewport().set_input_as_handled()
	elif event.physical_keycode==KEY_F9:
		set_art_state(not art_enabled)
		get_viewport().set_input_as_handled()
	elif event.physical_keycode==KEY_F10:
		set_cinematic_state(-1 if cinematic_index==2 else cinematic_index+1)
		get_viewport().set_input_as_handled()

func _prepare_material_toggle(lib:Dictionary)->bool:
	var clean:=Passage.build(lib,false,false)
	if clean==null:
		return false
	var a:=stage.find_children("*","MeshInstance3D",true,false)
	var b:=clean.find_children("*","MeshInstance3D",true,false)
	var valid:=a.size()==b.size() and a.size()>0
	if valid:
		for i in a.size():
			var aged_node:=a[i] as MeshInstance3D
			var clean_node:=b[i] as MeshInstance3D
			if aged_node.mesh==null or clean_node.mesh==null or aged_node.material_override==null or clean_node.material_override==null 				or not aged_node.transform.is_equal_approx(clean_node.transform) 				or not aged_node.mesh.get_aabb().is_equal_approx(clean_node.mesh.get_aabb()):
				valid=false
				break
			_review_meshes.append(aged_node)
			_clean_materials.append(clean_node.material_override)
			_aged_materials.append(aged_node.material_override)
	clean.free()
	return valid

func set_material_state(weathered:bool)->bool:
	set_cinematic_state(-1)
	if art_enabled and not set_art_state(false): return false
	if not ready_ok or _review_meshes.size()!=_clean_materials.size() or _review_meshes.size()!=_aged_materials.size():
		return false
	for node in _review_meshes:
		if not is_instance_valid(node):
			return false
	for i in _review_meshes.size():
		_review_meshes[i].material_override=_aged_materials[i] if weathered else _clean_materials[i]
	material_weathered=weathered
	_refresh_notice()
	return true

func set_art_state(enabled:bool)->bool:
	if not ready_ok or art_report.is_empty():
		return false
	if enabled==art_enabled:
		return true
	set_cinematic_state(-1)
	if enabled and gi_enabled:
		if not Bounce.apply(sun,false): return false
		gi_enabled=false
	var layer:Node3D=art_report["layer"]
	if not is_instance_valid(layer) or art_report["materials"].size()!=_review_meshes.size():
		return false
	for node in _review_meshes:
		if not is_instance_valid(node): return false
	if not ArtLight.apply(sun,stage,enabled):
		return false
	for i in _review_meshes.size():
		_review_meshes[i].material_override=art_report["materials"][i] if enabled else (_aged_materials[i] if material_weathered else _clean_materials[i])
	layer.visible=enabled
	art_enabled=enabled
	_refresh_notice()
	return true

## F10 is an independent lighting layer over the existing V2 art.
## The base world and sun are restored before other lighting modes.
func set_cinematic_state(index:int,seconds:float=2.5)->bool:
	if index==-1:
		cinematic.stop()
		cinematic_index=-1
		_refresh_notice()
		return true
	if not ready_ok or index<0 or index>=Cinematic.Presets.NAMES.size():
		return false
	if not art_enabled and not set_art_state(true):
		return false
	var world:WorldEnvironment
	for child in get_children():
		if child is WorldEnvironment:
			world=child
			break
	if world==null:
		return false
	if not cinematic.active:
		# Exposure adjustment follows the actual shelter, not camera brightness.
		# No screen-space light metering or gameplay visibility changes.
		cinematic.zones=[{"bounds":AABB(Vector3(-4.4,0.0,-1.45),Vector3(8.8,4.0,3.35)),
			"margin":1.5,"priority":1,"exposure_ev":0.45,"fog_multiplier":1.0}]
		if not cinematic.start(world,sun,index,RenderingServer.get_current_rendering_method()=="forward_plus"):
			return false
	elif not cinematic.select(index,seconds):
		return false
	cinematic_index=index
	_refresh_notice()
	return true

func _process(delta:float)->void:
	if cinematic.active and is_instance_valid(player):
		cinematic.tick(delta,player.first_person_camera.global_position)

func _exit_tree()->void:
	cinematic.stop()
