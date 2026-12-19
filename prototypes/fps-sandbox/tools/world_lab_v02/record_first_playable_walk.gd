extends SceneTree

## Short walking video of the real First Playable V0.5.1 opened through the
## main menu. Run windowed with `--fixed-fps 60`, an isolated APPDATA and
## OSTRAVON_WALK_DIR pointing to a writable folder; one PNG is written per
## 1/60 s step (frame_00000.png ...). Movement uses real movement key events
## and the player's look API, never a teleport.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const RESOLUTION := Vector2i(1280, 720)
const STEP := 1.0 / 60.0
const TOTAL_FRAMES := 1320
# Frame marks at 60 fps: idle pan, trail walk, forest look, clearing walk,
# relay pan, third-person walk.
const MARK_PAN_END := 84
const MARK_LOOK_EDGE := 470
const MARK_LOOK_END := 566
const MARK_CLEARING := 880
const MARK_RELAY := 960
const MARK_THIRD_PERSON := 984
const MARK_STOP := 1272
const WAYPOINTS: Array[Vector2] = [
	Vector2(7.07, 19.07), Vector2(17.94, 29.41), Vector2(29.0, 40.5), Vector2(35.5, 43.6)]
const RELAY := Vector3(50.0, 2.6, 48.0)
const FOREST_EDGE := Vector3(6.0, 2.2, 26.0)
const WALK_TARGET := Vector3(38.6, 0.0, 45.8)
const WALK_ACTIONS: Array[StringName] = [&"move_forward", &"move_backward", &"move_left", &"move_right"]
const TURN_RATE := 1.9
const PITCH_RATE := 1.4
const KEY_THRESHOLD := 0.38

var _player: FpsController
var _presentation: FpsPresentation
var _local: LocalFpsInput
var _out := ""
var _frame := 0
var _waypoint := 0
var _pitch := 0.0
var _failures := 0
var _keys_down := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Walk recording requires a real renderer")
		quit(1)
		return
	_out = OS.get_environment("OSTRAVON_WALK_DIR")
	if _out.is_empty():
		push_error("OSTRAVON_WALK_DIR must be set")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("Cannot create walk frame directory: " + _out)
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
	for frame in range(12):
		await process_frame
	_player = current_scene.get_node("Player") as FpsController
	_local = _player.get_node("LocalInput") as LocalFpsInput
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	if not _local.is_captured():
		_local.set_capture(true)
	_aim_at(RELAY, 4.0)
	for frame in range(4):
		await physics_frame
	_frame = 0
	for frame in range(TOTAL_FRAMES + 12):
		await physics_frame
		_tick()
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.is_empty() \
				or image.save_png(_out.path_join("frame_%05d.png" % frame)) != OK:
			push_error("Walk frame capture failed at %d" % frame)
			_failures += 1
			break
	_release_move_keys()
	print("WALK frames=", _frame, " failures=", _failures)
	quit(0 if _failures == 0 else 1)


