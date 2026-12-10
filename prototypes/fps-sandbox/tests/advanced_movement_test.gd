extends SceneTree

const SETTINGS_PATH: String = "user://__advanced_movement_test.json"
const PANEL_SCENE: PackedScene = preload("res://ui/fps_settings_panel.tscn")
const PHYSICS_HZ: float = 60.0
## Open ground of the movement lab, clear of every ceiling and wall.
const PRONE_SPOT := Vector3(2.0, 0.05, 46.0)
const PROFILE_IDS: Array[StringName] = [
	MovementProfiles.ORIGINAL, MovementProfiles.DYNAMIC,
	MovementProfiles.REALISTIC, MovementProfiles.HYBRID,
]

var _player: FpsController
var _panel: FpsSettingsPanel
var _failures: int = 0
var _checks: int = 0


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
	_panel = current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	await _frames(15)

	await _check_flat_slide()
	await _check_slide_stop_and_rearm()
	await _check_slide_under_ceiling()
	await _check_steering()
	await _check_slopes()
	await _check_prone_transition()
	await _check_prone_tunnel()
	_check_persistence(store)

	store.clear()
	print("Advanced movement: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_flat_slide() -> void:
	await _place(Vector3(-44.0, 0.05, 41.0))
	Input.action_press(&"sprint")
	await _press(&"move_right", 10)
	Input.action_press(&"crouch")
	await _frames(3)
	_expect(_player.get_posture() != FpsController.Posture.SLIDING,
		"Holding sprint below the minimum speed does not trigger a slide")
	_release_inputs()

	await _place(Vector3(-44.0, 0.05, 41.0))
	var approach := await _sprint_right()
	Input.action_press(&"crouch")
	await _frames(2)
	var initial_speed := _player.horizontal_speed
	_expect(_player.get_posture() == FpsController.Posture.SLIDING,
		"Crouch while sprinting starts the slide")
	_expect(initial_speed <= approach + 0.03 and initial_speed > approach - 0.20,
		"Slide preserves momentum without a boost (%.2f -> %.2f m/s)" %
		[approach, initial_speed])

	Input.action_release(&"move_right")
	Input.action_release(&"crouch")
	await _frames(30)
	var friction := (initial_speed - _player.horizontal_speed) * PHYSICS_HZ / 30.0
	_expect(absf(friction - 4.0) < 0.15, "Flat track friction is %.2f m/s²" % friction)
	_expect(_collision().shape.height < 1.12, "Slide uses the lower capsule")
	var frames := 32
	while frames < 96 and _player.get_posture() == FpsController.Posture.SLIDING:
		await physics_frame
		frames += 1
	_expect(absf(float(frames) / PHYSICS_HZ - 1.5) <= 0.035,
		"Slide lasts %.3f s before returning upright" % (frames / PHYSICS_HZ))
	await _frames(20)
	_expect(_collision().shape.height > 1.79, "Released crouch allows standing in the open")
	_release_inputs()


func _check_slide_stop_and_rearm() -> void:
	await _place(Vector3(-28.5, 0.05, 45.0))
	await _sprint_right()
	Input.action_press(&"crouch")
	await _frames(2)
	_expect(_player.get_posture() == FpsController.Posture.SLIDING, "Slide starts in the wall lane")
	await _frames(68)
	_expect(_player.get_posture() != FpsController.Posture.SLIDING and _player.horizontal_speed < 0.1
		and _player.global_position.x < -19.2, "Slide stops against the wall before its timer")
	_release_inputs()

	_player.slide_duration = 0.45
	_player.slide_friction = 0.0
	await _place(Vector3(-46.0, 0.05, 41.0))
	await _sprint_right()
	Input.action_press(&"crouch")
	await _frames(3)
	Input.action_release(&"crouch")
	await _frames(55)
	_expect(_player.horizontal_speed >= _player.slide_min_speed,
		"Repeat-slide check reaches sprint speed again")
	Input.action_press(&"crouch")
	await _frames(3)
	_expect(_player.get_posture() == FpsController.Posture.SLIDING
		and _player.horizontal_speed <= _player.sprint_speed + 0.03,
		"Fresh crouch during the same sprint gives a new slide without a speed boost")
	_release_inputs()
	await _frames(45)
	await _sprint_right()
	Input.action_press(&"crouch")
	await _frames(3)
	_expect(_player.get_posture() == FpsController.Posture.SLIDING,
		"Slowing down and starting a new sprint rearms the slide")
	_release_inputs()
	_player.slide_duration = 1.5
	_player.slide_friction = 4.0


func _check_slide_under_ceiling() -> void:
	await _place(Vector3(28.25, 0.05, 42.5))
	Input.action_press(&"sprint")
	await _press(&"move_forward", 36)
	Input.action_press(&"crouch")
	await _frames(2)
	Input.action_release(&"crouch")
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	await _frames(100)
	_expect(_player.global_position.z > 28.0 and _player.global_position.z < 34.0
		and _player.get_movement_state() == FpsController.State.CROUCHED,
		"Slide ends crouched under the low ceiling with crouch released")


func _check_steering() -> void:
	await _place(Vector3(-44.0, 0.05, 41.0))
	await _sprint_right()
	Input.action_press(&"crouch")
	await _frames(2)
	Input.action_release(&"move_right")
	Input.action_press(&"move_forward")
	await _frames(20)
	var direction := Vector2(_player.velocity.x, _player.velocity.z).normalized()
	var angle := rad_to_deg(absf(Vector2.RIGHT.angle_to(direction)))
	_expect(angle > 4.0 and angle < 13.5, "Slide steering turns %.1f° in 20 ticks" % angle)
	_release_inputs()


func _check_slopes() -> void:
	var downhill := await _slope_deceleration(true, 1.0)
	var uphill := await _slope_deceleration(false, 1.0)
	var neutral := await _slope_deceleration(true, 0.0)
	_expect(downhill < neutral - 1.0 and uphill > neutral + 1.0,
		"Slope friction differs: down %.2f, up %.2f, neutral %.2f m/s²" %
		[downhill, uphill, neutral])
	_player.slide_slope_influence = 1.0


func _slope_deceleration(downhill: bool, influence: float) -> float:
	_player.slide_slope_influence = influence
	var height := 4.0 - 4.0 / 18.0 * 3.0 if downhill else 4.0 / 18.0 * 3.0
	var lane := -47.25 if downhill else -43.25
	await _place(Vector3(-41.0, height + 0.08, lane))
	await _sprint_right()
	Input.action_press(&"crouch")
	await _frames(6)
	var start := _player.velocity.x
	var sliding := _player.get_posture() == FpsController.Posture.SLIDING
	await _frames(18)
	_expect(sliding and _player.get_posture() == FpsController.Posture.SLIDING,
		"Slide stays grounded on test slope (downhill=%s, influence=%.1f)" % [downhill, influence])
	var result := (start - _player.velocity.x) * PHYSICS_HZ / 18.0
	_release_inputs()
	return result


func _check_prone_transition() -> void:
	var using_ctrl := false
	for event in InputMap.action_get_events(&"toggle_prone"):
		if event is InputEventKey and event.physical_keycode == KEY_CTRL:
			using_ctrl = true
	_expect(using_ctrl, "Prone action defaults to Ctrl")
	await _place(PRONE_SPOT)
	var camera_y := _player.first_person_camera.global_position.y
	await _toggle_prone()
	_expect(_player.get_posture() == FpsController.Posture.LOWERING,
		"Prone toggle starts a distinct lowering state")
	await _frames(10)
	_expect(_player.get_posture() == FpsController.Posture.LOWERING
		and _player.first_person_camera.global_position.y < camera_y - 0.2,
		"Camera lowers progressively during transition")
	var time := await _until_posture(FpsController.Posture.PRONE, 12)
	_expect(absf(time - 0.45) <= 0.035, "Prone lower transition takes %.3f s" % time)
	var capsule := _collision().shape as CapsuleShape3D
	_expect(absf(capsule.radius * 2.0 - 0.45) < 0.01 and absf(capsule.height - 1.65) < 0.01
		and absf(_collision().basis.y.dot(Vector3.BACK)) > 0.99,
		"Prone capsule is horizontal, 0.45 m high and 1.65 m long")

	# Crawling stays grounded and slow, without turning into a sprint.
	Input.action_press(&"move_right")
	var start := _player.global_position
	await _frames(35)
	_expect(_player.is_on_floor() and absf(_player.global_position.y - start.y) < 0.03,
		"Prone stays on the floor")
	_expect(_player.global_position.x > start.x + 0.4
		and absf(_player.horizontal_speed - 1.2) < 0.07, "Sideways crawl cannot sprint")
	Input.action_release(&"move_right")
	await _frames(8)
	await _press(&"move_backward", 18)
	Input.action_release(&"move_backward")
	_expect(_player.global_position.z > start.z + 0.2, "Prone can crawl backwards")
	await _frames(8)

	# Any of the three standing inputs leaves the stance, not just the prone key.
	await _enter_prone()
	var floor_y := _player.global_position.y
	Input.action_press(&"jump")
	await _frames(3)
	_expect(_player.get_posture() == FpsController.Posture.RISING,
		"Jump starts the rise out of the prone stance")
	_expect(_player.is_on_floor() and absf(_player.global_position.y - floor_y) < 0.03,
		"Leaving prone with jump keeps the player grounded")
	Input.action_release(&"jump")
	await _until_posture(FpsController.Posture.UPRIGHT, 2)

	await _enter_prone()
	Input.action_press(&"sprint")
	await _frames(3)
	_expect(_player.get_posture() == FpsController.Posture.RISING,
		"A fresh sprint press starts the rise out of the prone stance")
	Input.action_release(&"sprint")
	await _until_posture(FpsController.Posture.UPRIGHT, 2)

	# A sprint already held when lying down is not a new order to stand up, so a
	# sprint dive stays prone until the key is pressed again.
	await _place(PRONE_SPOT)
	Input.action_press(&"sprint")
	await _frames(4)
	await _toggle_prone()
	await _until_posture(FpsController.Posture.PRONE, 2)
	await _frames(24)
	_expect(_player.get_posture() == FpsController.Posture.PRONE,
		"A sprint held before lying down does not stand the player up")
	Input.action_release(&"sprint")
	await _frames(4)

	await _enter_prone()
	Input.action_press(&"crouch")
	await _frames(3)
	_expect(_player.get_posture() == FpsController.Posture.RISING,
		"A crouch press starts the rise out of the prone stance")
	await _until_posture(FpsController.Posture.UPRIGHT, 2)
	await _frames(3)
	_expect(_player.get_movement_state() == FpsController.State.CROUCHED,
		"A held crouch leaves the player crouched instead of standing")
	Input.action_release(&"crouch")
	await _frames(24)
	_expect(_player.get_movement_state() != FpsController.State.CROUCHED,
		"Releasing crouch returns the player to the upright stance")

	await _enter_prone()
	await _toggle_prone()
	_expect(_player.get_posture() == FpsController.Posture.RISING, "Exit uses a distinct rising state")
	time = await _until_posture(FpsController.Posture.UPRIGHT, 2)
	_expect(absf(time - 0.65) <= 0.035 and capsule.height > 1.79,
		"Prone rise takes %.3f s and restores the upright capsule" % time)


func _check_prone_tunnel() -> void:
	await _place(Vector3(-19.80, 0.05, 45.0))
	_player.apply_look(-PI / 2.0, 0.0)
	await _toggle_prone()
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"Low pose is rejected when its body length would intersect a wall")

	await _place(Vector3(6.0, 0.05, 46.0))
	Input.action_press(&"crouch")
	await _frames(20)
	await _press(&"move_forward", 65)
	_expect(_player.global_position.z > 44.1, "Crouched capsule cannot enter the 0.58 m tunnel")
	_release_inputs()
	await _place(Vector3(6.0, 0.05, 46.0))
	await _toggle_prone()
	await _until_posture(FpsController.Posture.PRONE, 2)
	await _press(&"move_forward", 190)
	Input.action_release(&"move_forward")
	_expect(_player.global_position.z < 43.0 and _player.global_position.z > 38.0,
		"Prone capsule crawls inside the 0.58 m tunnel")
	await _toggle_prone()
	await _frames(45)
	_expect(_player.get_posture() == FpsController.Posture.PRONE,
		"Ceiling prevents both standing and rising to crouch")
	_player.apply_look(PI / 2.0, 0.0)
	await _frames(3)
	var turn := rad_to_deg(absf(_player.rotation.y))
	_expect(turn < 40.0, "Tunnel wall limits capsule yaw to %.1f°" % turn)
	_player.apply_look(-_player.rotation.y, 0.0)
	await _frames(3)
	await _press(&"move_forward", 290)
	_release_inputs()
	_expect(_player.global_position.z < 37.0, "Prone capsule clears the end of the tunnel")
	await _toggle_prone()
	await _until_posture(FpsController.Posture.UPRIGHT, 2)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT, "Player can rise after exiting")


