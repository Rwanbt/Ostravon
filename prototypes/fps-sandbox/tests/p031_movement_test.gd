extends SceneTree

## P0.3.1 suite: configurable slide variant, crouch input memory, immersion
## camera effects and the reorganised F1 panel.
##
## The suite loads the real Movement Lab so the measurements use the same
## physics as the game. Everything is restored to the P0.3 reference at the end.

const SETTINGS_PATH: String = "user://__p031_test_settings.json"
const PANEL_SCENE: PackedScene = preload("res://ui/fps_settings_panel.tscn")
const PHYSICS_HZ: float = 60.0
const FLAT_TRACK: Vector3 = Vector3(-44.0, 0.05, 41.0)
const OPEN_GROUND: Vector3 = Vector3(0.0, 0.05, 20.0)

var _player: FpsController
var _camera: FpsCameraEffects
var _panel: FpsSettingsPanel
var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(180.0).timeout.connect(_timeout)
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	MovementSettingsStore.new().clear()
	var scene: String = "res://labs/movement_lab/movement_lab.tscn"
	if change_scene_to_file(scene) != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_panel = current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	_camera = _player.first_person_camera as FpsCameraEffects
	await _frames(20)

	_check_presets()
	_check_categories()
	_check_panel_rows()
	_check_mobility_calibration()
	_check_slide_preset_application()
	_check_profiles_leave_slide_alone()
	await _check_slide_physics()
	await _check_steering_comparison()
	await _check_input_buffer()
	await _check_brief_crouch_tap()
	await _check_movement_tilt()
	await _check_landing_dip()
	await _check_slide_framing()
	await _check_persistence()

	_panel.apply_slide_preset(MovementProfiles.SLIDE_P03)
	MovementSettingsStore.new().clear()
	print("P0.3.1 movement: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_presets() -> void:
	var reference := MovementProfiles.SLIDE_VALUES_P03
	_expect(is_equal_approx(reference[&"slide_min_speed"], 5.5)
		and is_equal_approx(reference[&"slide_duration"], 1.5)
		and is_equal_approx(reference[&"slide_friction"], 4.0)
		and is_equal_approx(reference[&"slide_steering"], 0.20)
		and is_equal_approx(reference[&"slide_input_buffer"], 0.0),
		"P0.3 slide preset keeps the launch reference values")
	_expect(is_equal_approx(_player.slide_min_speed, 5.5)
		and is_equal_approx(_player.slide_duration, 1.5)
		and is_equal_approx(_player.slide_friction, 4.0)
		and is_equal_approx(_player.slide_steering, 0.20)
		and is_equal_approx(_player.slide_input_buffer, 0.0),
		"Controller launch values are the P0.3 reference")
	var variant := MovementProfiles.SLIDE_VALUES_P031
	_expect(is_equal_approx(variant[&"slide_min_speed"], 4.8)
		and is_equal_approx(variant[&"slide_duration"], 2.0)
		and is_equal_approx(variant[&"slide_friction"], 3.0)
		and is_equal_approx(variant[&"slide_steering"], 0.30)
		and is_equal_approx(variant[&"slide_slope_influence"], 1.0)
		and is_equal_approx(variant[&"slide_input_buffer"], 0.15),
		"P0.3.1 preset matches the requested variant")
	_expect(MovementProfiles.slide_display_name(MovementProfiles.SLIDE_P031) != ""
		and MovementProfiles.slide_display_name(MovementProfiles.SLIDE_P03) != "",
		"Both slide presets have a display name")


func _check_categories() -> void:
	var ids := _panel.category_ids()
	_expect(ids == [&"movement", &"posture", &"slide", &"camera", &"animations",
		&"roll", &"stamina", &"lean", &"swim", &"weapon", &"aim", &"combat_motion", &"damage", &"dummy"], "F1 preserves movement categories and adds gunplay categories")
	_panel.set_aim_advanced(true)
	var covered := true
	for key: StringName in _panel.parameter_keys():
		var found := false
		for category: StringName in ids:
			_panel.set_category_filter(category)
			var row := _row(key)
			found = found or (row != null and row.visible)
		covered = covered and found
	_panel.set_aim_advanced(false)
	_expect(covered, "Every F1 parameter belongs to a category, including advanced calibration")
	_panel.set_category_filter(&"slide")
	var slide_visible := _row(&"slide_min_speed") != null and _row(&"slide_min_speed").visible
	var walk_hidden := _row(&"walk_speed") == null or not _row(&"walk_speed").visible
	_expect(slide_visible and walk_hidden, "The Glissade filter shows only slide rows")
	_panel.set_category_filter(&"all")
	_expect(_row(&"walk_speed").visible and _row(&"slide_min_speed").visible,
		"The Tout filter restores every row")
	_expect(_panel.active_category() == &"all", "The panel reports its active filter")


func _check_panel_rows() -> void:
	var rows := _rows()
	_expect(rows.get_child_count() == _panel.parameter_keys().size(),
		"Category filtering keeps the flat historical row list")
	_expect(_panel.parameter_keys().slice(0, 8) == [
		&"walk_speed", &"sprint_speed", &"acceleration", &"deceleration",
		&"air_control", &"head_bob_intensity", &"sprint_fov", &"stair_camera_smoothing",
	] and not _panel.parameter_keys().has(&"mouse_sensitivity")
		and not _panel.parameter_keys().has(&"base_fov"),
		"F1 keeps its P0.2.2 calibration order; sensitivity and FOV are player preferences")
	for key: StringName in [&"slide_input_buffer", &"movement_tilt_degrees", &"landing_dip",
			&"slide_camera_drop", &"slide_fov_boost"]:
		_expect(_panel.parameter_keys().has(key), "F1 exposes %s" % key)


func _check_mobility_calibration() -> void:
	_panel.set_parameter(&"jump_descent_gravity", 2.0)
	_panel.set_parameter(&"stamina_unarmed_multiplier", 2.5)
	_panel.set_parameter(&"lean_max_offset", 0.3)
	_panel.set_parameter(&"swim_reload_multiplier", 0.5)
	_expect(is_equal_approx(_player.jump_descent_gravity, 2.0) and is_equal_approx(_player.stamina.stamina_unarmed_multiplier, 2.5), "F1 updates actual jump and stamina owners")
	_expect(is_equal_approx(_player.lean.lean_max_offset, 0.3) and is_equal_approx(_player.swim_reload_multiplier, 0.5), "F1 updates actual lean and swimming owners")
	for category: StringName in [&"movement", &"stamina", &"lean", &"swim"]:
		_panel.set_category_filter(category)
		_panel._reset_mobility_category()
	_expect(is_equal_approx(_player.jump_descent_gravity, 1.8) and is_equal_approx(_player.stamina.stamina_unarmed_multiplier, 2.0) and is_equal_approx(_player.lean.lean_max_offset, 0.25) and is_equal_approx(_player.swim_reload_multiplier, 0.6), "F1 category reset restores authored mobility defaults")
	_panel.set_category_filter(&"all")


func _check_slide_preset_application() -> void:
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P031)
	_expect(is_equal_approx(_player.slide_min_speed, 4.8)
		and is_equal_approx(_player.slide_duration, 2.0)
		and is_equal_approx(_player.slide_friction, 3.0)
		and is_equal_approx(_player.slide_steering, 0.30)
		and is_equal_approx(_player.slide_input_buffer, 0.15),
		"The P0.3.1 button writes every variant value")
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P03)
	_expect(is_equal_approx(_player.slide_min_speed, 5.5)
		and is_equal_approx(_player.slide_duration, 1.5)
		and is_equal_approx(_player.slide_friction, 4.0)
		and is_equal_approx(_player.slide_steering, 0.20)
		and is_equal_approx(_player.slide_input_buffer, 0.0),
		"The P0.3 button restores the comparison reference")
	_panel.set_parameter(&"movement_tilt_degrees", 3.0)
	_panel.set_parameter(&"landing_dip", 0.08)
	_panel.reset_to_p02()
	_expect(is_equal_approx(_player.slide_min_speed, 5.5)
		and is_equal_approx(_camera.movement_tilt_degrees, 0.0)
		and is_equal_approx(_camera.landing_dip, 0.0)
		and is_equal_approx(_camera.slide_camera_drop, 0.0)
		and is_equal_approx(_camera.slide_fov_boost, 0.0),
		"The reset restores the slide reference and neutralises immersion")
	_camera.movement_tilt_degrees = 1.2
	_camera.landing_dip = 0.03
	_camera.slide_camera_drop = 0.10
	_camera.slide_fov_boost = 4.0


