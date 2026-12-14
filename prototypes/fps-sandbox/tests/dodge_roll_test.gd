extends SceneTree

## Headless contract suite for the dodge roll: the four entry directions, frozen
## trajectory, recovery and cooldown, wall contact, the crouch/slide/air
## transitions (with gravity kept authoritative in the air), the dive launch of
## standing and slide entries against the low crouched roll, the stance refusals
## that remain and the hold edge-trigger. Drives the real FpsController through
## the Movement Lab.

const LAB_SCENE: String = "res://labs/movement_lab/movement_lab.tscn"
const PLAYER_SCENE: String = "res://player/fps_player.tscn"
const SETTINGS_PATH: String = "user://__dodge_roll_test.json"
const FLAT_SPAWN := Vector3(-30.0, 0.05, -25.0)
const DODGE_ACTION: StringName = &"dodge_roll"
## Movement actions that would otherwise stay pressed between scenarios.
const INPUT_ACTIONS: Array[StringName] = [&"dodge_roll", &"crouch", &"sprint", &"jump",
	&"move_forward", &"move_backward", &"move_left", &"move_right"]
## Cardinal entry directions: the roll must follow the actual pressed axis.
const DIRECTIONS: Array[Dictionary] = [
	{&"action": &"move_forward", &"direction": Vector3(0.0, 0.0, -1.0), &"name": "forward"},
	{&"action": &"move_backward", &"direction": Vector3(0.0, 0.0, 1.0), &"name": "backward"},
	{&"action": &"move_left", &"direction": Vector3(-1.0, 0.0, 0.0), &"name": "left"},
	{&"action": &"move_right", &"direction": Vector3(1.0, 0.0, 0.0), &"name": "right"},
]
## Contact tolerance: the capsule may not enter the wall beyond its skin margin.
const WALL_MARGIN: float = 0.06

