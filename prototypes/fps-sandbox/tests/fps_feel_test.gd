extends SceneTree

## P0.2.1 movement feel suite.
##
## Covers the camera visual layer (head bob, sprint FOV, stair smoothing),
## direction responsiveness, wall/corner interaction, and the F1 panel.

const PLAYER_SCENE: String = "res://player/fps_player.tscn"
## Suite-local settings file: never touch the player's real F1 settings.
const SETTINGS_PATH: String = "user://__feel_test_settings.json"

var _lab: Node3D
var _player: FpsController
var _camera: FpsCameraEffects
var _input: LocalFpsInput
var _panel: FpsSettingsPanel
var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0).timeout.connect(_timeout)
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	var main_scene: String = "res://labs/movement_lab/movement_lab.tscn"
	if not _expect(change_scene_to_file(main_scene) == OK, "Movement Lab loads"):
		quit(1)
		return
	await scene_changed
	_lab = current_scene as Node3D
	_player = _lab.get_node("Player") as FpsController
	_camera = _player.get_node("ViewPivot/FirstPersonCamera") as FpsCameraEffects
	_input = _player.get_node("LocalInput") as LocalFpsInput
	_panel = _lab.get_node("FpsSettingsPanel") as FpsSettingsPanel
	await _frames(20)

	_check_structure()
	await _check_head_bob_disabled()
	await _check_head_bob_enabled()
	await _check_sprint_fov()
	await _check_stair_camera_smoothing()
	await _check_stairs_still_climb()
	await _check_stair_descent()
	await _check_wall_slide()
	await _check_corner()
	await _check_turn_responsiveness()
	await _check_reversal()
	await _check_panel_parameters()
	await _check_panel_profiles()
	await _check_hybrid_profile()
	await _check_stairs_all_profiles()
	await _check_custom_profile()
	await _check_settings_store()
	await _check_settings_restore()
	await _check_panel_suspends_input()

	print("FPS feel: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_structure() -> void:
	_expect(_camera != null, "Camera runs the visual effects layer")
	_expect(_panel != null and _panel.player == _player, "Settings panel is bound to the player")
	_expect(InputMap.has_action(&"toggle_settings"), "InputMap exposes toggle_settings")
	var f1_found := false
	for event in InputMap.action_get_events(&"toggle_settings"):
		if event is InputEventKey and event.physical_keycode == KEY_F1:
			f1_found = true
	_expect(f1_found, "toggle_settings is bound to F1")
	_expect(_panel.parameter_keys().slice(0, 10) == [
		&"walk_speed", &"sprint_speed", &"acceleration", &"deceleration", &"mouse_sensitivity",
		&"air_control", &"base_fov", &"head_bob_intensity", &"sprint_fov", &"stair_camera_smoothing",
	], "Panel retains the ten P0.2.2 parameters")


func _check_head_bob_disabled() -> void:
	_camera.head_bob_intensity = 0.0
	_camera.stair_camera_smoothing = 0.0
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 20.0)))
	await _frames(20)
	Input.action_press(&"move_forward")
	var peak := 0.0
	for i in 60:
		await physics_frame
		peak = maxf(peak, absf(_camera.effects_offset.y))
	Input.action_release(&"move_forward")
	await _frames(20)
	_expect(peak < 0.001, "Disabled head bob leaves the camera still (peak %.4f m)" % peak)


func _check_head_bob_enabled() -> void:
	_camera.head_bob_intensity = 0.015
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 20.0)))
	await _frames(20)
	Input.action_press(&"move_forward")
	var peak := 0.0
	for i in 90:
		await physics_frame
		peak = maxf(peak, absf(_camera.effects_offset.y))
	_expect(peak > 0.004 and peak <= 0.02,
		"Enabled head bob stays subtle (peak %.4f m)" % peak)
	Input.action_release(&"move_forward")
	await _frames(90)
	_expect(absf(_camera.effects_offset.y) < 0.002,
		"Head bob fades out when the player stops (%.4f m)" % absf(_camera.effects_offset.y))