func _check_profiles_leave_slide_alone() -> void:
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P031)
	_panel.apply_profile(MovementProfiles.HYBRID)
	_expect(is_equal_approx(_player.walk_speed, 4.4)
		and is_equal_approx(_player.slide_friction, 3.0)
		and is_equal_approx(_player.slide_input_buffer, 0.15),
		"Applying a movement profile keeps the slide variant")
	_panel.apply_profile(MovementProfiles.ORIGINAL)
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P031)


func _check_slide_physics() -> void:
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P03)
	var reference := await _measure_slide()
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P031)
	var variant := await _measure_slide()
	_expect(variant["posture"], "The variant starts a slide from a sprint")
	_expect(absf(float(variant["deceleration"]) - 3.0) < 0.2,
		"Variant deceleration is %.2f m/s²" % variant["deceleration"])
	_expect(absf(float(variant["duration"]) - 2.0) <= 0.05,
		"Variant reaches its %.2f s duration cap" % variant["duration"])
	_expect(float(variant["distance"]) > 7.5 and float(variant["distance"]) < 10.0,
		"Variant covers %.2f m without an artificial boost" % variant["distance"])
	_expect(float(variant["distance"]) > float(reference["distance"]) + 1.0,
		"The variant slides farther than the P0.3 reference (%.2f m)" % reference["distance"])
	_expect(float(variant["start_speed"]) <= float(variant["approach"]) + 0.03,
		"The slide starts at the sprint speed, not above it")
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P03)


