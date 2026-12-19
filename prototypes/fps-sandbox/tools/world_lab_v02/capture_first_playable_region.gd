extends SceneTree

## Paired V0.4.1 / V0.5 captures from the real First Playable opened through the
## main menu. Run windowed with an isolated APPDATA and
## OSTRAVON_V05_CAPTURE_DIR pointing to a writable output directory. Pass
## `-- --legacy-opening` for the V0.4.1 presentation.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const RESOLUTION := Vector2i(1280, 720)

var _out := ""
var _prefix := "v05"
var _player: FpsController
var _presentation: FpsPresentation
var _terrain_data: Object
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Region captures require a real renderer")
		quit(1)
		return
	_out = OS.get_environment("OSTRAVON_V05_CAPTURE_DIR")
	if _out.is_empty():
		push_error("OSTRAVON_V05_CAPTURE_DIR must be set")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("Cannot create capture directory: " + _out)
		quit(1)
		return
	var user_args := OS.get_cmdline_user_args()
	if user_args.has("--legacy-opening"):
		_prefix = "v041"
	elif user_args.has("--v05-opening"):
		_prefix = "v05"
	else:
		_prefix = "v051"
	root.mode = Window.MODE_WINDOWED
	root.size = RESOLUTION
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, MENU_LABEL)
	if button == null:
		push_error("First Playable button missing")
		quit(1)
		return
	button.pressed.emit()
	await scene_changed
	for frame in range(20):
		await process_frame
	_player = current_scene.get_node("Player") as FpsController
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_terrain_data = current_scene.get_node("Terrain3D").get("data")
	await _capture_pair("depart", Vector3(0, 0, 12), Vector3(50, 2.3, 48))
	await _capture_pair("10m", Vector3(7.07, 0, 19.07), Vector3(50, 2.3, 48))
	await _capture_pair("25m", Vector3(17.94, 0, 29.41), Vector3(50, 2.3, 48))
	await _capture_pair("refuge", Vector3(36.5, 0, 43.0), Vector3(50, 3.6, 48))
	await _capture_pair("refuge-courtyard", Vector3(43.4, 0, 48.0), Vector3(50, 2.7, 48))
	await _capture_pair("foret", Vector3(10.0, 0, 26.0), Vector3(24.0, 2.2, 15.0))
	await _capture_pair("clairiere", Vector3(30.0, 0, 40.0), Vector3(10.0, 2.0, 26.0))
	print("V05 CAPTURE ", _prefix, " failures=", _failures)
	quit(0 if _failures == 0 else 1)


func _capture_pair(label: String, flat: Vector3, target: Vector3) -> void:
	await _pose(flat, target, false)
	await _capture("%s-%s-fps" % [_prefix, label])
	await _pose(flat, target, true)
	await _capture("%s-%s-tps" % [_prefix, label])


func _pose(flat: Vector3, target: Vector3, third_person: bool) -> void:
	var ground := _ground_y(flat.x, flat.z)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(flat.x, ground + 0.02, flat.z)))
	_presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON if third_person \
		else FpsPresentation.CameraView.FIRST_PERSON)
	for frame in range(4):
		await physics_frame
	for iteration in range(16):
		await physics_frame
		var camera := _player.active_aim_camera()
		var forward := -camera.global_basis.z
		var desired := (target - camera.global_position).normalized()
		var yaw_error := wrapf(atan2(-desired.x, -desired.z) - atan2(-forward.x, -forward.z), -PI, PI)
		var pitch_error := atan2(desired.y, Vector2(desired.x, desired.z).length()) \
			- atan2(forward.y, Vector2(forward.x, forward.z).length())
		if absf(yaw_error) < 0.002 and absf(pitch_error) < 0.002:
			break
		_player.apply_look(yaw_error, pitch_error)
	for frame in range(8):
		await process_frame


func _ground_y(x: float, z: float) -> float:
	var from := Vector3(x, 60.0, z)
	var to := Vector3(x, -60.0, z)
	var query := PhysicsRayQueryParameters3D.create(from, to,
		ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS, [_player.get_rid()])
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return float((hit["position"] as Vector3).y)
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func _capture(file_name: String) -> void:
	for frame in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(_out.path_join(file_name + ".png")) != OK:
		push_error("Capture failed: " + file_name)
		_failures += 1
		return
	print("CAPTURE ", file_name, " ", image.get_size())


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