var _player: FpsController
var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(90.0).timeout.connect(_on_timeout)
	# Isolate the suite from the player's real F1 settings file.
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	# The Preferences autoload replays the machine's key overrides at boot, so a
	# developer who rebound dodge_roll would fail the binding checks. Restore the
	# project defaults; this writes nothing to disk unless a preference changes.
	InputBindings.restore_defaults()
	if change_scene_to_file(LAB_SCENE) != OK:
		printerr("FAIL: Movement Lab loads")
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	if _player == null:
		printerr("FAIL: Movement Lab instantiates the FPS player")
		quit(1)
		return
	await _spawn(FLAT_SPAWN)

	_check_contract()
	await _check_entry_direction()
	await _check_direction_matrix()
	await _check_standing_dive_launch()
	await _check_default_direction()
	await _check_recovery_and_cooldown()
	await _check_wall_head_on()
	await _check_wall_slide()
	await _check_crouch_entry()
	await _check_slide_entry()
	await _check_air_entry_preserves_gravity()
	await _check_air_roll_landing()
	await _check_stance_refusal()
	await _check_hold_edge_trigger()
	await _check_jump_ignored()
	# Last: restoring a snapshot hands the body into replay-driven floor
	# detection, which no local movement check may run after.
	await _check_network_motion_round_trip()

	print("Dodge roll: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_contract() -> void:
	_expect(InputMap.has_action(DODGE_ACTION), "InputMap defines the dodge_roll action")
	var keys: Array[Key] = []
	var buttons: Array[JoyButton] = []
	for event in InputMap.action_get_events(DODGE_ACTION):
		if event is InputEventKey:
			keys.append((event as InputEventKey).physical_keycode)
		elif event is InputEventJoypadButton:
			buttons.append((event as InputEventJoypadButton).button_index)
	_expect(keys.has(KEY_X), "dodge_roll is bound to X")
	_expect(not buttons.has(JOY_BUTTON_LEFT_SHOULDER),
		"LB is reserved for the radial menu")
	var radial_buttons: Array[JoyButton] = []
	for event in InputMap.action_get_events(&"radial_open"):
		if event is InputEventJoypadButton:
			radial_buttons.append((event as InputEventJoypadButton).button_index)
	_expect(radial_buttons.has(JOY_BUTTON_LEFT_SHOULDER),
		"The radial opens with LB")
	_expect(is_equal_approx(_player.roll_speed, 6.0), "roll_speed defaults to 6.0 m/s")
	_expect(is_equal_approx(_player.roll_duration, 0.55), "roll_duration defaults to 0.55 s")
	_expect(is_equal_approx(_player.roll_cooldown, 0.60), "roll_cooldown defaults to 0.60 s")
	_expect(is_equal_approx(_player.dive_impulse, 2.0), "dive_impulse defaults to 2.0 m/s")
	_expect(_player.dive_impulse < _player.jump_impulse,
		"The dive impulse stays below the jump impulse (%.2f < %.2f m/s)" %
		[_player.dive_impulse, _player.jump_impulse])
	_expect(_player.get_movement_state() != FpsController.State.DODGE_ROLL,
		"An idle player is not reported as DODGE_ROLL")
	_expect(not _player.is_dive_rolling(), "An idle player is not dive rolling")
	_expect(is_zero_approx(_player.get_roll_progress()), "Idle roll progress is zero")
	_expect(_player.get_roll_direction().is_zero_approx(), "Idle roll direction is zero")
	_expect(_player.can_dodge_roll(), "An upright grounded player can dodge roll")
	_expect(_player.dodge_roll_enabled, "Every body carries the dodge roll")
	var packed := load(PLAYER_SCENE) as PackedScene
	var standalone := packed.instantiate() as FpsController
	root.add_child(standalone)
	_expect(standalone.dodge_roll_enabled,
		"The player scene enables the roll without a scene-owned opt-in")
	standalone.free()


func _check_entry_direction() -> void:
	await _spawn(FLAT_SPAWN)
	Input.action_press(&"move_right")
	await _frames(3)
	var start := _player.global_position
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "An upright grounded request starts a roll")
	_expect(_player.get_movement_state() == FpsController.State.DODGE_ROLL,
		"The movement state reports DODGE_ROLL")
	_expect(_player.get_posture() == FpsController.Posture.ROLL, "The posture reports ROLL")
	var progress := _player.get_roll_progress()
	_expect(progress > 0.0 and progress < 0.25, "Roll progress advances from zero (%.2f)" % progress)
	var direction := _player.get_roll_direction()
	_expect(direction.distance_to(Vector3.RIGHT) < 0.02,
		"The roll follows the lateral input direction (%.2f, %.2f, %.2f)" %
		[direction.x, direction.y, direction.z])
	_expect(absf(_player.horizontal_speed - _player.roll_speed) < 0.5,
		"The roll travels at roll_speed (%.2f m/s)" % _player.horizontal_speed)

	# A direction change during the roll must not bend the frozen trajectory.
	Input.action_release(&"move_right")
	Input.action_press(&"move_forward")
	await _frames(12)
	var moved := _player.global_position - start
	_expect(_player.is_dodge_rolling(), "The roll is still active after the input change")
	_expect(_player.get_roll_direction().distance_to(Vector3.RIGHT) < 0.02,
		"Roll direction stays frozen when the input changes")
	_expect(moved.x > 1.0, "The player keeps travelling along the frozen axis (%.2f m)" % moved.x)
	_expect(absf(moved.z) < 0.15, "A lateral roll does not drift sideways (%.2f m)" % moved.z)
	await _await_roll_end(90)
	var travelled := _player.global_position - start
	_expect(absf(travelled.x - _player.roll_speed * _player.roll_duration) < 0.8,
		"The full roll covers roll_speed * roll_duration (%.2f m)" % travelled.x)
	_release_all()


