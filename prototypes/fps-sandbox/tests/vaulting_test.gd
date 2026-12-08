extends SceneTree

const SETTINGS_PATH: String = "user://__vaulting_test_settings.json"
const PHYSICS_HZ: float = 60.0

var _player: FpsController
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(45.0).timeout.connect(_timeout)
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	var store := MovementSettingsStore.new()
	store.clear()
	var scene: String = "res://labs/movement_lab/movement_lab.tscn"
	if change_scene_to_file(scene) != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	await _frames(15)

	await _check_success(-12.0, false, "Walking / minimum height")
	await _check_success(-6.0, true, "Sprinting")
	await _check_success(0.0, true, "Maximum height and depth")
	await _check_jump_fallback()
	await _check_posture_exclusions()
	await _check_interruption()
	await _check_successive_obstacles()
	_check_settings(store)
	store.clear()
	print("Vaulting: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_success(lane: float, sprinting: bool, label: String) -> void:
	await _place(Vector3(lane, 0.05, -36.0))
	await _approach(-40.92, sprinting)
	var entry := _player.horizontal_speed
	await _tap_jump()
	_expect(_vaulting(), "%s starts on a brief Space tap" % label)
	var data := await _observe_vault()
	var duration: float = data.time
	var planned := _player.get_parkour_duration()
	var peak: float = data.peak
	var displacement: float = data.max_step
	var camera: float = data.camera
	var exit_speed := -_player.velocity.z
	_expect(absf(duration - planned) <= 1.0 / PHYSICS_HZ + 0.001,
		"%s duration %.3f s" % [label, duration])
	_expect(peak > 0.35 and displacement < 0.40 and _player.global_position.z < -42.55,
		"%s clears the box (peak %.2f m, maximum tick %.3f m)" % [label, peak, displacement])
	_expect(absf(exit_speed - entry * 0.75) < 0.12,
		"%s retains momentum %.2f → %.2f m/s" % [label, entry, exit_speed])
	_expect(camera > 0.015, "%s blends the vault camera" % label)
	_release_controls()
	await _frames(20)
	_expect(_player.is_on_floor(), "%s lands on supported ground" % label)


func _check_jump_fallback() -> void:
	for lane_name: String in ["Open ground", "Tall wall", "Deep wall", "Low roof", "Blocked landing"]:
		var lane := {"Open ground": 36.0, "Tall wall": 6.0, "Deep wall": 12.0,
			"Low roof": 18.0, "Blocked landing": 24.0}
		await _place(Vector3(lane[lane_name], 0.05, -37.0))
		await _approach(-40.92, false)
		await _tap_jump()
		_expect(not _vaulting() and _player.velocity.y > 0.0,
			"%s falls back to the ordinary jump" % lane_name)
	await _place(Vector3(36.0, 0.05, -45.0))
	await _approach(-48.65, false)
	await _tap_jump()
	_expect(not _vaulting() and _player.velocity.y > 0.0,
		"Missing support beyond the obstacle falls back to the ordinary jump")
	await _place(Vector3(-12.0, 0.05, -40.90))
	await _tap_jump()
	_expect(not _vaulting() and _player.velocity.y > 0.0,
		"Jump without intention toward the obstacle does not vault")


func _check_posture_exclusions() -> void:
	await _place(Vector3(-6.0, 0.05, -40.45))
	await _tap_jump()
	await _approach(-40.85, false)
	await _tap_jump()
	_expect(not _vaulting() and not _player.is_on_floor(),
		"Airborne player cannot convert a second jump tap into a vault")

	await _place(Vector3(-6.0, 0.05, -40.20))
	Input.action_press(&"crouch")
	await _frames(20)
	await _approach(-40.90, false)
	await _tap_jump()
	_expect(not _vaulting() and _player.velocity.y > 0.0, "Crouched jump cannot start a vault")

	await _place(Vector3(-6.0, 0.05, -40.20))
	Input.action_press(&"toggle_prone")
	await _frames(2)
	Input.action_release(&"toggle_prone")
	await _frames(32)
	await _approach(-40.85, false)
	var ground_y := _player.global_position.y
	await _tap_jump()
	# Jumping out of prone now starts the rise, but it must never become a vault
	# nor launch the horizontal capsule off the floor.
	_expect(not _vaulting() and _player.is_on_floor()
		and absf(_player.global_position.y - ground_y) < 0.05,
		"A prone jump neither vaults nor leaves the ground")

	await _place(Vector3(-6.0, 0.05, -36.0))
	await _approach(-40.84, true)
	Input.action_press(&"crouch")
	await _frames(2)
	# This suite checks vault eligibility, so the slide jump is disabled here;
	# jump_slide_landing_test.gd owns the slide-jump behaviour itself.
	_player.slide_jump_enabled = false
	await _tap_jump()
	_expect(_player.get_posture() == FpsController.Posture.SLIDING,
		"A jump tap does not convert a slide into a vault")
	_player.slide_jump_enabled = true
	Input.action_release(&"crouch")


func _check_interruption() -> void:
	await _place(Vector3(-6.0, 0.05, -37.0))
	await _approach(-40.92, true)
	await _tap_jump()
	_expect(_vaulting(), "Interruption starts with a clear planned trajectory")
	var wall := StaticBody3D.new()
	wall.position = Vector3(-6.0, 1.5, -42.55)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.0, 2.0, 0.15)
	collision.shape = shape
	wall.add_child(collision)
	current_scene.add_child(wall)
	var data := await _observe_vault()
	_expect(float(data.time) < 0.45 and _player.global_position.z > -42.45
		and absf(_player.velocity.z) < 0.05,
		"New obstruction cancels at %.3f s without crossing or retaining speed" % data.time)
	_release_controls()
	wall.queue_free()
	await _frames(35)
	_expect(_player.is_on_floor(), "Gravity and normal support resume after the interruption")


