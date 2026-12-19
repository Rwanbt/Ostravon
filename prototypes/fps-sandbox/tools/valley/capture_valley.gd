extends SceneTree

## Review captures for the Jalon A valley. Windowed D3D12 Forward+ run with an
## isolated APPDATA and OSTRAVON_VALLEY_CAPTURE_DIR pointing to a writable
## folder. Poses are only for screenshots; gameplay proofs are separate suites.

const VALLEY_SCENE := "res://world/valley/valley_expedition.tscn"
const RESOLUTION := Vector2i(1600, 900)
const MENU_SCENE := "res://ui/menus/main_menu.tscn"

var _out := ""
var _lab: Node
var _player: FpsController
var _presentation: FpsPresentation
var _terrain_data: Object
var _failures := 0
var _free_camera: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Valley captures require a real renderer")
		quit(1)
		return
	_out = OS.get_environment("OSTRAVON_VALLEY_CAPTURE_DIR")
	if _out.is_empty():
		_out = ProjectSettings.globalize_path("res://docs/jalon-a-captures/captures")
	var absolute_out := _out if _out.is_absolute_path() else ProjectSettings.globalize_path(_out)
	DirAccess.make_dir_recursive_absolute(absolute_out)
	_out = absolute_out
	root.mode = Window.MODE_WINDOWED
	root.size = RESOLUTION
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, "First Playable")
	if button == null:
		push_error("First Playable button missing")
		quit(1)
		return
	button.pressed.emit()
	await scene_changed
	for frame in range(30):
		await process_frame
	_lab = current_scene
	if _lab == null or _lab.name != "ValleyExpedition":
		push_error("Menu did not open the valley expedition: %s" % (_lab.name if _lab else "null"))
		quit(1)
		return
	_close_background_pause()
	_player = _lab.get_node("Player") as FpsController
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_terrain_data = _lab.get_node("Terrain3D").get("data")
	_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	await _capture_player("01-vallon-spawn-fps", Vector3(-182, 0, 546), Vector3(-182, 53.0, 526), false)
	await _capture_player("02-vallon-spawn-tps", Vector3(-182, 0, 546), Vector3(-182, 53.0, 526), true)
	await _capture_player("03-fork-scierie-left", Vector3(-186, 0, 532), Vector3(-260, 56.5, 478), false)
	await _capture_player("04-bridge-vs-approach", Vector3(-330, 0, 477), Vector3(-390, 57.2, 477), false)
	await _capture_player("05-bridge-vs-deck", Vector3(-377, 0.1, 477), Vector3(-420, 56.8, 477), false)
	await _capture_player("06-scierie-arrival", Vector3(-547, 0, 300), Vector3(-561, 67.4, 310), false)
	await _capture_player("07-scierie-stairs", Vector3(-553.4, 0, 314.6), Vector3(-558.4, 65.6, 312.6), false)
	await _capture_player("08-scierie-quai-ramp", Vector3(-560.3, 0, 324.2), Vector3(-560.6, 66.2, 312), false)
	await _capture_player("09-station07", Vector3(-538, 0, 292), Vector3(-540, 66.4, 280), false)
	await _capture_player("10-refuge-approach", Vector3(-52, 0, 293), Vector3(-32, 69.6, 300), false)
	await _capture_player("11-refuge-door", Vector3(-35.5, 0, 300), Vector3(-27, 69.2, 300), false)
	await _capture_player("12-refuge-interior", Vector3(-29.4, 0, 300), Vector3(-25.4, 69.1, 302.2), false)
	await _capture_player("13-bridge-sr-deck", Vector3(-436, 0.05, 249), Vector3(-470, 67.0, 249), false)
	await _capture_player("14-bridge-sr-river", Vector3(-436, 0.05, 249), Vector3(-445, 52.0, 258), true)
	_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	_set_hud_visible(false)
	await _capture_free("20-aerial-scierie", Vector3(-548, 86, 316), Vector3(-561, 66, 310), 62.0)
	await _capture_free("21-aerial-refuge", Vector3(-48, 86, 286), Vector3(-29, 68, 300), 60.0)
	await _capture_free("22-aerial-valley", Vector3(-300, 190, 430), Vector3(-420, 55, 420), 58.0)
	await _capture_free("23-aerial-bridge-vs", Vector3(-360, 76, 496), Vector3(-377, 54, 477), 64.0)
	_set_hud_visible(true)
	print("VALLEY_CAPTURES failures=", _failures, " out=", _out)
	quit(0 if _failures == 0 else 1)


func _close_background_pause() -> void:
	var pause := _lab.get_node_or_null("PauseMenu")
	if pause != null:
		pause.set_process_mode(Node.PROCESS_MODE_DISABLED)
		if pause.has_method("resume") and bool(pause.call("is_open")):
			pause.call("resume")
	var local := _lab.get_node_or_null("Player/LocalInput")
	if local != null and local.has_method("set_capture"):
		local.call("set_capture", true)


func _capture_player(label: String, flat: Vector3, target: Vector3, third_person: bool) -> void:
	_close_background_pause()
	var ground := _terrain_at(flat.x, flat.z)
	var position := Vector3(flat.x, ground + 0.03, flat.z)
	# Bridge shots stand on the deck; the river view looks down from bridge 2.
	if label.begins_with("05-"):
		position.y = 55.08
	elif label.begins_with("13-") or label.begins_with("14-"):
		position.y = 67.08
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	_presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON if third_person \
		else FpsPresentation.CameraView.FIRST_PERSON)
	for frame in range(6):
		await physics_frame
	for iteration in range(26):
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
	for frame in range(10):
		await process_frame
	await _capture(label)


func _capture_free(label: String, position: Vector3, target: Vector3, fov: float) -> void:
	if _free_camera == null:
		_free_camera = Camera3D.new()
		_free_camera.name = "ValleyReviewCamera"
		_lab.add_child(_free_camera)
	_free_camera.fov = fov
	_free_camera.global_position = position
	_free_camera.look_at(target, Vector3.UP)
	_free_camera.make_current()
	for frame in range(8):
		await process_frame
	await _capture(label)
	_player.first_person_camera.make_current()


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(_out.path_join(label + ".png")) != OK:
		push_error("Valley capture failed: " + label)
		_failures += 1


func _set_hud_visible(visible: bool) -> void:
	var hud := _lab.get_node_or_null("Hud") as CanvasLayer
	if hud != null:
		hud.visible = visible


func _terrain_at(x: float, z: float) -> float:
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