## The four cardinal inputs must each roll along their own frozen world axis,
## without turning the controller body: direction readability starts here.
func _check_direction_matrix() -> void:
	for entry: Dictionary in DIRECTIONS:
		await _spawn(FLAT_SPAWN)
		var action: StringName = entry[&"action"]
		var expected: Vector3 = entry[&"direction"]
		var label: String = entry[&"name"]
		Input.action_press(action)
		await _frames(3)
		var start := _player.global_position
		var yaw := _player.global_rotation.y
		_player.request_dodge_roll()
		await _frames(2)
		_expect(_player.is_dodge_rolling(), "A %s input starts a roll" % label)
		var direction := _player.get_roll_direction()
		_expect(direction.distance_to(expected) < 0.02,
			"The %s roll keeps the frozen axis (%.2f, %.2f, %.2f)" %
			[label, direction.x, direction.y, direction.z])
		_expect(absf(_player.global_rotation.y - yaw) < 0.0001,
			"The %s roll never yaws the controller body" % label)
		var travelled := Vector3.ZERO
		var drift := 0.0
		var ticks := 0
		while _player.is_dodge_rolling() and ticks < 90:
			await physics_frame
			ticks += 1
			travelled = _player.global_position - start
			var planar := Vector3(travelled.x, 0.0, travelled.z)
			var along := planar.dot(expected)
			var across := planar.length_squared() - along * along
			drift = maxf(drift, sqrt(maxf(across, 0.0)))
		_expect(ticks >= 28 and ticks <= 40,
			"The %s roll keeps roll_duration (%d ticks)" % [label, ticks])
		_expect(travelled.dot(expected) > 2.5,
			"The %s roll covers its axis (%.2f m)" % [label, travelled.dot(expected)])
		_expect(drift < 0.35,
			"The %s roll does not drift off its axis (%.2f m)" % [label, drift])
		Input.action_release(action)
		await _frames(2)


## A grounded standing roll is the dive: one impulse at launch, then the ordinary
## gravity arc while the roll keeps its own timer. The dive must never turn into a
## second jump, and it must land before the roll hands control back.
func _check_standing_dive_launch() -> void:
	await _spawn(FLAT_SPAWN)
	Input.action_press(&"move_forward")
	await _frames(3)
	var start := _player.global_position
	_player.request_dodge_roll()
	# The launch tick applies the impulse and skips gravity, like a jump launch.
	await _frames(1)
	_expect(_player.is_dodge_rolling(), "A standing request starts the dive roll")
	_expect(_player.is_dive_rolling(), "A grounded standing roll is reported as a dive")
	_expect(absf(_player.velocity.y - _player.dive_impulse) < 0.10,
		"The dive applies dive_impulse once at launch (%.2f m/s)" % _player.velocity.y)
	var previous := _player.velocity.y
	var peak := start.y
	var rose := false
	var extra_lift := false
	var landed_while_rolling := false
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < 90:
		await physics_frame
		ticks += 1
		peak = maxf(peak, _player.global_position.y)
		rose = rose or _player.global_position.y > start.y + 0.10
		landed_while_rolling = landed_while_rolling or _player.is_on_floor()
		if not _player.is_on_floor():
			extra_lift = extra_lift or _player.velocity.y > previous + 0.01
		previous = _player.velocity.y
	_expect(rose, "The standing dive lifts the capsule off the floor (peak %.2f m)" %
		(peak - start.y))
	_expect(peak - start.y < 0.35,
		"The dive arc stays a dive instead of a jump (%.2f m)" % (peak - start.y))
	_expect(not extra_lift, "The dive applies its impulse once and never lifts again")
	_expect(landed_while_rolling, "The dive lands while the roll is still active")
	_expect(ticks >= 28 and ticks <= 40, "The dive keeps the roll timer (%d ticks)" % ticks)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"The dive roll returns to UPRIGHT")
	_expect(not _player.is_dive_rolling(), "The dive flag clears when the roll ends")
	_expect(_player.is_on_floor(), "The dive roll lands before the timer ends")
	Input.action_release(&"move_forward")


func _check_default_direction() -> void:
	await _spawn(FLAT_SPAWN)
	var start := _player.global_position
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "A request without movement input starts a roll")
	var direction := _player.get_roll_direction()
	_expect(direction.distance_to(Vector3(0.0, 0.0, -1.0)) < 0.02,
		"The roll falls back to the forward axis (%.2f, %.2f, %.2f)" %
		[direction.x, direction.y, direction.z])
	await _await_roll_end(90)
	_expect(_player.global_position.z < start.z - 1.5,
		"The fallback roll moves the player forward (%.2f m)" % (start.z - _player.global_position.z))