func _check_persistence(store: MovementSettingsStore) -> void:
	var legacy := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if not _expect(legacy != null, "Isolated settings fixture is writable"):
		return
	legacy.store_string('{"version":1,"values":{"walk_speed":4.8},"custom":{"walk_speed":4.1},"last_profile":"hybrid"}')
	legacy.close()
	var restored := PANEL_SCENE.instantiate() as FpsSettingsPanel
	restored.player = _player
	root.add_child(restored)
	_expect(is_equal_approx(_player.walk_speed, 4.8) and restored.has_custom_profile(),
		"Format 1 restores the old values and custom profile")
	_expect(is_equal_approx(restored.get_parameter(&"slide_min_speed"), 5.5)
		and is_equal_approx(restored.get_parameter(&"prone_speed"), 1.2),
		"Missing advanced settings keep scene defaults")
	restored.load_custom_profile()
	_expect(is_equal_approx(_player.walk_speed, 4.1), "Legacy custom profile still applies")
	restored.set_parameter(&"slide_friction", 5.2)
	restored.set_parameter(&"prone_speed", 1.7)
	restored.save_custom_profile()
	var loaded := store.load_settings()
	_expect(is_equal_approx(float(loaded.get("values", {}).get(&"prone_speed", 0.0)), 1.7)
		and is_equal_approx(float(loaded.get("custom", {}).get(&"slide_friction", 0.0)), 5.2),
		"Format 2 persists current and custom advanced settings")
	var json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	_expect(int(json.get("version", 0)) == 2, "Saving writes version 2")
	for profile in PROFILE_IDS:
		restored.apply_profile(profile)
		var matches := true
		var expected := MovementProfiles.values(profile)
		for key: StringName in expected:
			matches = matches and is_equal_approx(restored.get_parameter(key), expected[key])
		_expect(matches and is_equal_approx(_player.slide_friction, 5.2),
			"%s retains all preset values and advanced tuning" % MovementProfiles.display_name(profile))
	restored.set_parameter(&"slide_friction", 8.0)
	restored.load_custom_profile()
	_expect(is_equal_approx(_player.slide_friction, 5.2) and is_equal_approx(_player.prone_speed, 1.7),
		"Loading the custom profile restores both advanced settings")
	restored.free()


func _place(position: Vector3) -> void:
	_release_inputs()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	await _frames(15)


func _sprint_right() -> float:
	Input.action_press(&"sprint")
	await _press(&"move_right", 36)
	return _player.horizontal_speed


func _press(action: StringName, frames: int) -> void:
	Input.action_press(action)
	await _frames(frames)


func _toggle_prone() -> void:
	Input.action_press(&"toggle_prone")
	await _frames(2)
	Input.action_release(&"toggle_prone")


## Resets to a known upright stance on open ground, then lies down.
func _enter_prone() -> void:
	await _place(PRONE_SPOT)
	await _toggle_prone()
	await _until_posture(FpsController.Posture.PRONE, 2)


func _until_posture(wanted: FpsController.Posture, elapsed_frames: int) -> float:
	while _player.get_posture() != wanted and elapsed_frames < 125:
		await physics_frame
		elapsed_frames += 1
	return elapsed_frames / PHYSICS_HZ


func _collision() -> CollisionShape3D:
	return _player.get_node("Capsule") as CollisionShape3D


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
	printerr("FAIL: Advanced movement suite timed out")
	quit(1)