func _check_sprint_fov() -> void:
	_camera.base_fov = 75.0
	_camera.sprint_fov = 95.0
	_camera.fov_transition_rate = 8.0
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 20.0)))
	await _frames(40)
	_expect(absf(_camera.fov - 75.0) < 0.5, "Camera rests at the base field of view")
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(2)
	var early := _camera.fov
	await _frames(45)
	var settled := _camera.fov
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(60)
	var returned := _camera.fov
	_expect(early > 75.05 and early < 94.0,
		"Sprint FOV increases gradually (%.2f after 2 frames)" % early)
	_expect(absf(settled - 95.0) < 0.6, "Sprint FOV reaches its target (%.2f)" % settled)
	_expect(absf(returned - 75.0) < 0.6, "FOV returns to base after sprint (%.2f)" % returned)


func _check_stair_camera_smoothing() -> void:
	_camera.head_bob_intensity = 0.0
	_camera.stair_camera_smoothing = 0.0
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-4.0, 0.05, -26.4)))
	await _frames(20)
	var raw := await _measure_stairs(&"move_backward", 70)

	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-4.0, 0.05, -26.4)))
	_camera.stair_camera_smoothing = 1.0
	await _frames(20)
	var smoothed := await _measure_stairs(&"move_backward", 70)

	var resting := absf(_camera.effects_offset.y)
	_camera.stair_camera_smoothing = 0.5
	_expect(raw["raw_dy"] > 0.12,
		"Raw stair ascent snaps the body %.3f m in one frame" % raw["raw_dy"])
	_expect(raw["offset_frames"] == 0, "Smoothing off leaves the camera rigid")
	_expect(smoothed["max_offset"] > 0.02 and smoothed["offset_frames"] > 20,
		"Stair smoothing offsets the camera on %d of 70 frames (max %.3f m)" % [
			smoothed["offset_frames"], smoothed["max_offset"]])
	_expect(resting < 0.002, "Stair smoothing returns the camera to rest (%.4f m)" % resting)


func _check_stairs_still_climb() -> void:
	_camera.head_bob_intensity = 0.015
	_camera.stair_camera_smoothing = 0.5
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-4.0, 0.05, -26.4)))
	await _frames(15)
	var highest := _player.global_position.y
	Input.action_press(&"move_backward")
	for i in 60:
		await physics_frame
		highest = maxf(highest, _player.global_position.y)
	Input.action_release(&"move_backward")
	await _frames(20)
	_expect(highest > 0.70, "Stairs still climbable with camera smoothing (peak %.2f m)" % highest)


func _check_stair_descent() -> void:
	# Descending used to free-fall over the treads. The body must follow them and
	# the visual layer must absorb each step-down when smoothing is enabled.
	_panel.apply_profile(&"realistic")
	_camera.head_bob_intensity = 0.0
	_camera.stair_camera_smoothing = 0.0
	var rigid := await _measure_descent()
	_camera.stair_camera_smoothing = 1.0
	var smoothed := await _measure_descent()
	_expect(rigid["max_fall_speed"] < 0.5,
		"Descent keeps the body on the treads (max fall %.2f m/s)" % rigid["max_fall_speed"])
	_expect(rigid["offset_frames"] == 0, "Smoothing off leaves the descent rigid")
	_expect(smoothed["offset_frames"] > 10 and smoothed["max_offset"] > 0.03,
		"Descent smoothing offsets the camera on %d frames (max %.3f m)" % [
			smoothed["offset_frames"], smoothed["max_offset"]])
	_expect(smoothed["max_camera_dy"] < rigid["max_camera_dy"] * 0.75,
		"Descent smoothing softens the largest camera drop (%.3f m of %.3f m)" % [
			smoothed["max_camera_dy"], rigid["max_camera_dy"]])
	# Restore the launch profile for the checks that follow.
	_panel.apply_profile(&"original")


