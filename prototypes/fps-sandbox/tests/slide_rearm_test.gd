extends SceneTree

const SETTINGS_PATH: String = "user://__slide_rearm_test.json"

var _player: FpsController
var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20.0).timeout.connect(func(): quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	var store := MovementSettingsStore.new()
	store.clear()
	var scene: String = "res://labs/movement_lab/movement_lab.tscn"
	if change_scene_to_file(scene) != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	# The re-arm contract is about the slide timer, not the endurance policy: this
	# suite chains three slides inside one sprint, which the budget rightly refuses.
	_player.stamina_enabled = false
	_player.slide_duration = 0.45
	_player.slide_input_buffer = 0.15
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-46.0, 0.05, 41.0)))
	await _frames(15)

	Input.action_press(&"sprint")
	Input.action_press(&"move_right")
	await _frames(35)
	Input.action_press(&"crouch")
	await _frames(2)
	_expect(_sliding(), "The initial crouch press starts a slide")
	await _frames(60)
	_expect(not _sliding() and _player.get_movement_state() == FpsController.State.CROUCHED,
		"Holding C through the exit leaves the player crouched instead of chaining")
	Input.action_release(&"crouch")
	await _frames(54)
	_expect(Input.is_action_pressed(&"sprint") and _player.horizontal_speed >= _player.slide_min_speed,
		"Releasing C restores upright sprint without releasing Shift")
	var entry := _player.horizontal_speed
	_tap_crouch()
	await _frames(2)
	_expect(_sliding(), "A sub-tick C tap starts a second slide during the same sprint")
	_expect(_player.horizontal_speed <= entry + 0.05,
		"Entering a repeated slide cannot add speed (%.2f to %.2f m/s)" %
		[entry, _player.horizontal_speed])

	# This tap is inside the previous slide; it cannot start another at recovery.
	await _frames(18)
	var before_cancel := _player.horizontal_speed
	_tap_crouch()
	await _frames(2)
	var visual := _player.get_node("CharacterVisual") as CharacterVisual
	_expect(not _sliding(), "A second sub-tick C press cancels within two physics ticks")
	_expect(visual.get_requested_clip() == CharacterVisual.SLIDE_EXIT,
		"The physical cancel requests Slide_Exit without suspending movement")
	_expect(_player.horizontal_speed <= before_cancel + 0.38,
		"Cancel preserves momentum at the edge (%.2f to %.2f m/s)" %
		[before_cancel, _player.horizontal_speed])
	await _frames(55)
	_expect(not _sliding() and Input.is_action_pressed(&"sprint"),
		"A tap during the previous slide does not queue another at recovery")
	var second_entry := _player.horizontal_speed
	_tap_crouch()
	await _frames(2)
	_expect(_sliding() and _player.horizontal_speed <= second_entry + 0.05,
		"A third deliberate press works without releasing Sprint or boosting speed")
	Input.action_release(&"move_right")
	Input.action_release(&"sprint")
	await _frames(5)
	_expect(_sliding(), "Releasing Shift and C does not cancel the slide")
	await _frames(45)
	_expect(not _sliding(), "The final slide ends with no held inputs")

	await _check_ceiling_cancel()
	store.clear()
	print("Slide rearm: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_ceiling_cancel() -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-46.0, 0.05, 41.0)))
	_player.slide_duration = 1.5
	await _frames(18)
	Input.action_press(&"sprint")
	Input.action_press(&"move_right")
	await _frames(40)
	_tap_crouch()
	await _frames(14)
	var ceiling := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.0, 0.35, 2.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	ceiling.add_child(collision)
	ceiling.position = _player.global_position + Vector3(1.0, 1.42, 0.0)
	current_scene.add_child(ceiling)
	await _frames(2)
	_expect(_sliding(), "Releasing C while sprinting leaves the slide active")
	Input.action_press(&"crouch")
	await _frames(3)
	_expect(_player.get_movement_state() == FpsController.State.CROUCHED,
		"Cancel keeps the capsule crouched under the ceiling")
	var restarted := false
	for frame in range(125):
		await physics_frame
		restarted = restarted or _sliding()
	_expect(not restarted and _player.get_movement_state() == FpsController.State.SPRINTING,
		"Held cancel never restarts the slide, and clearance restores sprint")
	Input.action_release(&"crouch")
	Input.action_release(&"move_right")
	Input.action_release(&"sprint")
	ceiling.queue_free()


func _tap_crouch() -> void:
	var press := InputEventKey.new()
	press.keycode = KEY_C
	press.physical_keycode = KEY_C
	press.pressed = true
	Input.parse_input_event(press)
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)


func _sliding() -> bool:
	return _player.get_posture() == FpsController.Posture.SLIDING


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