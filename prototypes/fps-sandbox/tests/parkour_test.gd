extends SceneTree

const SETTINGS_PATH: String = "user://__parkour_test_settings.json"
const HZ: float = 60.0

var _player: FpsController
var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0).timeout.connect(_timeout)
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	var store := MovementSettingsStore.new()
	store.clear()
	var scene: String = "res://labs/movement_lab/movement_lab.tscn"
	if change_scene_to_file(scene) != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	await _check_mantle(18.0, 1.20)
	await _check_mantle(10.0, 2.00)
	await _check_context()
	await _check_adaptive_vault()
	await _check_mantle_interruption()
	await _check_chain()
	_check_settings(store)
	store.clear()
	print("Parkour: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_mantle(center: float, height: float) -> void:
	await _place(Vector3(41.5, 0.05, center + 5.0))
	await _approach(center + 1.7)
	await _tap_jump()
	_expect(_player.get_posture() == FpsController.Posture.MANTLING,
		"%.2f m platform selects a mantle on one Space tap" % height)
	_expect(_player.get_parkour_progress() > 0.0, "Mantle advances on the input tick")
	_release()
	var data := await _observe()
	_expect(absf(float(data.elapsed) - float(data.planned)) <= 1.0 / HZ
		and float(data.elapsed) > 0.35, "%.2f m mantle lasts %.3f s" % [height, data.elapsed])
	_expect(float(data.max_step) < 0.30 and float(data.max_camera_pitch) > 0.015,
		"Mantle and camera transition continuously (max motion %.3f m/tick)" % data.max_step)
	await _frames(12)
	_expect(_player.is_on_floor() and absf(_player.global_position.y - height) < 0.025,
		"Mantle finishes grounded on top with input released")
	var last := _player.global_position
	Input.action_press(&"move_right")
	await _frames(5)
	_expect(_player.global_position.x > last.x + 0.015, "Movement control resumes on the platform")
	_release()


func _check_context() -> void:
	for center: float in [2.0, -6.0, -14.0, -22.0]:
		await _place(Vector3(41.5, 0.05, center + 4.0))
		await _approach(center + 1.50)
		await _tap_jump()
		_expect(not _player.is_parkouring() and _player.velocity.y > 0.0,
			"Blocked, shallow, tall or narrow platform at z=%.2f falls back to jump" % center)
	await _place(Vector3(41.5, 0.05, 14.5))
	await _approach(11.60)
	_player.mantle_max_height = 1.8
	await _tap_jump()
	_expect(not _player.is_parkouring() and _player.velocity.y > 0.0,
		"Tuning maximum height rejects the same 2 m platform")
	_player.mantle_max_height = 2.0
	await _place(Vector3(47, 0.05, 29.0))
	await _approach(27.15)
	await _tap_jump()
	_expect(not _player.is_parkouring() and _player.velocity.y > 0.0,
		"The mixed course starts with an ordinary jump over the low block")


func _check_adaptive_vault() -> void:
	var walk := await _measure_vault(false, 47.0, 25.0, 21.12)
	var sprint := await _measure_vault(true, 47.0, 25.0, 21.12)
	var tall := await _measure_vault(true, 0.0, -36.0, -40.90)
	_expect(float(walk.elapsed) > float(sprint.elapsed) + 0.025,
		"Same vault: walk %.3f s, sprint %.3f s" % [walk.elapsed, sprint.elapsed])
	_expect(float(tall.elapsed) > float(sprint.elapsed) + 0.035,
		"Larger vault at sprint speed takes %.3f s" % tall.elapsed)
	_expect(float(sprint.max_step) < 0.30 and float(sprint.speed_change) < 2.6,
		"Sprint vault travels at most %.3f m/tick, Δ horizontal speed at most %.2f m/s/tick" %
		[sprint.max_step, sprint.speed_change])


func _measure_vault(sprint: bool, lane: float, start: float, target: float) -> Dictionary:
	await _place(Vector3(lane, 0.05, start))
	await _approach(target, sprint)
	var entry := _player.horizontal_speed
	await _tap_jump()
	_expect(_player.get_posture() == FpsController.Posture.VAULTING,
		"Narrow obstacle selects the vault while %s" % ("sprinting" if sprint else "walking"))
	var data := await _observe()
	_expect(absf(-_player.velocity.z - entry * 0.75) < 0.14,
		"Vault retains configured momentum (%.2f → %.2f m/s)" % [entry, -_player.velocity.z])
	_release()
	return data


func _check_mantle_interruption() -> void:
	await _place(Vector3(41.5, 0.05, 22.0))
	await _approach(19.65)
	await _tap_jump()
	_expect(_player.get_posture() == FpsController.Posture.MANTLING,
		"Interruption test starts from a valid mantle")
	var wall := StaticBody3D.new()
	wall.position = Vector3(41.5, 2.25, 18.70)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.4, 1.6, 0.12)
	collider.shape = shape
	wall.add_child(collider)
	current_scene.add_child(wall)
	var data := await _observe()
	_expect(float(data.elapsed) < float(data.planned) and _player.global_position.z > 18.68
		and _player.velocity.length() < 0.05,
		"Unplanned obstruction aborts the mantle at %.3f s without crossing it" % data.elapsed)
	_release()
	wall.queue_free()
	await _frames(40)
	_expect(_player.is_on_floor() and _player.global_position.y < 0.1,
		"Interrupted mantle returns to normal gravity and contact")


