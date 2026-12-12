extends Node
## Runs only from an explicitly marked local review export. Real arena/player/HUD/physics.
const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")
var arena: ArenaLab
var player: FpsController
var routes: Array[Dictionary] = []
var captures: Array[Dictionary] = []
var ticks := 0
var output := ""
var capture_size := Vector2i.ZERO

func fail(reason: String) -> void:
	push_error("MATERIAL_RUNTIME_GAME_FAIL "+reason)
	get_tree().quit(1)

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func capture(name: String) -> bool:
	for i in 8:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	if im==null or im.is_empty():
		return false
	if capture_size==Vector2i.ZERO:
		capture_size=im.get_size()
	if im.get_size()!=capture_size:
		return false
	var path := output.path_join(name+".png")
	if im.save_png(path)!=OK:
		return false
	captures.append({"file":name+".png","sha256":FileAccess.get_sha256(path),"position":str(player.global_position)})
	return true

func walk(point: Vector2) -> bool:
	var start := player.global_position
	var reached := false
	for i in 230:
		var delta := point-Vector2(player.position.x,player.position.z)
		if delta.length()<0.24:
			reached=true
			break
		player.set_network_intent(Vector2.UP,atan2(-delta.x,-delta.y),0.0,false,false,false)
		await get_tree().physics_frame
		ticks+=1
	player.set_move_intent(Vector2.ZERO,false,false)
	await frames(14)
	routes.append({"target":[point.x,point.y],"start":str(start),"end":str(player.global_position),"reached":reached})
	return reached

func _ready() -> void:
	if not OS.has_feature("material_runtime_review") or OS.has_feature("editor") or OS.has_feature("dedicated_server") or DisplayServer.get_name()=="headless" or Engine.physics_ticks_per_second!=60:
		fail("Expected explicit local game review export")
		return
	if RenderingServer.get_current_rendering_method() not in ["mobile","forward_plus"]:
		fail("Unexpected renderer")
		return
	output="user://material_runtime_game_%d_%d" % [int(Time.get_unix_time_from_system()),Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(output))!=OK:
		fail("Fresh output required")
		return
	Engine.max_fps=60
	arena=ARENA.instantiate() as ArenaLab
	add_child(arena)
	player=arena.get_node("Player") as FpsController
	var weapon := player.get_node("GunplayWeapon") as GunplayWeapon
	var weapon_input := weapon.get_node("Input")
	weapon_input.set_physics_process(false)
	weapon_input.set_process_unhandled_input(false)
	var weapon_configs := 0
	for slot in [GunplayWeapon.Slot.PISTOL,GunplayWeapon.Slot.SMG,GunplayWeapon.Slot.SNIPER]:
		if weapon.config_for(slot)==null or weapon.config_for(slot).projectile_profile==null or weapon.ammo_for(slot)==null:
			fail("Invalid exported weapon initialization")
			return
		weapon_configs+=1
	var local := player.get_node("LocalInput") as LocalFpsInput
	local.set_physics_process(false)
	local.set_process_unhandled_input(false)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if not arena.set_runtime_materials_enabled(true):
		fail(str(arena.runtime_materials_report()))
		return
	var material_report := arena.runtime_materials_report()
	if not material_report.get("enabled",false) or material_report.get("mapped_surface_count",0)!=34 or material_report.get("metric_directional_surfaces",0)!=14:
		fail("Incomplete native activation")
		return
	await frames(45)
	if get_viewport().get_camera_3d()!=player.first_person_camera or not player.is_on_floor():
		fail("Missing player camera or physical floor")
		return
	var begin := Time.get_ticks_usec()
	var before := Engine.get_frames_drawn()
	if not await capture("spawn"):
		fail("Spawn capture failed")
		return
	for p: Vector2 in [Vector2(-16.8,0),Vector2(-11.5,0),Vector2(-1,0)]:
		if not await walk(p):
			fail("Route stalled at "+str(player.global_position))
			return
		if p.x==-11.5 and not await capture("ramp"):
			fail("Ramp capture failed")
			return
	if not player.is_on_floor() or absf(player.position.y-3.2)>0.08 or not await capture("roof"):
		fail("Roof route or capture failed")
		return
	var restored: bool = arena.set_runtime_materials_enabled(false) and not arena.runtime_materials_report().get("enabled",true)
	var report := {"completed":restored,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"model":OS.get_model_name(),"os":OS.get_name(),"resolution":[capture_size.x,capture_size.y],"physics_hz":Engine.physics_ticks_per_second,"weapon_configs":weapon_configs,"movement_ticks":ticks,"drawn_frames":Engine.get_frames_drawn()-before,"wall_seconds":(Time.get_ticks_usec()-begin)/1000000.0,"material_review":material_report,"routes":routes,"captures":captures,"restored":restored,"qualification":"Actual exported local Arena Lab with scripted input, player, HUD and collisions; not interactive mobile controls, bots or network benchmark."}
	var f := FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if f==null:
		fail("Report write failed")
		return
	f.store_string(JSON.stringify(report))
	f.close()
	print("MATERIAL_RUNTIME_GAME_RESULT ",JSON.stringify({"completed":restored,"directory":output,"ticks":ticks,"renderer":report["renderer"]}))
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if restored else 1)
