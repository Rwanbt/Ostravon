extends SceneTree

## Gamepad tilt: geometry and hysteresis, sensor gate, held transitions, rearm
## after pause/capture, mixed-source release on the real InputMap binding path,
## and preferences round trip.

const PREFERENCES_PATH: String = "user://__gamepad_tilt_test.json"
const ACTION_LEFT: StringName = &"__tilt_test_left"
const ACTION_RIGHT: StringName = &"__tilt_test_right"
const ACTION_FORWARD: StringName = &"__tilt_test_forward"
const ACTION_BACKWARD: StringName = &"__tilt_test_backward"
const ACTION_PAD: StringName = &"__tilt_test_pad"
const GRAVITY: float = 9.80665


## Scripted sensor source: the runtime depends on GamepadTiltSource so the whole
## sensor path is exercised without physical hardware.
class FakeTiltSource extends GamepadTiltSource:
	var connected: Array[int] = [0]
	var sensor_pads: Dictionary = {0: true}
	var gravity_by_pad: Dictionary = {0: Vector3(0.0, -9.80665, 0.0)}
	var enabled: Dictionary = {}

	func pads() -> Array[int]:
		return connected.duplicate()

	func has_sensors(device: int) -> bool:
		return bool(sensor_pads.get(device, false))

	func set_enabled(device: int, state: bool) -> void:
		enabled[device] = state

	func is_enabled(device: int) -> bool:
		return bool(enabled.get(device, false))

	func gravity(device: int) -> Vector3:
		return gravity_by_pad.get(device, Vector3.ZERO)