func _measure_descent() -> Dictionary:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-4.0, 1.0, -23.45)))
	await _frames(20)
	var previous_camera := _camera.global_position.y
	var max_fall_speed := 0.0
	var max_camera_dy := 0.0
	var max_offset := 0.0
	var offset_frames := 0
	Input.action_press(&"move_forward")
	for frame in range(80):
		await physics_frame
		var camera_y := _camera.global_position.y
		max_camera_dy = maxf(max_camera_dy, absf(camera_y - previous_camera))
		previous_camera = camera_y
		max_fall_speed = maxf(max_fall_speed, absf(minf(_player.velocity.y, 0.0)))
		var offset := absf(_camera.effects_offset.y)
		max_offset = maxf(max_offset, offset)
		if offset > 0.01:
			offset_frames += 1
	Input.action_release(&"move_forward")
	await _frames(20)
	return {
		"max_fall_speed": max_fall_speed,
		"max_camera_dy": max_camera_dy,
		"max_offset": max_offset,
		"offset_frames": offset_frames,
	}


func _check_wall_slide() -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(27.625, 0.05, 10.0)))
	await _frames(15)
	Input.action_press(&"move_forward")
	Input.action_press(&"move_right")
	var start_z := _player.global_position.z
	var max_x := _player.global_position.x
	var min_z := start_z
	for i in 90:
		await physics_frame
		max_x = maxf(max_x, _player.global_position.x)
		min_z = minf(min_z, _player.global_position.z)
	Input.action_release(&"move_forward")
	Input.action_release(&"move_right")
	await _frames(15)
	_expect(max_x <= 27.76, "Diagonal input keeps the player outside the wall (x=%.3f)" % max_x)
	_expect(start_z - min_z > 3.0, "Diagonal input still slides along the wall (%.2f m)" % (start_z - min_z))


func _check_corner() -> void:
	_add_wall(Vector3(0.0, 1.0, 39.8), Vector3(10.0, 2.0, 0.4))
	_add_wall(Vector3(4.8, 1.0, 42.0), Vector3(0.4, 2.0, 4.0))
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(3.0, 0.05, 43.0)))
	await _frames(15)
	Input.action_press(&"move_forward")
	Input.action_press(&"move_right")
	await _frames(120)
	Input.action_release(&"move_forward")
	Input.action_release(&"move_right")
	await _frames(15)
	var end := _player.global_position
	_expect(end.x <= 4.29, "Corner stops the player on the vertical face (x=%.3f)" % end.x)
	_expect(end.z >= 40.31, "Corner stops the player on the horizontal face (z=%.3f)" % end.z)
	for child in _lab.get_children():
		if child.is_in_group(&"test_wall"):
			child.queue_free()
	await _frames(5)


func _check_turn_responsiveness() -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 20.0)))
	await _frames(15)
	Input.action_press(&"move_forward")
	await _frames(40)
	var entry_speed := _player.horizontal_speed
	Input.action_release(&"move_forward")
	Input.action_press(&"move_right")
	var frames := -1
	var minimum := 999.0
	for i in 40:
		await physics_frame
		minimum = minf(minimum, _player.horizontal_speed)
		if frames < 0 and _player.velocity.x > 0.8 * _player.walk_speed:
			frames = i + 1
	Input.action_release(&"move_right")
	await _frames(15)
	_expect(frames > 0 and frames <= 18,
		"90 degree turn reaches 80%% lateral speed in %d frames" % frames)
	_expect(minimum >= 0.6 * entry_speed,
		"Turn keeps at least 60%% of entry speed (%.2f of %.2f m/s)" % [minimum, entry_speed])


func _check_reversal() -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 20.0)))
	await _frames(15)
	Input.action_press(&"move_forward")
	await _frames(40)
	var z_before := _player.global_position.z
	Input.action_release(&"move_forward")
	Input.action_press(&"move_backward")
	await _frames(45)
	Input.action_release(&"move_backward")
	var z_after := _player.global_position.z
	await _frames(15)
	_expect(z_after > z_before + 0.5,
		"Reversal moves the player the other way (%.2f m)" % (z_after - z_before))