func _check_recovery_and_cooldown() -> void:
	await _spawn(FLAT_SPAWN)
	Input.action_press(&"move_right")
	await _frames(3)
	var start := _player.global_position
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "The roll starts before the recovery checks")
	var ticks := await _await_roll_end(90) + 2
	_expect(ticks >= 28 and ticks <= 40, "The roll lasts roll_duration (%d ticks)" % ticks)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT, "The roll returns to UPRIGHT")
	_expect(_player.get_movement_state() != FpsController.State.DODGE_ROLL,
		"The movement state leaves DODGE_ROLL")
	_expect(is_zero_approx(_player.get_roll_progress()), "Roll progress resets after the roll")
	_expect(_player.get_roll_direction().is_zero_approx(), "Roll direction clears after the roll")
	_expect(_player.horizontal_speed > 1.0,
		"The roll keeps its exit momentum (%.2f m/s)" % _player.horizontal_speed)
	var travelled := _player.global_position - start
	_expect(absf(travelled.x - _player.roll_speed * _player.roll_duration) < 0.8,
		"The roll covers its expected distance (%.2f m)" % travelled.x)
	_expect(not _player.can_dodge_roll(), "The cooldown starts when the roll ends")

	Input.action_release(&"move_right")
	_player.request_dodge_roll()
	await _frames(3)
	_expect(not _player.is_dodge_rolling(), "A request during the cooldown is refused")
	var waited := 0
	while not _player.can_dodge_roll() and waited < 90:
		await physics_frame
		waited += 1
	_expect(waited >= 24 and waited <= 44,
		"The cooldown lasts about roll_cooldown (%d ticks)" % waited)
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "A request after the cooldown starts a new roll")
	await _await_roll_end(90)


## The roll travels through the replicated motion state: a snapshot carries the
## frozen heading, the remaining time, the dive flags and the cooldown, so the
## server and the prediction replay the same trajectory instead of standing still.
func _check_network_motion_round_trip() -> void:
	await _spawn(FLAT_SPAWN)
	Input.action_press(&"move_right")
	await _frames(3)
	_player.request_dodge_roll()
	await _frames(3)
	_expect(_player.is_dodge_rolling(), "The roll is active before the motion snapshot")
	var snapshot := _player.capture_network_motion()
	var roll: Array = snapshot[FpsController.MotionField.ROLL]
	_expect(roll.size() == 5 and float(roll[0]) > 0.0,
		"The snapshot carries the remaining roll time (%.3f s)" % float(roll[0]))
	_expect((roll[1] as Vector2).distance_to(Vector2.RIGHT) < 0.02,
		"The snapshot carries the frozen roll heading")
	_expect(bool(roll[2]), "The snapshot carries the dive flag")
	_expect(not bool(roll[3]), "The snapshot carries the launch-pending flag")
	_expect(is_zero_approx(float(roll[4])),
		"The roll is still running, so its cooldown is not armed yet")
	var armed_at := _player.global_position
	await _frames(12)
	_expect(float(_player.capture_network_motion()[FpsController.MotionField.ROLL][0]) < float(roll[0]),
		"The remaining roll time counts down between snapshots")
	_player.restore_network_motion(snapshot)
	var restored: Array = _player.capture_network_motion()[FpsController.MotionField.ROLL]
	_expect(float(restored[0]) == float(roll[0]) and bool(restored[2]) == bool(roll[2])
		and (restored[1] as Vector2).is_equal_approx(roll[1]),
		"Restoring the snapshot re-arms the whole roll state")
	_expect((_player.global_position - armed_at).length() < 0.001,
		"Restoring the snapshot rewinds the roll position")
	await _await_roll_end(180)
	var ended: Array = _player.capture_network_motion()[FpsController.MotionField.ROLL]
	_expect(is_zero_approx(float(ended[0])) and is_equal_approx(float(ended[4]), _player.roll_cooldown),
		"The snapshot carries the cooldown once the roll has ended (%.2f s)" % float(ended[4]))
	Input.action_release(&"move_right")
	await _frames(5)


