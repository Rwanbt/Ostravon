extends SceneTree

const SETTINGS_PATH: String = "user://__ground_control_test.json"
const ENTRY := Vector3(-46.0, 0.05, 41.0)
const STOP_SPEED: float = 0.05

var _player: FpsController
var _panel: FpsSettingsPanel
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func(): quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	var store := MovementSettingsStore.new()
	store.clear()
	if change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_panel = current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	var local := _player.get_node("LocalInput") as LocalFpsInput
	local.set_suspended(true)

	await _check_slide_braking()
	await _check_upright_control(false)
	await _check_upright_control(true)
	_check_settings(store)
	store.clear()
	print("Ground control: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_slide_braking() -> void:
	await _start_slide()
	var passive := await _stop_forward(Vector2.ZERO, true)
	await _start_slide()
	var full := await _stop_forward(Vector2.LEFT, true)
	print("Slide stop, coast %.3f m / %d ticks, counter-input %.3f m / %d ticks" % [
		passive.distance, passive.ticks, full.distance, full.ticks])
	_expect(absf(passive.entry - full.entry) < 0.01 and full.distance < passive.distance * 0.45,
		"Counter-input shortens stopping distance from equal entry speed")
	_expect(full.ticks < 30 and _player.get_posture() == FpsController.Posture.UPRIGHT,
		"Active braking ends the slide ahead of its timeout")
	_expect(passive.monotonic and full.monotonic and absf(full.lateral) < 0.015,
		"Flat slide loses speed without turning or reversing inside the slide")
	var orientation := _player.global_basis
	await _frames(8)
	_expect(_player.velocity.x < -1.5 and _player.global_basis.is_equal_approx(orientation),
		"Locomotion resumes promptly in the requested direction without rotating the actor")

	await _start_slide()
	var half_analog := await _slide_brake_sample(Vector2.LEFT * 0.5)
	await _start_slide()
	var diagonal := await _slide_brake_sample(Vector2(-0.5, sqrt(0.75)))
	await _start_slide()
	var strong := await _slide_brake_sample(Vector2.LEFT)
	_expect(absf(half_analog.x - diagonal.x) < 0.08 and absf(diagonal.y) < 0.015
		and strong.x > half_analog.x + 0.65,
		"Analog and diagonal brakes follow the opposing component (%.2f, %.2f and %.2f m/s)" %
		[half_analog.x, diagonal.x, strong.x])

	await _start_slide()
	_player.slide_active_brake = 0.0
	var disabled := await _stop_forward(Vector2.LEFT, true)
	_player.slide_active_brake = 15.0
	_expect(absf(disabled.exit_distance - passive.exit_distance) < 0.005
		and disabled.exit_ticks == passive.exit_ticks,
		"Zero slide brake matches the coast until slide exit (%.3f m, %d ticks)" %
		[disabled.exit_distance, disabled.exit_ticks])


func _slide_brake_sample(input: Vector2) -> Vector2:
	var speed := _player.horizontal_speed
	var z := _player.global_position.z
	_player.set_move_intent(input, true, false)
	await _frames(6)
	return Vector2(speed - _player.horizontal_speed, _player.global_position.z - z)


func _check_upright_control(sprint: bool) -> void:
	var label := "Sprint" if sprint else "Walk"
	await _approach(sprint)
	var passive := await _stop_forward(Vector2.ZERO, sprint)
	await _approach(sprint)
	var counter := await _stop_forward(Vector2.LEFT, sprint)
	print("%s stop, release %.3f m / %d ticks, counter-input %.3f m / %d ticks" % [
		label, passive.distance, passive.ticks, counter.distance, counter.ticks])
	_expect(absf(passive.entry - counter.entry) < 0.01
		and counter.distance < passive.distance * 0.75 and counter.ticks < passive.ticks,
		"%s stops sooner when counter-steering" % label)
	await _frames(8)
	_expect(_player.velocity.x < -1.5, "%s reverses promptly after the stop" % label)
	await _approach(sprint)
	var entry := _player.horizontal_speed
	_player.set_move_intent(Vector2.DOWN, sprint, false)
	await _frames(18)
	var redirected := _player.get_real_velocity()
	_expect(redirected.z > 3.7 and redirected.x < entry * 0.55 and _player.horizontal_speed <= entry + 0.04,
		"%s turns 90° without a boost (%.2f → %.2f m/s, %.2f m/s along the new axis)" %
		[label, entry, _player.horizontal_speed, redirected.z])


func _stop_forward(input: Vector2, sprint: bool) -> Dictionary:
	var origin := _player.global_position
	var entry := _player.horizontal_speed
	var previous := entry
	var monotonic := true
	var exit_distance := INF
	var exit_ticks := 0
	_player.set_move_intent(input, sprint, false)
	for tick in range(1, 150):
		await physics_frame
		var forward := _player.get_real_velocity().x
		monotonic = monotonic and forward <= previous + 0.01
		if exit_ticks == 0 and _player.get_posture() != FpsController.Posture.SLIDING:
			exit_ticks = tick
			exit_distance = _player.global_position.x - origin.x
		if forward <= STOP_SPEED:
			return {"distance": _player.global_position.x - origin.x, "ticks": tick,
				"lateral": _player.global_position.z - origin.z, "entry": entry, "monotonic": monotonic,
				"exit_distance": exit_distance, "exit_ticks": exit_ticks}
		previous = forward
	return {"distance": INF, "ticks": 150, "lateral": INF, "entry": entry, "monotonic": false,
		"exit_distance": exit_distance, "exit_ticks": exit_ticks}


func _start_slide() -> void:
	await _approach(true)
	_player.set_move_intent(Vector2.RIGHT, true, true)
	await _frames(2)


func _approach(sprint: bool) -> void:
	_player.set_move_intent(Vector2.ZERO, false, false)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, ENTRY))
	await _frames(15)
	_player.set_move_intent(Vector2.RIGHT, sprint, false)
	await _frames(38)


func _check_settings(store: MovementSettingsStore) -> void:
	_panel.set_parameter(&"ground_active_brake", 13.5)
	_panel.set_parameter(&"slide_active_brake", 150.0)
	_expect(is_equal_approx(_player.ground_active_brake, 13.5)
		and is_equal_approx(_player.slide_active_brake, 40.0), "F1 updates and bounds both braking settings")
	_panel.save_custom_profile()
	var saved: Dictionary = store.load_settings().get("values", {})
	_expect(is_equal_approx(saved.get(&"ground_active_brake", 0.0), 13.5)
		and is_equal_approx(saved.get(&"slide_active_brake", 0.0), 40.0), "Both brake settings survive a save/read cycle")


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)

