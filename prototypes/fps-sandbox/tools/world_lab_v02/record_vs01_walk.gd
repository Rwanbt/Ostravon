extends SceneTree

## 48-second 1920x1080 walking video of the VS01 environment, opened through
## the real main menu. Movement uses real InputMap key events (move_forward /
## backward / left / right) and the player's look API, never a teleport.
##
## Run windowed with --fixed-fps 60, an isolated APPDATA and OSTRAVON_WALK_DIR
## set to a writable folder. One JPEG (frame_00000.jpg ...) is written per 1/60 s.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const RESOLUTION := Vector2i(1920, 1080)
const STEP := 1.0 / 60.0
const TOTAL_FRAMES := 2880
const MAX_FRAMES := 2900
const TURN_RATE := 2.4
const PITCH_RATE := 1.8
const KEY_THRESHOLD := 0.38
const WALK_ACTIONS: Array[StringName] = [&"move_forward", &"move_backward", &"move_left", &"move_right"]

var _player: FpsController
var _presentation: FpsPresentation
var _local: LocalFpsInput
var _terrain_data: Object
var _out := ""
var _frame := 0
var _phase := -1
var _phase_frame := 0
var _pitch := 0.0
var _queue: Array[Vector2] = []
var _queue_index := 0
var _keys_down := {}
var _failures := 0
var _total_frames := TOTAL_FRAMES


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
	var frame_override := OS.get_environment("OSTRAVON_WALK_FRAMES")
	if frame_override.is_valid_int() and frame_override.to_int() > 0:
		_total_frames = mini(frame_override.to_int(), MAX_FRAMES)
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
	_local = _player.get_node("LocalInput") as LocalFpsInput
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_terrain_data = current_scene.get_node("Terrain3D").get("data")
	_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	if not _local.is_captured():
		_local.set_capture(true)
	_enter_phase(0)
	for frame in range(MAX_FRAMES + 8):
		await physics_frame
		_tick()
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.is_empty() \
				or image.save_jpg(_out.path_join("frame_%05d.jpg" % frame), 0.95) != OK:
			push_error("VS01 walk frame capture failed at %d" % frame)
			_failures += 1
			break
		if _frame >= _total_frames:
			break
	_release_move_keys()
	print("VS01_WALK frames=", _frame, " phases=", _phase, " failures=", _failures)
	quit(0 if _failures == 0 else 1)


func _tick() -> void:
	if _player == null:
		return
	_frame += 1
	_phase_frame += 1
	var t := float(_phase_frame) * STEP
	match _phase:
		0:
			# Intro pan at spawn: station opening then trail.
			var k := clampf(t / 2.9, 0.0, 1.0)
			_look_at(_station_target(base_y() + 3.4).lerp(Vector3(10.0, _ground(10.0, 22.0) + 1.7, 22.0), smooth(k)), STEP)
			if t >= 3.0:
				_begin_walk(1, [Vector2(6.8, 18.8)])
		1:
			_walk(STEP)
			if t >= 2.9:
				_enter_phase(2)
		2:
			# Pause at the trail edge, look left into the ferns then toward the station.
			var k2 := clampf(t / 2.2, 0.0, 1.0)
			var target2 := Vector3(-6.0, _ground(-6.0, 22.0) + 0.8, 22.0).lerp(_station_target(base_y() + 3.0), smooth(k2))
			_look_at(target2, STEP)
			_drive_world(Vector3.ZERO, false)
			if t >= 2.4:
				_begin_walk(3, [Vector2(1.5, 24.5), Vector2(-4.0, 28.5), Vector2(-9.2, 29.7)])
		3:
			_walk(STEP)
			if t >= 6.5:
				_enter_phase(4)
		4:
			# Station arrival: look up through the broken roof into the canopy.
			_drive_world(Vector3.ZERO, false)
			var k4 := clampf(t / 2.5, 0.0, 1.0)
			var target4 := _station_target(base_y() + 5.0).lerp(Vector3(-12.0, base_y() + 15.0, 35.0), smooth(k4))
			_look_at(target4, STEP)
			if t >= 2.6:
				_enter_phase(5)
		5:
			# Slow inspection pan across the station facade.
			_drive_world(Vector3.ZERO, false)
			_look_at(_station_pan_target(t), STEP)
			if t >= 6.6:
				_presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
				_begin_walk(6, [Vector2(-5.8, 30.1)])
		6:
			# Third-person sidestep along the front of the slab.
			if t > 0.55:
				_walk(STEP)
			else:
				_drive_world(Vector3.ZERO, false)
			_look_at(_station_target(base_y() + 3.3), STEP)
			if t >= 2.7:
				_enter_phase(7)
		7:
			_drive_world(Vector3.ZERO, false)
			_look_at(_station_target(base_y() + 4.0), STEP)
			if t >= 1.6:
				_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
				_begin_walk(8, [Vector2(-2.2, 28.4), Vector2(3.5, 23.6), Vector2(6.6, 18.8)])
		8:
			# Turn back to the forest and walk the approach in reverse.
			if t > 1.1:
				_walk(STEP)
			else:
				_drive_world(Vector3.ZERO, false)
				_look_at(_queue_heading(), STEP)
			if t >= 6.7:
				_enter_phase(9)
		9:
			# Trail pause: up into the canopy.
			_drive_world(Vector3.ZERO, false)
			var k9 := clampf(t / 2.1, 0.0, 1.0)
			_look_at(Vector3(6.2, _ground(6.2, 24.0) + 1.8, 24.0).lerp(Vector3(3.5, 17.0, 27.5), smooth(k9)), STEP)
			if t >= 2.3:
				_begin_walk(10, [Vector2(11.5, 23.5), Vector2(15.5, 27.5)])
		10:
			_walk(STEP)
			if t >= 4.7:
				_enter_phase(11)
		11:
			# Closing pan: clearing, canopy and a last look back through the trees.
			_drive_world(Vector3.ZERO, false)
			var k11 := clampf(t / 6.1, 0.0, 1.0)
			var near := Vector3(24.0, _ground(24.0, 35.0) + 2.4, 35.0)
			var canopy := Vector3(9.0, 17.5, 33.0)
			var back := Vector3(-4.0, 13.0, 28.0)
			var closing := near.lerp(canopy, smooth(clampf(k11 * 1.4, 0.0, 1.0)))
			closing = closing.lerp(back, smooth(clampf((k11 - 0.55) * 1.7, 0.0, 1.0)))
			_look_at(closing, STEP)