var _checks: int = 0
var _failures: int = 0
var _preferences: PlayerPreferences


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func():
		printerr("gamepad_tilt_test timed out.")
		quit(1))
	_register_actions()
	_prepare_preferences()
	_check_geometry()
	_check_validation()
	_check_state_hysteresis()
	_check_state_rearm()
	_check_calibration_gates()
	_check_roll_filter()
	_check_runtime_transitions()
	_check_pitch_transitions()
	_check_diagonal_transitions()
	_check_invert_and_switch()
	_check_suspend_and_capture_rearm()
	_check_pitch_suspend()
	_check_sensor_gate()
	_check_disconnect()
	_check_mixed_source_release()
	_check_persistence()
	_cleanup()
	print("Gamepad tilt: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


# --- Pure model --------------------------------------------------------------

func _check_geometry() -> void:
	_expect(is_equal_approx(GamepadTilt.roll_degrees(_gravity_for(0.0)), 0.0),
		"A level pad reads a zero roll")
	_expect(absf(GamepadTilt.roll_degrees(_gravity_for(30.0)) - 30.0) < 0.01,
		"Rolling left is positive degrees")
	_expect(absf(GamepadTilt.roll_degrees(_gravity_for(-45.0)) + 45.0) < 0.01,
		"Rolling right is negative degrees")
	_expect(is_zero_approx(GamepadTilt.roll_degrees(Vector3.ZERO)),
		"A disabled sensor never reads as a roll")
	_expect(is_equal_approx(GamepadTilt.pitch_degrees(_gravity_for_pitch(0.0)), 0.0),
		"A level pad reads a zero pitch")
	_expect(absf(GamepadTilt.pitch_degrees(_gravity_for_pitch(30.0)) - 30.0) < 0.01,
		"Tilting the top away is positive pitch")
	_expect(absf(GamepadTilt.pitch_degrees(_gravity_for_pitch(-45.0)) + 45.0) < 0.01,
		"Tilting the top toward the player is negative pitch")
	_expect(GamepadTilt.axis_for_direction(GamepadTilt.DIRECTION_LEFT) == GamepadTilt.AXIS_ROLL
		and GamepadTilt.axis_for_direction(GamepadTilt.DIRECTION_FORWARD) == GamepadTilt.AXIS_PITCH,
		"The roll and pitch directions map to their physical axis")
	_expect(is_equal_approx(GamepadTilt.wrap_degrees(190.0), -170.0)
		and is_equal_approx(GamepadTilt.wrap_degrees(-190.0), 170.0),
		"Angles are wrapped around the neutral reference")


func _check_validation() -> void:
	var empty := GamepadTilt.defaults()
	_expect(not GamepadTilt.has_assignment(empty), "A fresh configuration has no assignment")
	var left := GamepadTilt.assign(empty, GamepadTilt.DIRECTION_LEFT, ACTION_LEFT)
	_expect(left.ok and left.config[GamepadTilt.KEY_LEFT_ACTION] == ACTION_LEFT,
		"Assigning the left tilt stores the action")
	_expect(GamepadTilt.DIRECTIONS.size() == 4,
		"Tilt exposes the two roll and the two pitch directions")
	var forward := GamepadTilt.assign(left.config, GamepadTilt.DIRECTION_FORWARD, ACTION_FORWARD)
	_expect(forward.ok and forward.config[GamepadTilt.KEY_FORWARD_ACTION] == ACTION_FORWARD,
		"Assigning the forward pitch stores the action")
	var backward := GamepadTilt.assign(forward.config, GamepadTilt.DIRECTION_BACKWARD, ACTION_BACKWARD)
	_expect(backward.ok and backward.config[GamepadTilt.KEY_BACKWARD_ACTION] == ACTION_BACKWARD,
		"Assigning the backward pitch stores the action")
	var duplicate := GamepadTilt.assign(left.config, GamepadTilt.DIRECTION_RIGHT, ACTION_LEFT)
	_expect(not duplicate.ok and not duplicate.errors.is_empty(),
		"One action cannot answer both tilt directions")
	var cross_axis := GamepadTilt.assign(left.config, GamepadTilt.DIRECTION_FORWARD, ACTION_LEFT)
	_expect(not cross_axis.ok, "One action cannot answer a roll and a pitch direction")
	var unknown := GamepadTilt.assign(left.config, GamepadTilt.DIRECTION_RIGHT, &"__tilt_missing")
	_expect(not unknown.ok, "An unknown InputMap action is refused")
	var cleared := GamepadTilt.assign(left.config, GamepadTilt.DIRECTION_LEFT, &"")
	_expect(cleared.ok and not GamepadTilt.has_assignment(cleared.config),
		"An empty action clears the assignment")
	var stored := GamepadTilt.sanitise({
		"left_action": String(ACTION_LEFT),
		"right_action": String(ACTION_LEFT),
		"invert": "yes",
	})
	_expect(stored[GamepadTilt.KEY_LEFT_ACTION] == &""
		and stored[GamepadTilt.KEY_RIGHT_ACTION] == &""
		and stored[GamepadTilt.KEY_INVERT] == false,
		"A duplicated or mistyped stored tilt is sanitised")
	var kept := GamepadTilt.sanitise({
		"left_action": String(ACTION_LEFT),
		"invert": true,
	})
	_expect(kept[GamepadTilt.KEY_LEFT_ACTION] == ACTION_LEFT and kept[GamepadTilt.KEY_INVERT],
		"A valid stored tilt is kept")
	var legacy := GamepadTilt.sanitise({"left_action": String(ACTION_LEFT)})
	_expect(legacy[GamepadTilt.KEY_LEFT_ACTION] == ACTION_LEFT
		and legacy[GamepadTilt.KEY_FORWARD_ACTION] == &""
		and legacy[GamepadTilt.KEY_BACKWARD_ACTION] == &"",
		"A stored roll-only tilt keeps its roll and leaves the pitch directions empty")
	var cross_stored := GamepadTilt.sanitise({
		"left_action": String(ACTION_LEFT),
		"forward_action": String(ACTION_LEFT),
	})
	_expect(cross_stored[GamepadTilt.KEY_LEFT_ACTION] == &""
		and cross_stored[GamepadTilt.KEY_FORWARD_ACTION] == &"",
		"A stored action assigned to a roll and a pitch direction is cleared")


func _check_state_hysteresis() -> void:
	var state := GamepadTilt.State.new()
	_expect(not state.is_calibrated(), "The state starts without a neutral reference")
	for sample in GamepadTilt.NEUTRAL_SAMPLES:
		state.add_sample(_gravity_for(0.0))
	_expect(state.is_calibrated(), "Neutral samples establish the reference")
	_expect(state.update(0.0).is_empty(), "A level pad holds no direction")
	_expect(state.update(GamepadTilt.ENTER_DEGREES + 3.0) == GamepadTilt.DIRECTION_LEFT,
		"Rolling past the enter angle holds the left direction")
	_expect(state.update(GamepadTilt.RELEASE_DEGREES + 1.0) == GamepadTilt.DIRECTION_LEFT,
		"Hysteresis keeps the direction above the release angle")
	_expect(state.update(GamepadTilt.RELEASE_DEGREES - 2.0).is_empty(),
		"Coming back to neutral releases the direction")
	_expect(state.update(-GamepadTilt.ENTER_DEGREES - 3.0) == GamepadTilt.DIRECTION_RIGHT,
		"Rolling the other way holds the right direction")
	_expect(state.update(-GamepadTilt.ENTER_DEGREES - 3.0) == GamepadTilt.DIRECTION_RIGHT,
		"Holding a direction never emits a second transition")
	# Direct switch: left held, pad rolled straight to the opposite threshold.
	state.update(GamepadTilt.ENTER_DEGREES + 3.0)
	_expect(state.update(-GamepadTilt.ENTER_DEGREES - 3.0) == GamepadTilt.DIRECTION_RIGHT,
		"A direct switch reaches the opposite direction")

	var pitch := GamepadTilt.State.new(GamepadTilt.AXIS_PITCH)
	for sample in GamepadTilt.NEUTRAL_SAMPLES:
		pitch.add_sample(_gravity_for_pitch(0.0))
	pitch.update(0.0)
	_expect(pitch.is_calibrated() and pitch.update(GamepadTilt.ENTER_DEGREES + 3.0)
		== GamepadTilt.DIRECTION_FORWARD,
		"A forward pitch holds the forward direction")
	_expect(pitch.update(-GamepadTilt.ENTER_DEGREES - 3.0) == GamepadTilt.DIRECTION_BACKWARD,
		"A backward pitch holds the backward direction")


## The neutral reference is the player's grip, not any pose the pad happens to
## have while sensors are starting: motion, an upside-down pad or a swinging pad
## must never become the reference.
func _check_calibration_gates() -> void:
	var moving := GamepadTilt.State.new()
	for sample in GamepadTilt.NEUTRAL_SAMPLES:
		moving.add_sample(_gravity_for(0.0), Vector3(1.0, 0.0, 0.0))
	_expect(not moving.is_calibrated(), "A moving pad never becomes the neutral reference")
	for sample in GamepadTilt.NEUTRAL_SAMPLES:
		moving.add_sample(_gravity_for(0.0))
	_expect(moving.is_calibrated(), "The pad calibrates once it is still")

	var upside_down := GamepadTilt.State.new()
	for sample in GamepadTilt.NEUTRAL_SAMPLES:
		upside_down.add_sample(Vector3(0.0, GRAVITY, 0.0))
	_expect(not upside_down.is_calibrated(),
		"A pad held upside down never becomes the neutral reference")

	var swinging := GamepadTilt.State.new()
	for sample in GamepadTilt.NEUTRAL_SAMPLES:
		swinging.add_sample(_gravity_for(0.0) if sample % 2 == 0 else _gravity_for(45.0))
	_expect(not swinging.is_calibrated(),
		"A pad swinging during calibration never becomes the neutral reference")


## The roll is low-pass filtered with the real frame delta: a single noisy frame
## must not cross the entry angle, while a sustained lean still does.
func _check_roll_filter() -> void:
	var state := GamepadTilt.State.new()
	for sample in GamepadTilt.NEUTRAL_SAMPLES:
		state.add_sample(_gravity_for(0.0))
	state.update(0.0, 1.0 / 60.0)
	var direction := state.update(40.0, 1.0 / 60.0)
	_expect(direction.is_empty(), "A single noisy roll frame stays below the entry angle")
	for frame in 20:
		direction = state.update(40.0, 1.0 / 60.0)
	_expect(direction == GamepadTilt.DIRECTION_LEFT,
		"A sustained left roll reaches the entry angle through the filter")


func _check_state_rearm() -> void:
	var state := GamepadTilt.State.new()
	for sample in GamepadTilt.NEUTRAL_SAMPLES:
		state.add_sample(_gravity_for(0.0))
	_expect(state.update(0.0).is_empty(), "The neutral zone arms the latch")
	_expect(state.update(GamepadTilt.ENTER_DEGREES + 3.0) == GamepadTilt.DIRECTION_LEFT,
		"An armed latch engages on a deliberate roll")
	state.suspend()
	_expect(state.update(GamepadTilt.ENTER_DEGREES + 3.0).is_empty(),
		"A suspended state never re-engages while the pad stays tilted")
	_expect(state.update(0.0).is_empty(), "The neutral zone only re-arms the latch")
	_expect(state.update(GamepadTilt.ENTER_DEGREES + 3.0) == GamepadTilt.DIRECTION_LEFT,
		"After re-arming, a deliberate roll engages again")


# --- Runtime -----------------------------------------------------------------

func _check_runtime_transitions() -> void:
	var source := FakeTiltSource.new()
	var runtime := _runtime_for(source, false)
	runtime.poll()
	_expect(source.enabled.get(0, false), "The sensors are enabled for an assignment")
	_calibrate(runtime)
	_expect(runtime.status().calibrated, "The runtime learns its neutral reference")
	_expect(source.enabled.get(0, false), "Sensors are enabled for the configured pad")

	source.gravity_by_pad[0] = _gravity_for(GamepadTilt.ENTER_DEGREES + 5.0)
	var transitions := runtime.poll()
	_expect(_has_transition(transitions, ACTION_LEFT, true),
		"A roll past the threshold injects the assigned action")
	_expect(Input.is_action_pressed(ACTION_LEFT), "The injected action is pressed")
	_expect(runtime.poll().is_empty(), "Holding the roll injects nothing new")
	_expect(Input.is_action_pressed(ACTION_LEFT), "The action stays held while tilted")

	source.gravity_by_pad[0] = _gravity_for(GamepadTilt.RELEASE_DEGREES - 3.0)
	transitions = runtime.poll()
	_expect(_has_transition(transitions, ACTION_LEFT, false),
		"Returning to neutral releases the action")
	_expect(not Input.is_action_pressed(ACTION_LEFT), "The action is released at neutral")

	source.gravity_by_pad[0] = _gravity_for(-GamepadTilt.ENTER_DEGREES - 5.0)
	transitions = runtime.poll()
	_expect(_has_transition(transitions, ACTION_RIGHT, true),
		"The opposite roll injects the other action")
	_expect(not Input.is_action_pressed(ACTION_LEFT) and Input.is_action_pressed(ACTION_RIGHT),
		"Only the rolled direction is held")
	runtime.configure({
		GamepadTilt.KEY_LEFT_ACTION: ACTION_LEFT,
		GamepadTilt.KEY_RIGHT_ACTION: ACTION_RIGHT,
	})
	_expect(runtime.status().calibrated and source.enabled.get(0, false),
		"Editing the assignment keeps the learned neutral and the sensors")
	runtime.reset()


func _check_pitch_transitions() -> void:
	var source := FakeTiltSource.new()
	var runtime := _runtime_for(source, false)
	_calibrate(runtime)
	source.gravity_by_pad[0] = _gravity_for_pitch(GamepadTilt.ENTER_DEGREES + 5.0)
	var transitions := runtime.poll()
	_expect(_has_transition(transitions, ACTION_FORWARD, true),
		"A forward pitch injects the forward action")
	_expect(Input.is_action_pressed(ACTION_FORWARD)
		and not Input.is_action_pressed(ACTION_LEFT)
		and not Input.is_action_pressed(ACTION_BACKWARD),
		"Only the forward pitch action is held")
	_expect(runtime.status().pitch == GamepadTilt.DIRECTION_FORWARD,
		"The runtime reports the held pitch direction")
	source.gravity_by_pad[0] = _gravity_for_pitch(GamepadTilt.RELEASE_DEGREES - 3.0)
	_expect(_has_transition(runtime.poll(), ACTION_FORWARD, false),
		"Coming back from a forward pitch releases the action")
	source.gravity_by_pad[0] = _gravity_for_pitch(-GamepadTilt.ENTER_DEGREES - 5.0)
	transitions = runtime.poll()
	_expect(_has_transition(transitions, ACTION_BACKWARD, true)
		and not Input.is_action_pressed(ACTION_FORWARD),
		"A backward pitch injects the backward action")
	runtime.reset()


func _check_diagonal_transitions() -> void:
	var source := FakeTiltSource.new()
	var runtime := _runtime_for(source, false)
	_calibrate(runtime)
	source.gravity_by_pad[0] = _combined_gravity(GamepadTilt.ENTER_DEGREES + 5.0,
		GamepadTilt.ENTER_DEGREES + 5.0)
	var transitions := runtime.poll()
	_expect(_has_transition(transitions, ACTION_LEFT, true)
		and _has_transition(transitions, ACTION_FORWARD, true),
		"A diagonal lean holds the roll and pitch actions together")
	_expect(Input.is_action_pressed(ACTION_LEFT) and Input.is_action_pressed(ACTION_FORWARD),
		"Both axis actions stay pressed on the same frame")
	source.gravity_by_pad[0] = _gravity_for(0.0)
	transitions = runtime.poll()
	_expect(_has_transition(transitions, ACTION_LEFT, false)
		and _has_transition(transitions, ACTION_FORWARD, false),
		"Returning to neutral releases both axis actions")
	runtime.reset()


func _check_invert_and_switch() -> void:
	var source := FakeTiltSource.new()
	var runtime := _runtime_for(source, true)
	_calibrate(runtime)
	source.gravity_by_pad[0] = _gravity_for(GamepadTilt.ENTER_DEGREES + 5.0)
	_expect(_has_transition(runtime.poll(), ACTION_RIGHT, true),
		"Invert swaps the left roll to the right assignment")
	source.gravity_by_pad[0] = _gravity_for(-GamepadTilt.ENTER_DEGREES - 5.0)
	var transitions := runtime.poll()
	_expect(_has_transition(transitions, ACTION_RIGHT, false)
		and _has_transition(transitions, ACTION_LEFT, true),
		"A direct switch releases the previous action before pressing the next")
	_expect(transitions.size() == 2 and not bool(transitions[0].pressed),
		"The release comes first so the two actions never overlap")
	source.gravity_by_pad[0] = _gravity_for_pitch(GamepadTilt.ENTER_DEGREES + 5.0)
	_expect(_has_transition(runtime.poll(), ACTION_FORWARD, true),
		"Invert leaves the forward pitch unchanged")
	runtime.reset()


func _check_suspend_and_capture_rearm() -> void:
	var source := FakeTiltSource.new()
	var runtime := _runtime_for(source, false)
	_calibrate(runtime)
	source.gravity_by_pad[0] = _gravity_for(GamepadTilt.ENTER_DEGREES + 5.0)
	runtime.poll()
	_expect(Input.is_action_pressed(ACTION_LEFT), "The action is held before the pause")

	runtime.set_suspended(true)
	_expect(not Input.is_action_pressed(ACTION_LEFT), "Suspending releases the held action")
	_expect(not source.enabled.get(0, false), "Suspending disables the sensors")
	_expect(runtime.poll().is_empty(), "A suspended runtime injects nothing")
	runtime.set_suspended(false)
	_expect(runtime.poll().is_empty(),
		"Resuming with the pad still tilted re-engages nothing")
	_expect(not Input.is_action_pressed(ACTION_LEFT), "Nothing is pressed after the resume")
	source.gravity_by_pad[0] = _gravity_for(0.0)
	runtime.poll()
	source.gravity_by_pad[0] = _gravity_for(GamepadTilt.ENTER_DEGREES + 5.0)
	_expect(_has_transition(runtime.poll(), ACTION_LEFT, true),
		"Once back through neutral, the tilt engages again")

	runtime.set_capture_active(true)
	_expect(not Input.is_action_pressed(ACTION_LEFT), "Starting a capture releases the action")
	_expect(runtime.poll().is_empty(), "No tilt is injected during a capture")
	runtime.set_capture_active(false)
	_expect(runtime.poll().is_empty(),
		"The capture gate stays closed until the pad is neutral")
	source.gravity_by_pad[0] = _gravity_for(0.0)
	runtime.poll()
	source.gravity_by_pad[0] = _gravity_for(-GamepadTilt.ENTER_DEGREES - 5.0)
	_expect(_has_transition(runtime.poll(), ACTION_RIGHT, true),
		"The capture gate reopens after a neutral frame")
	runtime.reset()


## Pause and capture suspend both axes; a pad still tilted during the pause must
## not re-engage on resume.
func _check_pitch_suspend() -> void:
	var source := FakeTiltSource.new()
	var runtime := _runtime_for(source, false)
	_calibrate(runtime)
	source.gravity_by_pad[0] = _gravity_for_pitch(GamepadTilt.ENTER_DEGREES + 5.0)
	runtime.poll()
	_expect(Input.is_action_pressed(ACTION_FORWARD), "The forward action is held before the pause")
	runtime.set_suspended(true)
	_expect(not Input.is_action_pressed(ACTION_FORWARD),
		"Suspending releases the held pitch action")
	runtime.set_suspended(false)
	_expect(runtime.poll().is_empty(), "Resuming tilted re-engages no pitch action")
	source.gravity_by_pad[0] = _gravity_for_pitch(0.0)
	runtime.poll()
	source.gravity_by_pad[0] = _gravity_for_pitch(GamepadTilt.ENTER_DEGREES + 5.0)
	_expect(_has_transition(runtime.poll(), ACTION_FORWARD, true),
		"The pitch latch re-arms after a neutral frame")
	runtime.reset()


func _check_sensor_gate() -> void:
	var source := FakeTiltSource.new()
	source.sensor_pads[0] = false
	var runtime := _runtime_for(source, false)
	for frame in 60:
		runtime.poll()
	_expect(not source.enabled.get(0, false),
		"A pad without motion sensors is never enabled")
	_expect(not Input.is_action_pressed(ACTION_LEFT), "A pad without sensors injects nothing")
	runtime.reset()

	var empty := FakeTiltSource.new()
	var unassigned := GamepadTiltRuntime.new(empty)
	unassigned.configure(GamepadTilt.defaults())
	for frame in 10:
		unassigned.poll()
	_expect(not empty.enabled.get(0, false), "No assignment keeps the sensors off")
	unassigned.reset()


func _check_disconnect() -> void:
	var source := FakeTiltSource.new()
	var runtime := _runtime_for(source, false)
	_calibrate(runtime)
	source.gravity_by_pad[0] = _gravity_for(GamepadTilt.ENTER_DEGREES + 5.0)
	runtime.poll()
	source.connected = []
	runtime.poll()
	_expect(not Input.is_action_pressed(ACTION_LEFT),
		"A disconnect releases the held action")
	_expect(not source.enabled.get(0, false), "A disconnect disables the sensors")
	runtime.reset()


func _check_mixed_source_release() -> void:
	InputMap.action_add_event(ACTION_PAD, _button(JOY_BUTTON_A, true))
	var source := FakeTiltSource.new()
	var runtime := GamepadTiltRuntime.new(source)
	runtime.configure({GamepadTilt.KEY_LEFT_ACTION: ACTION_PAD})
	_calibrate(runtime)

	_dispatch(_button(JOY_BUTTON_A, true))
	_expect(Input.is_action_pressed(ACTION_PAD), "The real binding path presses the action")
	source.gravity_by_pad[0] = _gravity_for(GamepadTilt.ENTER_DEGREES + 5.0)
	_expect(_has_transition(runtime.poll(), ACTION_PAD, true),
		"The tilt presses the same action on its own device")
	source.gravity_by_pad[0] = _gravity_for(0.0)
	runtime.poll()
	_expect(Input.is_action_pressed(ACTION_PAD),
		"Releasing the tilt never releases the physically held pad button")
	_dispatch(_button(JOY_BUTTON_A, false))
	_expect(not Input.is_action_pressed(ACTION_PAD), "Releasing the pad ends the action")

	# Inverse order: the pad is released while the tilt still holds the action.
	_dispatch(_button(JOY_BUTTON_A, true))
	source.gravity_by_pad[0] = _gravity_for(GamepadTilt.ENTER_DEGREES + 5.0)
	runtime.poll()
	_dispatch(_button(JOY_BUTTON_A, false))
	_expect(Input.is_action_pressed(ACTION_PAD),
		"Releasing the pad never releases an action the tilt still holds")
	source.gravity_by_pad[0] = _gravity_for(0.0)
	runtime.poll()
	_expect(not Input.is_action_pressed(ACTION_PAD), "The tilt release ends the action")
	runtime.reset()
	InputMap.action_erase_event(ACTION_PAD, InputMap.action_get_events(ACTION_PAD)[0])


# --- Preferences -------------------------------------------------------------

func _check_persistence() -> void:
	var result := _preferences.set_tilt_action(GamepadTilt.DIRECTION_LEFT, ACTION_LEFT)
	_expect(result.ok and _preferences.tilt_action(GamepadTilt.DIRECTION_LEFT) == ACTION_LEFT,
		"The preferences apply the tilt assignment")
	_expect(_preferences.tilt().get(GamepadTilt.KEY_LEFT_ACTION) == ACTION_LEFT,
		"The preferences expose the stored tilt")
	var forward := _preferences.set_tilt_action(GamepadTilt.DIRECTION_FORWARD, ACTION_FORWARD)
	_expect(forward.ok and _preferences.tilt_action(GamepadTilt.DIRECTION_FORWARD) == ACTION_FORWARD,
		"The preferences apply a pitch assignment")
	var backward := _preferences.set_tilt_action(GamepadTilt.DIRECTION_BACKWARD, ACTION_BACKWARD)
	_expect(backward.ok and _preferences.tilt_action(GamepadTilt.DIRECTION_BACKWARD) == ACTION_BACKWARD,
		"The preferences apply the opposite pitch assignment")
	var quick := _preferences.set_tilt_action(GamepadTilt.DIRECTION_RIGHT, ACTION_LEFT)
	_expect(not quick.ok, "The preferences refuse the same action on both sides")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PREFERENCES_PATH))
	_expect(parsed is Dictionary
		and parsed.get("tilt", {}).get("left_action") == String(ACTION_LEFT)
		and parsed.get("tilt", {}).get("forward_action") == String(ACTION_FORWARD),
		"The roll and pitch assignments are written to preferences.json")
	_preferences.reset_tilt()
	_expect(_preferences.tilt_action(GamepadTilt.DIRECTION_LEFT).is_empty()
		and _preferences.tilt_action(GamepadTilt.DIRECTION_FORWARD).is_empty(),
		"Resetting the tilt clears all four directions")
	_preferences.set_tilt_action(GamepadTilt.DIRECTION_RIGHT, ACTION_RIGHT)
	_preferences.set_tilt_action(GamepadTilt.DIRECTION_BACKWARD, ACTION_BACKWARD)
	_preferences.reset_gamepad()
	_expect(_preferences.tilt_action(GamepadTilt.DIRECTION_RIGHT).is_empty()
		and _preferences.tilt_action(GamepadTilt.DIRECTION_BACKWARD).is_empty(),
		"The gamepad reset clears every tilt assignment")