func _check_panel_parameters() -> void:
	_panel.reset_to_p02()
	_expect(is_equal_approx(_player.walk_speed, 4.5), "P0.2 reset restores walk speed")
	_expect(is_equal_approx(_player.sprint_speed, 7.5), "P0.2 reset restores sprint speed")
	_expect(is_equal_approx(_player.acceleration, 20.0), "P0.2 reset restores acceleration")
	_expect(is_equal_approx(_camera.stair_camera_smoothing, 0.0),
		"P0.2 reset neutralises the visual effects")

	_panel.set_parameter(&"walk_speed", 6.0)
	_expect(is_equal_approx(_player.walk_speed, 6.0), "Panel writes walk speed live")
	_panel.set_parameter(&"mouse_sensitivity", 0.4)
	_expect(is_equal_approx(_input.mouse_sensitivity, 0.4), "Panel writes mouse sensitivity live")
	_panel.set_parameter(&"head_bob_intensity", 0.03)
	_expect(is_equal_approx(_camera.head_bob_intensity, 0.03), "Panel writes head bob live")
	_panel.set_parameter(&"walk_speed", 99.0)
	_expect(is_equal_approx(_player.walk_speed, 10.0), "Panel clamps values to its range")
	var rows := _panel.get_node("Panel/Margin/Layout/Parameters/Rows") as VBoxContainer
	_expect(rows.get_child_count() == _panel.parameter_keys().size(),
		"Panel builds one row per parameter")
	var first_row := rows.get_child(0) as HBoxContainer
	var value_label := first_row.get_child(2) as Label
	_expect(value_label.text == "10.0", "Panel displays the numeric value (%s)" % value_label.text)


func _check_panel_profiles() -> void:
	_panel.apply_profile(&"dynamic")
	var dynamic_walk := _player.walk_speed
	var dynamic_sprint := _player.sprint_speed
	_expect(is_equal_approx(dynamic_walk, 5.2) and is_equal_approx(dynamic_sprint, 9.0),
		"Dynamic profile applies its values")
	_panel.apply_profile(&"realistic")
	_expect(is_equal_approx(_player.walk_speed, 3.6) and is_equal_approx(_camera.sprint_fov, 77.0),
		"Realistic profile applies its values")
	_expect(not is_equal_approx(_player.walk_speed, dynamic_walk),
		"Dynamic and realistic profiles differ")
	_panel.apply_profile(&"original")
	_expect(is_equal_approx(_player.walk_speed, 4.5) and is_equal_approx(_camera.sprint_fov, 75.0)
		and is_equal_approx(_camera.stair_camera_smoothing, 0.0),
		"Original profile restores the P0.2 reference")


func _check_hybrid_profile() -> void:
	_panel.apply_profile(&"hybrid")
	_expect(is_equal_approx(_player.walk_speed, 4.4) and is_equal_approx(_player.sprint_speed, 7.5),
		"Ostravon Hybrid applies its compromise speeds")
	_expect(_player.acceleration > 11.0 and _player.acceleration < 34.0,
		"Ostravon Hybrid acceleration sits between Réaliste and Dynamique")
	_expect(is_equal_approx(_camera.stair_camera_smoothing, 0.72),
		"Ostravon Hybrid keeps stair camera smoothing")


func _check_stairs_all_profiles() -> void:
	for profile: StringName in [&"original", &"dynamic", &"realistic", &"hybrid"]:
		_panel.apply_profile(profile)
		var low := await _climb_stairs(Vector3(-4.0, 0.05, -26.6))
		var high := await _climb_stairs(Vector3(1.0, 0.05, -26.6))
		var profile_name := MovementProfiles.display_name(profile)
		_expect(low > 0.70, "%s climbs the low staircase (peak %.2f m)" % [profile_name, low])
		_expect(high > 1.10, "%s climbs the high staircase (peak %.2f m)" % [profile_name, high])


func _climb_stairs(position: Vector3) -> float:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	await _frames(12)
	var highest := _player.global_position.y
	Input.action_press(&"move_backward")
	for frame in range(120):
		await physics_frame
		highest = maxf(highest, _player.global_position.y)
	Input.action_release(&"move_backward")
	await _frames(8)
	return highest


func _check_custom_profile() -> void:
	_panel.apply_profile(&"dynamic")
	_panel.set_parameter(&"walk_speed", 4.9)
	_panel.save_custom_profile()
	_expect(_panel.has_custom_profile(), "The panel captures a custom profile")
	_panel.apply_profile(&"realistic")
	_panel.load_custom_profile()
	_expect(is_equal_approx(_player.walk_speed, 4.9),
		"The panel reloads the custom profile values")