func _measure_slide() -> Dictionary:
	await _place(FLAT_TRACK)
	Input.action_press(&"sprint")
	await _press(&"move_right", 36)
	var approach := _player.horizontal_speed
	Input.action_press(&"crouch")
	await _frames(2)
	var sliding := _player.get_posture() == FpsController.Posture.SLIDING
	var start_speed := _player.horizontal_speed
	var start_x := _player.global_position.x
	Input.action_release(&"crouch")
	Input.action_release(&"move_right")
	var speed_after_30 := start_speed
	var frames := 0
	while frames < 240 and _player.get_posture() == FpsController.Posture.SLIDING:
		await physics_frame
		frames += 1
		if frames == 30:
			speed_after_30 = _player.horizontal_speed
	var deceleration := (start_speed - speed_after_30) * PHYSICS_HZ / 30.0
	var result := {
		"posture": sliding,
		"approach": approach,
		"start_speed": start_speed,
		"deceleration": deceleration,
		"duration": frames / PHYSICS_HZ,
		"distance": absf(_player.global_position.x - start_x),
	}
	_release_inputs()
	await _frames(40)
	return result


func _check_steering_comparison() -> void:
	var reference := await _measure_steering(0.20)
	var variant := await _measure_steering(0.30)
	_expect(reference > 4.0 and reference < 13.5,
		"P0.3 steering turns %.1f° in 20 ticks" % reference)
	_expect(variant > reference * 1.3 and variant < 30.0,
		"P0.3.1 steering turns %.1f° in 20 ticks" % variant)
	_player.slide_steering = 0.20


func _measure_steering(steering: float) -> float:
	_player.slide_steering = steering
	await _place(FLAT_TRACK)
	Input.action_press(&"sprint")
	await _press(&"move_right", 36)
	Input.action_press(&"crouch")
	await _frames(2)
	Input.action_release(&"move_right")
	Input.action_press(&"move_forward")
	await _frames(20)
	var direction := Vector2(_player.velocity.x, _player.velocity.z).normalized()
	var angle := rad_to_deg(absf(Vector2.RIGHT.angle_to(direction)))
	_release_inputs()
	await _frames(30)
	return angle


func _check_input_buffer() -> void:
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P03)
	await _place(FLAT_TRACK)
	Input.action_press(&"sprint")
	Input.action_press(&"move_right")
	await _until_speed(4.5)
	Input.action_press(&"crouch")
	await _frames(10)
	_expect(_player.get_posture() != FpsController.Posture.SLIDING,
		"Without memory a crouch below 5.5 m/s does not slide")
	_release_inputs()
	await _frames(30)

	_panel.apply_slide_preset(MovementProfiles.SLIDE_P031)
	await _place(FLAT_TRACK)
	Input.action_press(&"sprint")
	Input.action_press(&"move_right")
	await _until_speed(4.5)
	Input.action_press(&"crouch")
	await _frames(4)
	_expect(_player.get_posture() == FpsController.Posture.SLIDING,
		"A remembered crouch slides once the variant threshold is reached")
	_release_inputs()
	await _frames(40)

	await _place(FLAT_TRACK)
	Input.action_press(&"sprint")
	Input.action_press(&"move_right")
	await _frames(2)
	Input.action_press(&"crouch")
	await _frames(20)
	_expect(_player.get_posture() != FpsController.Posture.SLIDING
		and _player.get_node("Capsule").shape.height < 1.5,
		"The crouch memory expires and falls back to a crouch")
	_release_inputs()
	await _frames(30)
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P03)