func _check_wall_head_on() -> void:
	await _spawn(Vector3(-30.0, 0.05, -20.0))
	var wall := _add_wall(Vector3(-30.0, 1.5, -22.2), Vector3(6.0, 3.0, 0.4))
	var radius := _capsule_radius()
	var face := -22.0
	Input.action_press(&"move_forward")
	await _frames(3)
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "A roll can start with a wall ahead")
	var closest := _player.global_position.z
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < 90:
		await physics_frame
		ticks += 1
		closest = minf(closest, _player.global_position.z)
	_expect(closest > face + radius - WALL_MARGIN,
		"The roll never penetrates the wall (closest %.3f, face %.3f)" % [closest, face])
	_expect(_player.global_position.z > face + radius - WALL_MARGIN,
		"The player rests in front of the wall")
	_expect(ticks >= 24,
		"A blocked roll keeps its timer instead of stopping early (%d ticks)" % ticks)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"A blocked roll returns to UPRIGHT")
	Input.action_release(&"move_forward")
	wall.queue_free()
	await _frames(2)


func _check_wall_slide() -> void:
	await _spawn(Vector3(-30.4, 0.05, -25.0))
	var wall := _add_wall(Vector3(-29.0, 1.5, -25.0), Vector3(0.4, 3.0, 8.0))
	var start := _player.global_position
	Input.action_press(&"move_right")
	Input.action_press(&"move_forward")
	await _frames(3)
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "An oblique roll starts beside a wall")
	await _await_roll_end(90)
	var moved := _player.global_position - start
	_expect(moved.x > 0.4 and moved.x < 1.1,
		"The wall blocks the perpendicular axis (%.2f m)" % moved.x)
	_expect(moved.z < -1.0, "The roll slides along the wall (%.2f m)" % moved.z)
	_expect(_player.global_position.x < -29.2 - _capsule_radius() + WALL_MARGIN,
		"The capsule stays on the near side of the wall")
	Input.action_release(&"move_right")
	Input.action_release(&"move_forward")
	wall.queue_free()
	await _frames(2)


## The air entry is legal and the roll must not suspend gravity: the vertical
## speed keeps obeying get_gravity() every airborne tick (no hover, no lift).
func _check_air_entry_preserves_gravity() -> void:
	await _spawn(FLAT_SPAWN)
	_player.request_jump()
	await _frames(3)
	_expect(not _player.is_on_floor(), "The jump leaves the floor before the air entry")
	_expect(_player.can_dodge_roll(), "An airborne player can dodge roll")
	var entry_vertical := _player.velocity.y
	_expect(entry_vertical > 0.0,
		"The air roll is entered on the way up (%.2f m/s)" % entry_vertical)
	_player.request_dodge_roll()
	await _frames(1)
	_expect(_player.is_dodge_rolling(), "An airborne request starts a roll on the next tick")
	_expect(not _player.is_dive_rolling(), "An airborne roll is not a dive")
	var gravity_step := absf(_player.get_gravity().y) / 60.0
	_expect(absf(_player.velocity.y - (entry_vertical - gravity_step)) < 0.02,
		"The airborne roll adds no impulse: entry %.2f m/s only loses gravity (%.2f m/s)" %
		[entry_vertical, _player.velocity.y])
	await _frames(1)
	_expect(_player.get_movement_state() == FpsController.State.DODGE_ROLL,
		"The airborne roll reports DODGE_ROLL over AIRBORNE")
	_expect(_player.get_roll_direction().distance_to(Vector3(0.0, 0.0, -1.0)) < 0.02,
		"The airborne roll falls back to the forward axis")
	_expect(absf(_player.horizontal_speed - _player.roll_speed) < 0.5,
		"The airborne roll travels at roll_speed (%.2f m/s)" % _player.horizontal_speed)
	_expect(_player.velocity.y < entry_vertical and _player.velocity.y > 0.0,
		"The roll keeps the jump momentum instead of zeroing it (%.2f m/s)" % _player.velocity.y)
	var previous := _player.velocity.y
	var hover := false
	var lifted := false
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < 90:
		await physics_frame
		ticks += 1
		if _player.is_on_floor():
			break
		var vertical := _player.velocity.y
		var fall := previous - vertical
		hover = hover or fall < gravity_step * 0.5
		lifted = lifted or fall < 0.0
		previous = vertical
	_expect(not hover, "The air roll keeps falling under gravity every tick")
	_expect(not lifted, "The air roll never applies lift")
	_expect(ticks >= 28,
		"The airborne roll keeps its full timer, not the landing (%d ticks)" % ticks)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"The airborne roll returns to UPRIGHT")
	_expect(not _player.is_dodge_rolling(), "The airborne roll ends on its timer")
	_expect(not _player.can_dodge_roll(), "The cooldown starts when the air roll ends")