# --- Helpers -----------------------------------------------------------------

func _runtime_for(source: GamepadTiltSource, invert: bool) -> GamepadTiltRuntime:
	var runtime := GamepadTiltRuntime.new(source)
	var config := {
		GamepadTilt.KEY_LEFT_ACTION: ACTION_LEFT,
		GamepadTilt.KEY_RIGHT_ACTION: ACTION_RIGHT,
		GamepadTilt.KEY_FORWARD_ACTION: ACTION_FORWARD,
		GamepadTilt.KEY_BACKWARD_ACTION: ACTION_BACKWARD,
		GamepadTilt.KEY_INVERT: invert,
	}
	runtime.configure(config)
	return runtime


func _pump(runtime: GamepadTiltRuntime, frames: int) -> void:
	for frame in frames:
		runtime.poll()


## Learns the neutral reference and lets the latch arm: a real session polls a
## level pad every frame, so the extra frame is the neutral one that arms.
func _calibrate(runtime: GamepadTiltRuntime) -> void:
	_pump(runtime, GamepadTilt.NEUTRAL_SAMPLES + 1)


## Gravity in the pad frame for a left-edge-down roll of [param degrees].
## Godot documents +X as the pad's left side and the accelerometer gravity as
## pointing up (negative Y), so a left-edge-down roll puts gravity on -X.
func _gravity_for(degrees: float) -> Vector3:
	var radians := deg_to_rad(degrees)
	return Vector3(-sin(radians), -cos(radians), 0.0) * GRAVITY