func _check_brief_crouch_tap() -> void:
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P031)
	await _place(FLAT_TRACK)
	Input.action_press(&"sprint")
	await _press(&"move_right", 36)
	_expect(_player.horizontal_speed >= _player.slide_min_speed,
		"Brief-tap check reaches sprint speed (%.2f m/s)" % _player.horizontal_speed)
	_tap_crouch()
	await _frames(4)
	_expect(_player.get_posture() == FpsController.Posture.SLIDING,
		"A crouch tap shorter than one tick starts a slide during a sprint")
	_release_inputs()
	await _frames(10)
	_expect(_player.get_posture() == FpsController.Posture.SLIDING,
		"The slide keeps running after every key is released")
	await _frames(130)
	_expect(_player.get_posture() != FpsController.Posture.SLIDING,
		"The autonomous slide ends on its own")
	_panel.apply_slide_preset(MovementProfiles.SLIDE_P03)


func _tap_crouch() -> void:
	var press := InputEventKey.new()
	press.keycode = KEY_C
	press.physical_keycode = KEY_C
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventKey.new()
	release.keycode = KEY_C
	release.physical_keycode = KEY_C
	release.pressed = false
	Input.parse_input_event(release)


func _check_movement_tilt() -> void:
	_camera.head_bob_intensity = 0.0
	_camera.stair_camera_smoothing = 0.0
	_camera.movement_tilt_degrees = 1.2
	await _place(OPEN_GROUND)
	Input.action_press(&"move_right")
	await _frames(40)
	var right_roll := _camera.rotation.z
	_release_inputs()
	await _frames(60)
	var settled := absf(_camera.rotation.z)
	await _place(OPEN_GROUND)
	Input.action_press(&"move_left")
	await _frames(40)
	var left_roll := _camera.rotation.z
	_release_inputs()
	_expect(right_roll < -0.004 and right_roll > -0.05,
		"Strafing right tilts the camera (%.4f rad)" % right_roll)
	_expect(left_roll > 0.004 and left_roll < 0.05,
		"Strafing left tilts the other way (%.4f rad)" % left_roll)
	_expect(settled < 0.0005, "The tilt returns to neutral when stopping")
	_camera.movement_tilt_degrees = 0.0
	await _place(OPEN_GROUND)
	Input.action_press(&"move_right")
	await _frames(40)
	_expect(absf(_camera.rotation.z) < 0.0005, "Zero tilt intensity disables the effect")
	_release_inputs()
	_camera.movement_tilt_degrees = 1.2
	await _frames(60)


func _check_landing_dip() -> void:
	_camera.head_bob_intensity = 0.0
	_camera.stair_camera_smoothing = 0.0
	_camera.landing_dip = 0.03
	var dip := await _measure_landing()
	_camera.landing_dip = 0.0
	var neutral := await _measure_landing()
	_expect(dip < -0.005, "Landing dips the camera %.4f m" % dip)
	_expect(neutral > -0.001, "Zero landing intensity keeps the camera still")
	_camera.landing_dip = 0.03
	_camera.head_bob_intensity = 0.015
	_camera.stair_camera_smoothing = 0.5


func _measure_landing() -> float:
	await _place(OPEN_GROUND)
	Input.action_press(&"jump")
	await _frames(2)
	Input.action_release(&"jump")
	var lowest := 0.0
	for frame in range(120):
		await physics_frame
		lowest = minf(lowest, _camera.effects_offset.y)
	_release_inputs()
	await _frames(40)
	return lowest