## Entered just before touchdown, the roll keeps its own timer through the
## landing: only the vertical speed is zeroed, the horizontal roll continues.
func _check_air_roll_landing() -> void:
	await _spawn(FLAT_SPAWN)
	_player.request_jump()
	var descending := false
	for frame in range(90):
		await physics_frame
		if not _player.is_on_floor() and _player.velocity.y < -3.0:
			descending = true
			break
	_expect(descending, "The jump reaches a fast descent before the landing roll")
	_expect(_player.can_dodge_roll(), "A descending player can dodge roll")
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "The late-air request starts a roll")
	_expect(not _player.is_dive_rolling(), "A late-air roll is not a dive")
	var landed_while_rolling := false
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < 90:
		await physics_frame
		ticks += 1
		landed_while_rolling = landed_while_rolling or _player.is_on_floor()
	_expect(landed_while_rolling,
		"A roll entered just before touchdown keeps rolling through the landing")
	_expect(ticks >= 28,
		"The landed roll keeps its full timer (%d ticks)" % ticks)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"The landed roll returns to UPRIGHT")
	_expect(not _player.is_dodge_rolling(), "The landed roll ends on its timer, not the landing")
	await _frames(5)
	_expect(_player.is_on_floor(), "The player rests on the floor after the landed roll")


func _check_stance_refusal() -> void:
	await _spawn(FLAT_SPAWN)
	_player.request_prone_toggle()
	await _frames(40)
	_expect(_player.get_posture() == FpsController.Posture.PRONE,
		"The player is prone before the stance refusal check")
	_expect(not _player.can_dodge_roll(), "can_dodge_roll() is false while prone")
	_player.request_dodge_roll()
	await _frames(3)
	_expect(not _player.is_dodge_rolling(), "A prone request is refused")
	_player.request_prone_toggle()
	await _frames(70)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"The player stands after the prone check")
	_expect(_player.can_dodge_roll(), "Standing back up restores the roll")