## Gravity in the pad frame for a forward pitch of [param degrees], positive when
## the top of the pad is tilted away from the player (+Z is farther).
func _gravity_for_pitch(degrees: float) -> Vector3:
	var radians := deg_to_rad(degrees)
	return Vector3(0.0, -cos(radians), sin(radians)) * GRAVITY


func _combined_gravity(roll_degrees: float, pitch_degrees: float) -> Vector3:
	var roll := deg_to_rad(roll_degrees)
	var pitch := deg_to_rad(pitch_degrees)
	return Vector3(-sin(roll) * cos(pitch), -cos(roll) * cos(pitch), sin(pitch)) * GRAVITY


func _has_transition(transitions: Array, action: StringName, pressed: bool) -> bool:
	for transition: Dictionary in transitions:
		if StringName(transition.get("action", &"")) == action \
				and bool(transition.get("pressed", false)) == pressed:
			return true
	return false


func _button(index: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = pressed
	event.device = 0
	return event


func _dispatch(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _register_actions() -> void:
	_erase_actions()
	for action: StringName in [ACTION_LEFT, ACTION_RIGHT, ACTION_FORWARD, ACTION_BACKWARD, ACTION_PAD]:
		InputMap.add_action(action)


func _erase_actions() -> void:
	for action: StringName in [ACTION_LEFT, ACTION_RIGHT, ACTION_FORWARD, ACTION_BACKWARD, ACTION_PAD]:
		if InputMap.has_action(action):
			InputMap.erase_action(action)


func _prepare_preferences() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFERENCES_PATH))
	_preferences = root.get_node("Preferences") as PlayerPreferences
	_preferences.path = PREFERENCES_PATH
	_preferences.reset_tilt()
	_preferences.reset_gamepad()


func _cleanup() -> void:
	if _preferences != null:
		_preferences.reset_tilt()
		_preferences.reset_gamepad()
		for action: StringName in [ACTION_LEFT, ACTION_RIGHT, ACTION_FORWARD, ACTION_BACKWARD, ACTION_PAD]:
			Input.action_release(action)
	_erase_actions()
	InputBindings.restore_defaults()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFERENCES_PATH))


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)
	return condition
