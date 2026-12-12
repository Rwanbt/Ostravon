extends SceneTree
## Actual local ArenaLab, player/HUD/physics/weapon active. Not a network or MMO benchmark.
const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")
const SIZE := Vector2i(1280,720)
var _out := ""
var _mode := ""
var _arena: ArenaLab
var _player: FpsController
var _captures: Array[Dictionary] = []
var _routes: Array[Dictionary] = []
var _ticks := 0

func _initialize() -> void:
	_run.call_deferred()

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

func _parse() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.size()!=4 or args[0]!="--mode" or args[1] not in ["baseline","candidate"] or args[2]!="--out":
		return false
	_mode = args[1]
	_out = args[3]
	if RegEx.create_from_string("^res://[.]godot/material-gameplay-review/live/[a-zA-Z0-9_-]+$").search(_out)==null:
		return false
	for arg: String in OS.get_cmdline_args():
		if arg.begins_with("--fixed-fps") or arg=="--disable-render-loop":
			return false
	return DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="forward_plus" and RenderingServer.get_video_adapter_type()!=RenderingDevice.DEVICE_TYPE_CPU

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _capture(name: String) -> bool:
	for i in 8:
		await process_frame
		await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if im==null or im.get_size()!=SIZE or im.save_png(_out.path_join(name+".png"))!=OK:
		return false
	_captures.append({"file":name+".png","sha256":FileAccess.get_sha256(_out.path_join(name+".png")),
		"player_position":str(_player.global_position),"camera":str(_player.first_person_camera.global_transform)})
	return true

func _walk(point: Vector2) -> bool:
	var start := _player.global_position
	var reached := false
	for i in 230:
		var delta := point-Vector2(_player.position.x,_player.position.z)
		if delta.length()<0.24:
			reached=true
			break
		_player.set_network_intent(Vector2.UP,atan2(-delta.x,-delta.y),0.0,false,false,false)
		await physics_frame
		_ticks+=1
	_player.set_move_intent(Vector2.ZERO,false,false)
	await _frames(14)
	_routes.append({"target":[point.x,point.y],"start":str(start),"end":str(_player.global_position),"reached":reached})
	return reached

func _run() -> void:
	if not _parse() or Engine.physics_ticks_per_second!=60 or Engine.time_scale!=1.0:
		_fail("Expected local real Forward+ with 60 Hz physics and fresh output")
		return
	var parent := DirAccess.open(_out.get_base_dir())
	if parent==null or parent.is_link(_out.get_file()) or parent.dir_exists(_out.get_file()) or parent.file_exists(_out.get_file()) or parent.make_dir(_out.get_file())!=OK:
		_fail("Expected fresh output directory")
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(SIZE)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=120
	_arena=ARENA.instantiate() as ArenaLab
	root.add_child(_arena)
	_player=_arena.get_node("Player") as FpsController
	var local := _player.get_node("LocalInput") as LocalFpsInput
	local.set_physics_process(false)
	local.set_process_unhandled_input(false)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if _mode=="candidate" and not _arena.set_candidate_materials_enabled(true):
		_fail(str(_arena.candidate_materials_report()))
		return
	await _frames(45)
	if root.get_camera_3d()!=_player.first_person_camera or root.size!=SIZE or not _player.is_on_floor():
		_fail("Actual player camera, resolution or floor unavailable")
		return
	var enabled: bool = _arena.candidate_materials_report()["enabled"]
	if enabled!=(_mode=="candidate"):
		_fail("Unexpected material mode")
		return
	var start := Time.get_ticks_usec()
	var before := Engine.get_frames_drawn()
	if not await _capture("spawn"):
		_fail("Spawn capture failed")
		return
	for point: Vector2 in [Vector2(-16.8,0),Vector2(-11.5,0),Vector2(-1,0)]:
		if not await _walk(point):
			_fail("Route stalled at "+str(_player.global_position))
			return
		if point.x==-11.5 and not await _capture("ramp"):
			_fail("Ramp capture failed")
			return
	if not _player.is_on_floor() or absf(_player.position.y-3.2)>0.08 or not await _capture("roof"):
		_fail("Roof route or capture failed")
		return
	var report := {"completed":true,"mode":_mode,"adapter":RenderingServer.get_video_adapter_name(),
		"renderer":RenderingServer.get_current_rendering_method(),"resolution":[SIZE.x,SIZE.y],
		"scene":ARENA.resource_path,"physics_hz":Engine.physics_ticks_per_second,"movement_ticks":_ticks,
		"drawn_frames":Engine.get_frames_drawn()-before,"wall_seconds":(Time.get_ticks_usec()-start)/1000000.0,
		"material_review":_arena.candidate_materials_report(),"routes":_routes,"captures":_captures,
		"qualification":"Real solo ArenaLab, actual player, HUD and physics, scripted movement; captures after settling. Not a performance benchmark, no bots or multiplayer."}
	var f := FileAccess.open(_out.path_join("report.json"),FileAccess.WRITE)
	if f==null:
		_fail("Cannot write report")
		return
	f.store_string(JSON.stringify(report,"\t")+"\n")
	f.close()
	print("LIVE ARENA ",_mode," completed ",_ticks," movement ticks; roof ",_player.global_position)
	quit(0)
