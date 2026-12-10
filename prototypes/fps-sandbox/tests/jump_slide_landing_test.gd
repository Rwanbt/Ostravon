extends SceneTree

## Regression for the movement feel: a slide must not eat the jump, a slide jump
## must keep its momentum, and a landing at running speed must resume the run
## instead of playing a standing slide.

const SETTINGS_PATH: String = "user://__jump_slide_landing_test.json"
const SPAWN := Vector3(-46.0, 0.05, 41.0)

var _player: FpsController
var _visual: CharacterVisual
var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0).timeout.connect(func():
		printerr("jump_slide_landing_test timed out.")
		quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	var store := MovementSettingsStore.new()
	store.clear()
	if change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_visual = _player.get_node("CharacterVisual") as CharacterVisual
	await _frames(15)

	_expect(_player.slide_jump_enabled, "Jumping out of a slide is enabled by default")
	await _check_jump_gravity()
	await _check_jump_leaves_a_slide()
	await _check_slide_jump_keeps_momentum()
	await _check_slide_jump_speed_cap()
	await _check_run_landing_resumes_the_run()
	store.clear()
	print("Jump/slide/landing: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _measure_jump() -> Vector2:
	await _reset()
	var origin := _player.global_position.y
	var apex := origin
	_player.request_jump()
	var ticks := 0
	for frame in 150:
		await physics_frame
		ticks += 1
		apex = maxf(apex, _player.global_position.y)
		if frame > 2 and _player.is_on_floor():
			break
	return Vector2(ticks / 60.0, apex - origin)


func _check_jump_gravity() -> void:
	var ascent := _player.jump_ascent_gravity
	var descent := _player.jump_descent_gravity
	_player.jump_ascent_gravity = 1.0
	_player.jump_descent_gravity = 1.0
	var reference := await _measure_jump()
	_player.jump_ascent_gravity = ascent
	_player.jump_descent_gravity = descent
	var tuned := await _measure_jump()
	_expect(tuned.x < reference.x * 0.9 and tuned.x > 0.55,
		"Measured jump airtime %.3f -> %.3f s" % [reference.x, tuned.x])
	_expect(tuned.y > reference.y * 0.8 and tuned.y <= reference.y,
		"Jump retains useful height %.3f -> %.3f m" % [reference.y, tuned.y])


## The reported bug: pressing jump while sliding did nothing until the slide ended.
func _check_jump_leaves_a_slide() -> void:
	await _reset_and_slide()
	_expect(_sliding(), "The player is sliding before the jump is requested")
	var before := _player.horizontal_speed
	_player.request_jump()
	await _frames(2)
	_expect(not _sliding(), "A jump request interrupts the slide on the next tick")
	_expect(not _player.is_on_floor(), "The jump takes the player off the floor while sliding")
	_expect(_player.horizontal_speed >= before - 0.5,
		"The slide jump keeps its momentum (%.2f -> %.2f m/s)" % [before, _player.horizontal_speed])


## Taking off must start from the slide speed, not from a standing walk target.
func _check_slide_jump_keeps_momentum() -> void:
	await _reset_and_slide()
	var slide_speed := _player.horizontal_speed
	_player.request_jump()
	var travelled := 0.0
	var origin := _player.global_position
	for frame in range(30):
		await physics_frame
		travelled = Vector2(_player.global_position.x - origin.x,
			_player.global_position.z - origin.z).length()
	_expect(slide_speed >= _player.slide_min_speed,
		"The slide already exceeds the slide threshold (%.2f m/s)" % slide_speed)
	_expect(travelled > slide_speed * 0.30,
		"The airborne slide jump keeps travelling (%.2f m in 0.5 s)" % travelled)


## The reference caps the horizontal speed on the way out of a slide, so the
## jump never turns a slide into an unbounded speed boost.
func _check_slide_jump_speed_cap() -> void:
	await _reset_and_slide()
	var cap := _player.slide_jump_speed_cap
	_player.request_jump()
	await _frames(2)
	_expect(_player.horizontal_speed <= cap + 0.05,
		"The slide jump is capped at %.2f m/s (got %.2f)" % [cap, _player.horizontal_speed])


## Running off a ledge and landing must go back to running, with the landing
## clip, not into a standing slide rebound.
func _check_run_landing_resumes_the_run() -> void:
	await _reset()
	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	await _frames(40)
	var speed_before := _player.horizontal_speed
	_player.request_jump()
	await _frames(3)
	_expect(not _player.is_on_floor(), "The run jump leaves the floor")
	var clips: Array[StringName] = []
	var on_landing := &""
	while clips.size() < 200:
		await _first_physics_tick()
		if _player.is_on_floor():
			# Sampled before the presentation runs, so this is the touchdown tick.
			on_landing = _visual.get_requested_clip()
			break
		clips.append(_visual.get_requested_clip())
	_expect(on_landing != CharacterVisual.SLIDE_EXIT,
		"A run landing does not play the slide exit (got %s)" % on_landing)
	_expect(on_landing == CharacterVisual.LAND or on_landing == CharacterVisual.LAND_SOFT
			or on_landing == CharacterVisual.NINJA_LAND,
		"A run landing plays a landing clip (got %s)" % on_landing)
	await _frames(30)
	_expect(_player.get_movement_state() == FpsController.State.SPRINTING,
		"Running resumes after the landing (state %s)" % _player.get_movement_state())
	_expect(_player.horizontal_speed >= speed_before * 0.6,
		"The landing keeps most of the running speed (%.2f -> %.2f m/s)"
			% [speed_before, _player.horizontal_speed])
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(2)


func _reset_and_slide() -> void:
	await _reset()
	_player.slide_duration = 1.5
	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	await _frames(40)
	Input.action_press(&"crouch")
	await _frames(3)
	_expect(_sliding(), "Sprint then crouch starts a slide")
	Input.action_release(&"crouch")


func _reset() -> void:
	for action: StringName in [&"sprint", &"move_forward", &"move_right", &"crouch"]:
		Input.action_release(action)
	_player.respawn()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, SPAWN))
	await _frames(20)


func _sliding() -> bool:
	return _player.get_posture() == FpsController.Posture.SLIDING


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


## Resumes right after the physics step of the next tick, before the sibling
## presentation node has fed its own observation to the visual layer.
func _first_physics_tick() -> void:
	await physics_frame


func _expect(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)
