extends SceneTree

## 1920x1080 review captures for the VS01 environment, opened through the real
## main menu. Run windowed with an isolated APPDATA and
## OSTRAVON_VS01_CAPTURE_DIR pointing to a writable output directory.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const RESOLUTION := Vector2i(1920, 1080)

var _out := ""
var _player: FpsController
var _presentation: FpsPresentation
var _terrain_data: Object
var _lab: Node
var _failures := 0
var _free_camera: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("VS01 captures require a real renderer")
		quit(1)
		return
	_out = OS.get_environment("OSTRAVON_VS01_CAPTURE_DIR")
	if _out.is_empty():
		push_error("OSTRAVON_VS01_CAPTURE_DIR must be set")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("Cannot create capture directory: " + _out)
		quit(1)
		return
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
	for frame in range(24):
		await process_frame
	_lab = current_scene
	_player = _lab.get_node("Player") as FpsController
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_terrain_data = _lab.get_node("Terrain3D").get("data")
	_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	var industrial_base := _ground_y(-12.0, 35.5) + 0.55

	# Player FPS/TPS shots (world coordinates; spawn is at 0, y, 12).
	await _capture_player("01-depart-fps", Vector3(0.0, 0.0, 12.0), Vector3(2.5, 3.2, 40.0), false)
	await _capture_player("02-depart-tps", Vector3(0.0, 0.0, 12.0), Vector3(2.5, 3.2, 40.0), true)
	await _capture_player("03-trail-fps", Vector3(5.9, 0.0, 17.9), Vector3(18.0, 2.3, 31.0), false)
	await _capture_player("08-station-fps", Vector3(-3.2, 0.0, 27.4), Vector3(-11.4, industrial_base + 3.25, 34.6), false)
	await _capture_player("09-station-approach-fps", Vector3(-10.2, 0.0, 29.5), Vector3(-11.3, industrial_base + 1.9, 34.8), false)

	# Free beauty cameras (HUD hidden): undergrowth, ground, rocks, ferns, canopy,
	# aerial overview and station portraits.
	_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	_set_hud_visible(false)
	await _capture_free("04-undergrowth", Vector3(-13.0, _terrain_at(-13.0, 7.5) + 1.25, 7.5),
		Vector3(-17.8, _terrain_at(-17.8, 12.8) + 1.0, 12.8), 66.0)
	await _capture_free("05-ground-close", Vector3(-9.6, _terrain_at(-9.6, 29.5) + 0.68, 29.5),
		Vector3(-10.1, _terrain_at(-10.1, 30.55) + 0.04, 30.55), 55.0)
	await _capture_free("06-rocks", Vector3(-4.8, _terrain_at(-4.8, 27.8) + 1.65, 27.8),
		Vector3(-9.2, _terrain_at(-9.2, 31.0) + 1.2, 31.0), 64.0)
	await _capture_free("07-ferns", Vector3(-13.8, _terrain_at(-13.8, 29.2) + 1.0, 29.2),
		Vector3(-15.8, _terrain_at(-15.8, 32.5) + 0.45, 32.5), 62.0)
	await _capture_free("10-canopy", Vector3(-7.5, _terrain_at(-7.5, 22.0) + 1.7, 22.0),
		Vector3(-12.0, _terrain_at(-12.0, 34.0) + 15.0, 34.0), 70.0)
	await _capture_free("11-aerial", Vector3(-5.0, 37.0, 1.0), Vector3(-6.0, 1.0, 27.0), 58.0)
	await _capture_free("12-station-front", Vector3(-12.0, industrial_base + 2.1, 26.4),
		Vector3(-11.5, industrial_base + 3.2, 35.2), 64.0)
	await _capture_free("13-station-portrait", Vector3(-6.3, industrial_base + 2.4, 26.8),
		Vector3(-12.0, industrial_base + 3.0, 35.2), 58.0)
	_set_hud_visible(true)
	print("VS01_CAPTURES failures=", _failures)
	quit(0 if _failures == 0 else 1)


func _capture_player(label: String, flat: Vector3, target: Vector3, third_person: bool) -> void:
	await _pose_player(flat, target, third_person)
	await _capture(label)


func _pose_player(flat: Vector3, target: Vector3, third_person: bool) -> void:
	var ground := _ground_y(flat.x, flat.z)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(flat.x, ground + 0.02, flat.z)))
	_presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON if third_person \
		else FpsPresentation.CameraView.FIRST_PERSON)
	for frame in range(4):
		await physics_frame
	for iteration in range(22):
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


func _capture_free(label: String, position: Vector3, target: Vector3, fov: float) -> void:
	if _free_camera == null:
		_free_camera = Camera3D.new()
		_free_camera.name = "Vs01ReviewCamera"
		_free_camera.far = 500.0
		_lab.add_child(_free_camera)
	_free_camera.fov = fov
	_free_camera.global_position = position
	_free_camera.look_at(target, Vector3.UP)
	_free_camera.make_current()
	for frame in range(12):
		await process_frame
	# HUD refresh can re-show its layer on the first frames after a camera swap.
	_set_hud_visible(false)
	for frame in range(4):
		await process_frame
	_set_hud_visible(false)
	await _capture(label)


func _set_hud_visible(visible_state: bool) -> void:
	for node: Node in _lab.find_children("*", "CanvasLayer", true, false):
		if node is CanvasLayer:
			var layer := node as CanvasLayer
			layer.visible = visible_state
			# A gameplay refresh can re-show the layer for a frame; moving the
			# canvas off-screen keeps beauty captures HUD-free regardless.
			layer.offset = Vector2.ZERO if visible_state else Vector2(12000.0, 12000.0)


func _capture(label: String) -> void:
	for frame in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(_out.path_join(label + ".png")) != OK:
		push_error("VS01 capture failed: " + label)
		_failures += 1
		return
	print("VS01_CAPTURE ", label, " ", image.get_size())


func _terrain_at(x: float, z: float) -> float:
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func _ground_y(x: float, z: float) -> float:
	return _terrain_at(x, z)


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