func _check_successive_obstacles() -> void:
	await _place(Vector3(30.0, 0.05, -37.0))
	await _approach(-40.92, false)
	await _tap_jump()
	_expect(_vaulting(), "First obstacle in succession is vaultable")
	await _observe_vault()
	await _approach(-44.65, false)
	await _tap_jump()
	_expect(_vaulting(), "Second press vaults the next obstacle")
	await _observe_vault()
	_expect(_player.global_position.z < -46.35, "Course finishes beyond the second obstacle")
	_release_controls()


func _check_settings(store: MovementSettingsStore) -> void:
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	var keys := [&"vault_min_height", &"vault_max_height", &"vault_max_depth",
		&"vault_detect_distance", &"vault_duration", &"vault_momentum_keep", &"vault_camera_weight"]
	for key: StringName in keys:
		_expect(panel.parameter_keys().has(key), "F1 exposes %s" % key)
	panel.set_parameter(&"vault_momentum_keep", 0.68)
	panel.neutralise_immersion()
	_expect(is_zero_approx(panel.get_parameter(&"vault_camera_weight")),
		"Neutral immersion disables the optional vault camera framing")
	panel.save_custom_profile()
	var saved := store.load_settings()
	_expect(is_equal_approx(float(saved.get("values", {}).get(&"vault_momentum_keep", 0.0)), 0.68)
		and is_equal_approx(float(saved.get("custom", {}).get(&"vault_momentum_keep", 0.0)), 0.68),
		"Vaulting settings persist in the existing current and custom profiles")


func _place(point: Vector3) -> void:
	_release_controls()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, point))
	await _frames(15)


func _approach(target_z: float, sprinting: bool) -> void:
	Input.action_press(&"move_forward")
	if sprinting:
		Input.action_press(&"sprint")
	for frame in range(160):
		if _player.global_position.z <= target_z:
			return
		await physics_frame


func _tap_jump() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.physical_keycode = KEY_SPACE
	event.pressed = true
	Input.parse_input_event(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(2)


func _observe_vault() -> Dictionary:
	var duration := _player.get_parkour_progress() * _player.get_parkour_duration()
	var peak := _player.global_position.y
	var max_step := 0.0
	var camera := 0.0
	for frame in range(65):
		if not _vaulting():
			break
		var last := _player.global_position
		await physics_frame
		duration += 1.0 / PHYSICS_HZ
		peak = maxf(peak, _player.global_position.y)
		max_step = maxf(max_step, _player.global_position.distance_to(last))
		camera = maxf(camera, absf(_player.first_person_camera.rotation.x))
	return {"time": duration, "peak": peak, "max_step": max_step, "camera": camera}


func _vaulting() -> bool:
	return _player.get_posture() == FpsController.Posture.VAULTING


func _release_controls() -> void:
	for action: StringName in [&"move_forward", &"sprint", &"crouch", &"jump", &"toggle_prone"]:
		Input.action_release(action)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _expect(condition: bool, text: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", text)
	else:
		_failures += 1
		printerr("FAIL: ", text)


func _timeout() -> void:
	printerr("FAIL: Vaulting suite timed out")
	quit(1)