func _tick() -> void:
	if _player == null:
		return
	# physics_frame carries no delta; the walk is stepped at a fixed 60 fps.
	var delta := STEP
	_frame += 1
	if _frame >= TOTAL_FRAMES:
		_release_move_keys()
		return
	if _frame < MARK_PAN_END:
		var t := float(_frame) / float(MARK_PAN_END)
		_steer_yaw(_yaw_to(RELAY) + sin(PI * t) * 0.42, delta)
		_steer_pitch(-0.015, delta)
		_drive_world(Vector3.ZERO, false)
	elif _frame < MARK_LOOK_EDGE:
		_walk_waypoints(delta, 2.2, &"walk")
		var t := float(_frame - MARK_PAN_END) / float(MARK_LOOK_EDGE - MARK_PAN_END)
		_steer_yaw(_yaw_to(RELAY) - 0.14 * sin(PI * t), delta)
		_steer_pitch(-0.02, delta)
	elif _frame < MARK_LOOK_END:
		_steer_yaw(_yaw_to(FOREST_EDGE), delta)
		_steer_pitch(_pitch_to(FOREST_EDGE) - 0.04, delta)
		_drive_world(Vector3.ZERO, false)
	elif _frame < MARK_CLEARING:
		_walk_waypoints(delta, 2.0, &"walk")
		_steer_yaw(_yaw_to(RELAY), delta)
		_steer_pitch(-0.02, delta)
	elif _frame < MARK_RELAY:
		_steer_yaw(_yaw_to(RELAY), delta)
		_steer_pitch(-0.03, delta)
		_drive_world(Vector3.ZERO, false)
	elif _frame < MARK_THIRD_PERSON:
		_steer_yaw(_yaw_to(RELAY), delta)
		_steer_pitch(-0.06, delta)
		_drive_world(Vector3.ZERO, false)
	elif _frame < MARK_STOP:
		if _presentation.get_camera_view() != FpsPresentation.CameraView.THIRD_PERSON:
			_presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
		var direction := WALK_TARGET - _player.global_position
		direction.y = 0.0
		_drive_world(direction.normalized(), direction.length() > 0.6)
		_steer_yaw(_yaw_to(RELAY), delta)
		_steer_pitch(-0.06, delta)
	else:
		_drive_world(Vector3.ZERO, false)
		_steer_yaw(_yaw_to(RELAY), delta)
		_steer_pitch(-0.06, delta)


func _walk_waypoints(delta: float, stop_distance: float, _speed: StringName) -> void:
	var position := _player.global_position
	var target := WAYPOINTS[_waypoint]
	var flat_delta := target - Vector2(position.x, position.z)
	if flat_delta.length() < stop_distance and _waypoint < WAYPOINTS.size() - 1:
		_waypoint += 1
		target = WAYPOINTS[_waypoint]
		flat_delta = target - Vector2(position.x, position.z)
	if flat_delta.length() < 0.5:
		_drive_world(Vector3.ZERO, false)
	else:
		_drive_world(Vector3(flat_delta.x, 0.0, flat_delta.y).normalized(), true)
	_steer_pitch(-0.025, delta)


func _drive_world(world_direction: Vector3, active: bool) -> void:
	if not active or world_direction.length_squared() < 0.0001:
		_release_move_keys()
		return
	var local := _player.global_basis.inverse() * world_direction.normalized()
	_set_action_key(&"move_forward", local.z < -KEY_THRESHOLD)
	_set_action_key(&"move_backward", local.z > KEY_THRESHOLD)
	_set_action_key(&"move_right", local.x > KEY_THRESHOLD)
	_set_action_key(&"move_left", local.x < -KEY_THRESHOLD)


func _yaw_to(target: Vector3) -> float:
	var offset := target - _player.global_position
	return atan2(-offset.x, -offset.z)


func _pitch_to(target: Vector3) -> float:
	var offset := target - (_player.global_position + Vector3.UP * 1.62)
	return atan2(offset.y, Vector2(offset.x, offset.z).length())


func _steer_yaw(desired: float, delta: float) -> void:
	var error := wrapf(desired - _player.rotation.y, -PI, PI)
	_player.apply_look(clampf(error, -TURN_RATE * delta, TURN_RATE * delta), 0.0)


func _steer_pitch(desired: float, delta: float) -> void:
	var step := clampf(desired - _pitch, -PITCH_RATE * delta, PITCH_RATE * delta)
	_pitch += step
	_player.apply_look(0.0, step)


func _aim_at(target: Vector3, _speed: float) -> void:
	for iteration in range(24):
		_steer_yaw(_yaw_to(target), 1.0 / 30.0)
		_steer_pitch(_pitch_to(target), 1.0 / 30.0)


func _set_action_key(action: StringName, down: bool) -> void:
	if bool(_keys_down.get(action, false)) == down:
		return
	_keys_down[action] = down
	var code := KEY_NONE
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			code = (event as InputEventKey).physical_keycode
			break
	if code == KEY_NONE:
		return
	var key_event := InputEventKey.new()
	key_event.keycode = code
	key_event.physical_keycode = code
	key_event.pressed = down
	Input.parse_input_event(key_event)


func _release_move_keys() -> void:
	for action: StringName in WALK_ACTIONS:
		_set_action_key(action, false)


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