## A crouched player is now allowed to roll: the capsule stays crouched for the
## whole roll, and the ordinary stance path decides when the player stands.
func _check_crouch_entry() -> void:
	await _spawn(FLAT_SPAWN)
	Input.action_press(&"crouch")
	await _frames(18)
	var crouched_height := _capsule_height()
	_expect(crouched_height < _player.standing_height - 0.1,
		"The crouch lowers the capsule before the entry check (%.2f m)" % crouched_height)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"A crouched player keeps the UPRIGHT posture")
	_expect(_player.can_dodge_roll(), "A crouched player can dodge roll")
	Input.action_press(&"move_forward")
	await _frames(3)
	var start := _player.global_position
	var yaw := _player.global_rotation.y
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "A crouched request starts a roll")
	_expect(not _player.is_dive_rolling(), "A crouched roll is the low roll, not a dive")
	_expect(absf(_player.velocity.y) < 0.05,
		"The crouched roll applies no dive impulse (%.3f m/s)" % _player.velocity.y)
	_expect(_player.get_movement_state() == FpsController.State.DODGE_ROLL,
		"The crouched roll reports DODGE_ROLL")
	_expect(_player.get_roll_direction().distance_to(Vector3(0.0, 0.0, -1.0)) < 0.02,
		"The crouched roll follows the forward input")
	var frozen := true
	var airborne := false
	var lifted := false
	var dive := false
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < 90:
		await physics_frame
		ticks += 1
		frozen = frozen and absf(_capsule_height() - crouched_height) < 0.02
		airborne = airborne or not _player.is_on_floor()
		lifted = lifted or _player.velocity.y > 0.05
		dive = dive or _player.is_dive_rolling()
	_expect(frozen, "The crouched roll freezes the capsule at its entry height")
	_expect(not airborne, "The crouched roll stays in contact with the floor")
	_expect(not lifted, "The crouched low roll never lifts off the floor")
	_expect(not dive, "The crouched low roll keeps is_dive_rolling() false for its whole run")
	_expect(absf(_player.global_position.y - start.y) < 0.12,
		"The crouched roll keeps the capsule on the floor (%.3f m)" %
		(_player.global_position.y - start.y))
	_expect(absf(_player.global_rotation.y - yaw) < 0.0001,
		"The crouched roll never yaws the controller body")
	var travelled := _player.global_position - start
	_expect(travelled.z < -2.2, "The crouched roll travels forward (%.2f m)" % travelled.z)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"The crouched roll returns to UPRIGHT")
	_expect(_capsule_height() < _player.standing_height - 0.1,
		"A held crouch keeps the player crouched after the roll")
	Input.action_release(&"crouch")
	Input.action_release(&"move_forward")
	var waited := 0
	while not _player.can_dodge_roll() and waited < 70:
		await physics_frame
		waited += 1
	_expect(_capsule_height() > _player.standing_height - 0.1,
		"Releasing crouch stands the player after the crouched roll")
	_expect(_player.can_dodge_roll(), "The standing recovery restores the roll")


## A slide is a legal entry and is fully consumed by the roll: the roll uses its
## own speed and no slide timer or heading resumes behind the player.
func _check_slide_entry() -> void:
	await _spawn(FLAT_SPAWN)
	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	await _frames(30)
	var sprint_speed := _player.horizontal_speed
	_expect(sprint_speed >= _player.slide_min_speed,
		"The sprint reaches the slide threshold (%.2f m/s)" % sprint_speed)
	Input.action_press(&"crouch")
	await _frames(2)
	_expect(_player.get_posture() == FpsController.Posture.SLIDING,
		"A crouch press on the sprint starts a slide")
	_expect(_player.get_movement_state() == FpsController.State.SLIDING,
		"The movement state reports SLIDING before the roll")
	_expect(_player.can_dodge_roll(), "A sliding player can dodge roll")
	var start := _player.global_position
	var yaw := _player.global_rotation.y
	_player.request_dodge_roll()
	await _frames(1)
	_expect(_player.is_dodge_rolling(), "A sliding request starts a roll")
	_expect(_player.is_dive_rolling(), "A grounded slide roll dives instead of sliding low")
	_expect(absf(_player.velocity.y - _player.dive_impulse) < 0.10,
		"The slide dive applies dive_impulse at launch (%.2f m/s)" % _player.velocity.y)
	await _frames(1)
	_expect(_player.get_movement_state() == FpsController.State.DODGE_ROLL,
		"The slide roll reports DODGE_ROLL")
	_expect(_player.get_roll_direction().distance_to(Vector3(0.0, 0.0, -1.0)) < 0.02,
		"The slide roll keeps the slide's input axis")
	_expect(absf(_player.horizontal_speed - _player.roll_speed) < 0.5,
		"The slide roll uses roll_speed, not the slide momentum (%.2f m/s)" %
		_player.horizontal_speed)
	var resumed_slide := false
	var airborne := false
	var landed := false
	var dive := true
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < 90:
		dive = dive and _player.is_dive_rolling()
		await physics_frame
		ticks += 1
		resumed_slide = resumed_slide or _player.get_posture() == FpsController.Posture.SLIDING
		airborne = airborne or not _player.is_on_floor()
		landed = landed or (airborne and _player.is_on_floor())
	for frame in range(25):
		await physics_frame
		resumed_slide = resumed_slide or _player.get_posture() == FpsController.Posture.SLIDING
	_expect(not resumed_slide, "The slide is fully consumed by the roll and never resumes")
	_expect(airborne, "The slide dive leaves the floor")
	_expect(landed, "The slide dive lands while the roll is still active")
	_expect(dive, "The slide dive keeps is_dive_rolling() true until the roll ends")
	_expect(not _player.is_dive_rolling(), "The slide dive flag clears when the roll ends")
	_expect(absf(_player.global_rotation.y - yaw) < 0.0001,
		"The slide roll never yaws the controller body")
	var travelled := _player.global_position - start
	_expect(travelled.z < -2.2, "The slide roll travels forward (%.2f m)" % travelled.z)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"The slide roll returns to UPRIGHT")
	Input.action_release(&"crouch")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(5)