func _check_settings_store() -> void:
	var path := "user://__feel_store_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var store := MovementSettingsStore.new(path)
	_expect(not store.has_saved_settings(), "Settings store starts empty")
	var values: Dictionary[StringName, float] = {&"walk_speed": 4.4, &"acceleration": 19.0}
	var custom: Dictionary[StringName, float] = {&"walk_speed": 4.1}
	_expect(store.save_settings(values, custom, &"hybrid") == OK, "Settings store writes a file")
	var loaded := store.load_settings()
	_expect(loaded.get("last_profile", &"") == &"hybrid",
		"Settings store round-trips the profile")
	_expect(is_equal_approx(float(loaded["values"].get(&"acceleration", 0.0)), 19.0),
		"Settings store round-trips movement values")
	_expect(is_equal_approx(float(loaded["custom"].get(&"walk_speed", 0.0)), 4.1),
		"Settings store round-trips the custom profile")
	# A newer format or corrupt file must fall back to defaults, never crash.
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version": 99, "values": {"walk_speed": 99.0}}')
	file.close()
	_expect(store.load_settings().is_empty(), "A newer settings format is ignored")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("[1, 2, 3]")
	file.close()
	_expect(store.load_settings().is_empty(), "Non-object settings fall back to defaults")
	store.clear()
	_expect(not store.has_saved_settings(), "Settings store clears its file")


func _check_settings_restore() -> void:
	# Simulate a new session: seed the suite file, then build a fresh panel
	# bound to the same player and let it restore the saved values.
	var store := MovementSettingsStore.new(SETTINGS_PATH)
	var values: Dictionary[StringName, float] = {
		&"walk_speed": 4.4,
		&"sprint_speed": 7.5,
		&"stair_camera_smoothing": 0.72,
	}
	var custom: Dictionary[StringName, float] = {&"walk_speed": 4.1}
	_expect(store.save_settings(values, custom, &"hybrid") == OK, "Session settings are written")
	var scene := load("res://ui/fps_settings_panel.tscn") as PackedScene
	var restored := scene.instantiate() as FpsSettingsPanel
	restored.player = _player
	root.add_child(restored)
	await _frames(2)
	_expect(is_equal_approx(_player.walk_speed, 4.4)
		and is_equal_approx(_camera.stair_camera_smoothing, 0.72),
		"A new session restores the saved values")
	_expect(restored.has_custom_profile(), "A new session restores the custom profile")
	restored.free()


func _check_panel_suspends_input() -> void:
	var open_event := InputEventKey.new()
	open_event.keycode = KEY_F1
	open_event.physical_keycode = KEY_F1
	open_event.pressed = true
	Input.parse_input_event(open_event)
	await _frames(2)
	_expect(_panel.is_open() and _panel.visible, "F1 opens the settings panel")
	var start := _player.global_position
	Input.action_press(&"move_forward")
	await _frames(12)
	Input.action_release(&"move_forward")
	_expect(_player.global_position.distance_to(start) < 0.02,
		"Open panel suspends the movement input")
	Input.parse_input_event(open_event)
	await _frames(2)
	_expect(not _panel.is_open() and not _panel.visible, "F1 closes the settings panel")
	_expect(_input.is_captured(), "Closing the panel restores mouse capture")
	await _frames(5)


func _measure_stairs(action: StringName, frames: int) -> Dictionary:
	var pivot := _camera.get_parent() as Node3D
	var previous_pivot: float = pivot.global_position.y
	var raw_dy := 0.0
	var max_offset := 0.0
	var offset_frames := 0
	Input.action_press(action)
	for i in frames:
		await physics_frame
		var pivot_y: float = pivot.global_position.y
		raw_dy = maxf(raw_dy, absf(pivot_y - previous_pivot))
		previous_pivot = pivot_y
		var offset := absf(_camera.effects_offset.y)
		max_offset = maxf(max_offset, offset)
		if offset > 0.01:
			offset_frames += 1
	Input.action_release(action)
	await _frames(15)
	return {"raw_dy": raw_dy, "max_offset": max_offset, "offset_frames": offset_frames}


func _add_wall(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.add_to_group(&"test_wall")
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	body.position = center
	_lab.add_child(body)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)
	return condition


func _timeout() -> void:
	printerr("FAIL: FPS feel suite exceeded its time limit.")
	quit(1)