func _enter_phase(next_phase: int) -> void:
	_phase = next_phase
	_phase_frame = 0
	if next_phase in [1, 3, 6, 8, 10]:
		pass  # queues are assigned by _begin_walk right after _enter_phase calls for walking phases
	elif next_phase in [0, 2, 4, 5, 7, 9, 11]:
		_queue.clear()
		_queue_index = 0
	_release_move_keys()


func _begin_walk(next_phase: int, waypoints: Array) -> void:
	_enter_phase(next_phase)
	_queue.clear()
	for point: Vector2 in waypoints:
		_queue.append(point)
	_queue_index = 0


func _walk(delta: float) -> void:
	if _queue_index >= _queue.size():
		_drive_world(Vector3.ZERO, false)
		return
	var position := _player.global_position
	var target := _queue[_queue_index]
	var flat := target - Vector2(position.x, position.z)
	if flat.length() < 0.85:
		_queue_index += 1
		if _queue_index >= _queue.size():
			_drive_world(Vector3.ZERO, false)
			return
		target = _queue[_queue_index]
		flat = target - Vector2(position.x, position.z)
	_drive_world(Vector3(flat.x, 0.0, flat.y).normalized(), true)
	_look_at(_queue_heading(), delta)


func _queue_heading() -> Vector3:
	if _queue_index >= _queue.size():
		return _player.global_position + (-_player.global_basis.z) * 3.0 + Vector3.UP * 1.4
	var target := _queue[_queue_index]
	return Vector3(target.x, _ground(target.x, target.y) + 1.55, target.y)


func _look_at(target: Vector3, delta: float) -> void:
	_steer_yaw(_yaw_to(target), delta)
	_steer_pitch(_pitch_to(target), delta)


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


func _ground(x: float, z: float) -> float:
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func base_y() -> float:
	return _ground(-12.0, 35.5) + 0.55


func _station_target(height: float) -> Vector3:
	return Vector3(-11.6, base_y() + 3.0, 35.0) + Vector3(0.0, height - 3.0, 0.0)


func _station_pan_target(t: float) -> Vector3:
	var k := clampf(t / 6.6, 0.0, 1.0)
	var targets := [
		Vector3(-15.2, base_y() + 3.6, 34.2),
		Vector3(-13.8, base_y() + 5.3, 34.8),
		Vector3(-11.4, base_y() + 5.2, 35.0),
		Vector3(-9.0, base_y() + 3.4, 35.2),
		Vector3(-8.2, base_y() + 2.2, 33.4),
		Vector3(-10.6, base_y() + 0.6, 32.1),
	]
	var scaled := k * float(targets.size() - 1)
	var index := mini(int(floor(scaled)), targets.size() - 2)
	return (targets[index] as Vector3).lerp(targets[index + 1], smooth(scaled - float(index)))


func smooth(value: float) -> float:
	return value * value * (3.0 - 2.0 * value)


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