func _check_chain() -> void:
	await _place(Vector3(47.0, 0.05, 17.8))
	await _approach(16.42)
	await _tap_jump()
	_expect(_player.get_posture() == FpsController.Posture.MANTLING,
		"First platform in the chain can be mantled")
	_release()
	await _observe()
	await _frames(8)
	var first_y := _player.global_position.y
	await _approach(13.45)
	await _tap_jump()
	_expect(_player.get_posture() == FpsController.Posture.MANTLING and first_y > 1.12,
		"Second platform is evaluated relative to the first")
	_release()
	await _observe()
	await _frames(8)
	_expect(_player.is_on_floor() and absf(_player.global_position.y - 2.4) < 0.025,
		"Successive mantles reach a surface 2.40 m above the terrain")


func _check_settings(store: MovementSettingsStore) -> void:
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	for key: StringName in [&"mantle_max_height", &"mantle_min_depth", &"mantle_duration"]:
		_expect(panel.parameter_keys().has(key), "F1 exposes %s" % key)
	panel.set_parameter(&"mantle_max_height", 1.85)
	panel.save_custom_profile()
	var saved := store.load_settings()
	_expect(is_equal_approx(float(saved.get("values", {}).get(&"mantle_max_height", 0.0)), 1.85)
		and is_equal_approx(float(saved.get("custom", {}).get(&"mantle_max_height", 0.0)), 1.85),
		"Current and custom settings persist the new mantle parameter")


func _observe() -> Dictionary:
	var planned := _player.get_parkour_duration()
	var elapsed := _player.get_parkour_progress() * planned
	var max_step := 0.0
	var max_camera_pitch := 0.0
	var speed_change := 0.0
	var last_speed := -_player.velocity.z
	for frame in range(120):
		if not _player.is_parkouring():
			break
		var previous := _player.global_position
		await physics_frame
		elapsed += 1.0 / HZ
		var step := _player.global_position - previous
		var speed := -step.z * HZ
		speed_change = maxf(speed_change, absf(speed - last_speed))
		last_speed = speed
		max_step = maxf(max_step, step.length())
		max_camera_pitch = maxf(max_camera_pitch, absf(_player.first_person_camera.rotation.x))
	return {"elapsed": elapsed, "planned": planned, "max_step": max_step,
		"speed_change": speed_change, "max_camera_pitch": max_camera_pitch}


func _place(point: Vector3) -> void:
	_release()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, point))
	await _frames(15)


func _approach(target_z: float, sprint: bool = false) -> void:
	Input.action_press(&"move_forward")
	if sprint:
		Input.action_press(&"sprint")
	for frame in range(140):
		if _player.global_position.z <= target_z:
			return
		await physics_frame


func _tap_jump() -> void:
	var press := InputEventKey.new()
	press.keycode = KEY_SPACE
	press.physical_keycode = KEY_SPACE
	press.pressed = true
	Input.parse_input_event(press)
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(2)


func _release() -> void:
	for key: StringName in [&"move_forward", &"move_right", &"sprint", &"jump"]:
		Input.action_release(key)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _timeout() -> void:
	printerr("FAIL: Parkour suite timed out")
	quit(1)