func _check_hold_edge_trigger() -> void:
	await _spawn(FLAT_SPAWN)
	Input.parse_input_event(_key_event(KEY_X, true))
	await _frames(3)
	_expect(_player.is_dodge_rolling(), "The dodge_roll action starts a roll")
	var quiet_frames := 0
	var restarted := false
	for frame in range(100):
		await physics_frame
		if _player.is_dodge_rolling():
			if quiet_frames > 0:
				restarted = true
		else:
			quiet_frames += 1
	_expect(not restarted, "Holding the dodge input never restarts the roll")
	Input.parse_input_event(_key_event(KEY_X, false))
	await _frames(2)
	Input.parse_input_event(_key_event(KEY_X, true))
	await _frames(3)
	_expect(_player.is_dodge_rolling(), "Release then press starts a second roll")
	Input.parse_input_event(_key_event(KEY_X, false))
	await _frames(2)
	await _await_roll_end(90)


## The dive is a single launch: a jump pressed mid-roll must add no second
## impulse, must not extend the arc, and must not replay after the roll.
func _check_jump_ignored() -> void:
	await _spawn(FLAT_SPAWN)
	Input.action_press(&"move_right")
	await _frames(3)
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "The dive roll is active before the jump request")
	_expect(_player.is_dive_rolling(), "The standing roll dives before the jump request")
	var highest := _player.global_position.y
	var previous := _player.velocity.y
	var airborne := false
	var lifted_again := false
	_player.request_jump()
	for frame in range(20):
		await physics_frame
		highest = maxf(highest, _player.global_position.y)
		airborne = airborne or not _player.is_on_floor()
		if not _player.is_on_floor():
			lifted_again = lifted_again or _player.velocity.y > previous + 0.01
		previous = _player.velocity.y
	_expect(airborne, "The dive is airborne when the jump is requested")
	_expect(not lifted_again, "A jump request during the dive adds no second impulse")
	_expect(highest - FLAT_SPAWN.y < 0.35,
		"The jump cannot add the jump height to the dive arc (peak %.2f m)" %
		(highest - FLAT_SPAWN.y))
	await _await_roll_end(90)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"The ignored jump leaves the roll upright")
	var launched := false
	for frame in range(12):
		await physics_frame
		launched = launched or not _player.is_on_floor()
	_expect(not launched, "No delayed jump is replayed after the roll")
	Input.action_release(&"move_right")


func _spawn(position: Vector3) -> void:
	_release_all()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	await _frames(10)
	for frame in range(90):
		if _player.can_dodge_roll():
			return
		await physics_frame


func _await_roll_end(limit: int) -> int:
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < limit:
		await physics_frame
		ticks += 1
	return ticks


func _add_wall(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	body.position = center
	current_scene.add_child(body)
	return body


func _capsule_radius() -> float:
	var collision := _player.get_node("Capsule") as CollisionShape3D
	return (collision.shape as CapsuleShape3D).radius


func _capsule_height() -> float:
	var collision := _player.get_node("Capsule") as CollisionShape3D
	return (collision.shape as CapsuleShape3D).height


func _key_event(key: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	return event


func _release_all() -> void:
	for action: StringName in INPUT_ACTIONS:
		if InputMap.has_action(action):
			Input.action_release(action)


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


func _on_timeout() -> void:
	printerr("FAIL: Dodge roll suite exceeded its time limit.")
	quit(1)