func _check_slide_framing() -> void:
	_camera.base_fov = 75.0
	_camera.sprint_fov = 82.0
	_camera.slide_camera_drop = 0.10
	_camera.slide_fov_boost = 4.0
	var frames_to_eighty := 0
	await _place(FLAT_TRACK)
	Input.action_press(&"sprint")
	await _press(&"move_right", 36)
	Input.action_press(&"crouch")
	for frame in range(30):
		await physics_frame
		if frames_to_eighty == 0 and absf(_camera.effects_offset.y) >= 0.08:
			frames_to_eighty = frame + 1
	var drop := absf(_camera.effects_offset.y)
	var boosted_fov := _camera.fov
	Input.action_release(&"crouch")
	Input.action_release(&"move_right")
	_expect(drop > 0.06, "Sliding drops the camera %.3f m" % drop)
	_expect(boosted_fov > 77.0, "Sliding widens the field of view to %.1f°" % boosted_fov)
	_expect(frames_to_eighty >= 4 and frames_to_eighty <= 20,
		"The slide framing blends in over %d frames" % frames_to_eighty)
	while _player.get_posture() == FpsController.Posture.SLIDING:
		await physics_frame
	await _frames(60)
	_expect(absf(_camera.effects_offset.y) < 0.005 and absf(_camera.fov - 75.0) < 0.6,
		"The slide framing returns to rest")
	_camera.slide_camera_drop = 0.0
	_camera.slide_fov_boost = 0.0
	await _place(FLAT_TRACK)
	Input.action_press(&"sprint")
	await _press(&"move_right", 36)
	Input.action_press(&"crouch")
	await _frames(30)
	_expect(absf(_camera.effects_offset.y) < 0.005 and absf(_camera.fov - 75.0) < 0.6,
		"Zero slide framing leaves the camera unchanged")
	_release_inputs()
	await _frames(40)
	_camera.slide_camera_drop = 0.10
	_camera.slide_fov_boost = 4.0


func _check_persistence() -> void:
	_panel.set_parameter(&"slide_input_buffer", 0.2)
	_panel.set_parameter(&"movement_tilt_degrees", 2.5)
	var values := _panel.current_values()
	_expect(values.has(&"slide_input_buffer") and values.has(&"movement_tilt_degrees"),
		"Current values include the new settings")
	var store := MovementSettingsStore.new(SETTINGS_PATH)
	store.clear()
	_expect(store.save_settings(values, {&"slide_input_buffer": 0.1}, &"custom") == OK,
		"New settings save through the existing store")
	var json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	_expect(int(json.get("version", 0)) == 2, "The file format version is unchanged")
	var restored := PANEL_SCENE.instantiate() as FpsSettingsPanel
	restored.player = _player
	root.add_child(restored)
	await _frames(2)
	_expect(is_equal_approx(restored.get_parameter(&"slide_input_buffer"), 0.2)
		and is_equal_approx(restored.get_parameter(&"movement_tilt_degrees"), 2.5),
		"A new session restores the new settings")
	_expect(restored.has_custom_profile(), "The custom profile survives the new settings")
	restored.free()

	var legacy := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	legacy.store_string('{"version":1,"values":{"walk_speed":4.8},"custom":{},"last_profile":"hybrid"}')
	legacy.close()
	var old_panel := PANEL_SCENE.instantiate() as FpsSettingsPanel
	old_panel.player = _player
	root.add_child(old_panel)
	await _frames(2)
	_expect(is_equal_approx(_player.walk_speed, 4.8),
		"A version 1 profile still loads after the P0.3.1 additions")
	old_panel.free()
	_player.walk_speed = 4.5
	_player.slide_input_buffer = 0.0
	_camera.movement_tilt_degrees = 1.2


func _row(key: StringName) -> HBoxContainer:
	var index := _panel.parameter_keys().find(key)
	if index < 0:
		return null
	return _rows().get_child(index) as HBoxContainer


func _rows() -> VBoxContainer:
	return _panel.get_node("Panel/Margin/Layout/Parameters/Rows") as VBoxContainer


func _until_speed(target: float) -> void:
	for frame in range(90):
		if _player.horizontal_speed >= target:
			return
		await physics_frame


func _place(position: Vector3) -> void:
	_release_inputs()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	await _frames(15)


func _press(action: StringName, frames: int) -> void:
	Input.action_press(action)
	await _frames(frames)


func _release_inputs() -> void:
	for action: StringName in [&"move_forward", &"move_backward", &"move_left", &"move_right",
			&"sprint", &"jump", &"crouch", &"toggle_prone"]:
		Input.action_release(action)


func _frames(count: int) -> void:
	for frame in range(count):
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
	printerr("FAIL: P0.3.1 suite timed out")
	quit(1)
