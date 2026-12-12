extends SceneTree

## Gamepad conditioning: dead zones, curve, per-stage look speed, per-zoom
## horizontal/vertical scales, the optional acceleration and sustained boost
## stages, the movement dead zone, the opt-in stick sprint and the aim-assist
## policy, plus their persistence in the player preferences.

const PREFERENCES_PATH: String = "user://__gamepad_test.json"

var _preferences: PlayerPreferences
var _passes := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func():
		printerr("gamepad_settings_test timed out.")
		quit(1))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFERENCES_PATH))
	_preferences = root.get_node_or_null("Preferences") as PlayerPreferences
	if _preferences == null:
		printerr("FAIL: Preferences autoload is registered")
		quit(1)
		return
	_preferences.path = PREFERENCES_PATH

	_check_dead_zone()
	_check_curve()
	_check_axis_scales()
	_check_time_stages()
	_check_look_speeds()
	_check_stick_sprint()
	_check_stick_sprint_clamping()
	await _check_no_hidden_slowdown()
	await _check_axis_scale_and_movement()
	await _check_stick_sprint_seam()
	_check_clamping()
	_check_persistence()
	_check_legacy_data()
	_check_gamepad_rebinding()
	_check_multi_event_survives_a_save()
	_check_inventory_binding_migration()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFERENCES_PATH))
	print("Gamepad settings: %d passed, %d failed." % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _check_dead_zone() -> void:
	var settings := GamepadSettings.new()
	settings.set_value(&"deadzone_inner", 0.2)
	settings.set_value(&"deadzone_outer", 0.9)
	_expect(is_zero_approx(settings.response(0.0)),
		"A centred stick produces no look rate")
	_expect(is_zero_approx(settings.response(0.19)),
		"A deflection inside the inner dead zone produces no look rate")
	_expect(settings.response(0.5) > 0.0 and settings.response(0.5) < 1.0,
		"A mid deflection produces a partial look rate")
	_expect(is_equal_approx(absf(settings.response(1.0)), 1.0),
		"Full deflection reaches the full look rate")
	_expect(is_equal_approx(absf(settings.response(-1.0)), 1.0),
		"A full deflection in reverse also reaches the full rate")
	_expect(settings.response(0.6) > settings.response(0.4),
		"The response is monotonic over the travel")


func _check_curve() -> void:
	var linear := GamepadSettings.new()
	linear.set_value(&"deadzone_inner", 0.1)
	linear.set_value(&"deadzone_outer", 0.9)
	linear.set_value(&"curve", 1.0)
	var bent := GamepadSettings.new()
	bent.set_value(&"deadzone_inner", 0.1)
	bent.set_value(&"deadzone_outer", 0.9)
	bent.set_value(&"curve", 2.5)
	_expect(bent.response(0.5) < linear.response(0.5),
		"A bent curve slows the middle of the travel")
	_expect(is_equal_approx(absf(bent.response(1.0)), 1.0),
		"The curve still reaches full speed at the edge")


func _check_axis_scales() -> void:
	var settings := GamepadSettings.new()
	for stage in GamepadSettings.AIM_STAGES:
		_expect(is_equal_approx(settings.axis_scale(stage, true), 1.0)
			and is_equal_approx(settings.axis_scale(stage, false), 1.0),
			"Axis scales are neutral at their defaults (%s)" % stage)
	settings.set_value(&"look_scale_ads_y", 0.5)
	_expect(is_equal_approx(settings.axis_scale(&"ads", false), 0.5)
		and is_equal_approx(settings.axis_scale(&"ads", true), 1.0)
		and is_equal_approx(settings.axis_scale(&"hip", false), 1.0),
		"A vertical scale only narrows the vertical axis of its zoom stage")
	_expect(is_equal_approx(settings.axis_scale(&"scoped", false), 1.0),
		"An unknown stage falls back to the hip scale")


func _check_time_stages() -> void:
	var neutral := GamepadSettings.new()
	_expect(is_equal_approx(neutral.time_gain(0.0, 0.0), 1.0)
		and is_equal_approx(neutral.time_gain(1.0, 1.0), 1.0),
		"Acceleration and boost are neutral at their defaults")
	var accelerated := GamepadSettings.new()
	accelerated.set_value(&"look_acceleration_enabled", true)
	accelerated.set_value(&"look_acceleration_floor", 0.4)
	accelerated.set_value(&"look_acceleration_ramp", 0.2)
	_expect(is_equal_approx(accelerated.time_gain(0.0, 0.0), 0.4),
		"Acceleration starts at its floor")
	_expect(is_equal_approx(accelerated.time_gain(0.1, 0.0), 0.7),
		"Acceleration ramps towards the full gain")
	_expect(is_equal_approx(accelerated.time_gain(0.2, 0.0), 1.0)
		and is_equal_approx(accelerated.time_gain(2.0, 0.0), 1.0),
		"Acceleration reaches and holds the full gain")
	var boosted := GamepadSettings.new()
	boosted.set_value(&"look_boost_multiplier", 1.5)
	boosted.set_value(&"look_boost_delay", 0.2)
	boosted.set_value(&"look_boost_ramp", 0.2)
	_expect(is_equal_approx(boosted.time_gain(0.0, 0.1), 1.0)
		and is_equal_approx(boosted.time_gain(0.0, 0.2), 1.0),
		"The boost waits for its delay")
	_expect(is_equal_approx(boosted.time_gain(0.0, 0.3), 1.25),
		"The boost ramps after the delay")
	_expect(is_equal_approx(boosted.time_gain(0.0, 0.4), 1.5)
		and is_equal_approx(boosted.time_gain(0.0, 5.0), 1.5),
		"The boost caps at its multiplier")


func _check_look_speeds() -> void:
	var settings := GamepadSettings.new()
	var hip := settings.look_rate(&"hip")
	var ads := settings.look_rate(&"ads")
	_expect(hip > ads, "Look speed narrows when aiming (hip %.0f > ads %.0f deg/s)"
		% [rad_to_deg(hip), rad_to_deg(ads)])
	var custom := GamepadSettings.new()
	custom.set_value(&"look_speed_ads", 200.0)
	_expect(is_equal_approx(rad_to_deg(custom.look_rate(&"ads")), 200.0),
		"A custom stage speed is applied")


## The former "aim assist" only damped partial deflections whatever the target:
## a hidden slowdown. The stick must turn at exactly response × stage speed.
func _check_no_hidden_slowdown() -> void:
	var body := (load("res://player/fps_player.tscn") as PackedScene).instantiate() as FpsController
	root.add_child(body)
	var controls := LocalFpsInput.new()
	controls.name = "LocalInput"
	body.add_child(controls)
	await process_frame
	controls.activate()
	var axis := InputEventJoypadMotion.new()
	axis.axis = JOY_AXIS_RIGHT_X
	axis.axis_value = 0.6
	Input.parse_input_event(axis)
	await physics_frame
	var before := body.global_rotation.y
	await physics_frame
	var turned := absf(angle_difference(before, body.global_rotation.y))
	var expected := _preferences.gamepad.response(0.6) * _preferences.gamepad.look_rate(&"hip") \
		/ Engine.physics_ticks_per_second
	_expect(is_equal_approx(snappedf(turned, 0.0001), snappedf(expected, 0.0001)),
		"A partial stick deflection turns at response × look speed (%.5f vs %.5f rad)" % [turned, expected])
	axis.axis_value = 0.0
	Input.parse_input_event(axis)
	_expect(not GamepadSettings.DEFAULTS.has(&"aim_assist"),
		"No aim-assist setting is offered while no target-based assist exists")
	controls.set_capture(false)
	body.queue_free()


func _check_axis_scale_and_movement() -> void:
	var body := (load("res://player/fps_player.tscn") as PackedScene).instantiate() as FpsController
	root.add_child(body)
	var controls := LocalFpsInput.new()
	controls.name = "LocalInput"
	body.add_child(controls)
	await process_frame
	controls.activate()
	var look := InputEventJoypadMotion.new()
	look.axis = JOY_AXIS_RIGHT_X
	look.axis_value = 0.6
	Input.parse_input_event(look)
	await physics_frame
	var full_turn := await _measure_turn(body)
	_preferences.set_gamepad_value(&"look_scale_hip_x", 0.5)
	await physics_frame
	var half_turn := await _measure_turn(body)
	_expect(is_equal_approx(snappedf(half_turn, 0.0001), snappedf(full_turn * 0.5, 0.0001)),
		"A half horizontal scale halves the turn of its zoom stage (%.5f vs %.5f rad)"
		% [half_turn, full_turn * 0.5])
	_preferences.set_gamepad_value(&"look_scale_hip_x", 1.0)
	look.axis_value = 0.0
	Input.parse_input_event(look)
	await physics_frame

	var move := InputEventJoypadMotion.new()
	move.axis = JOY_AXIS_LEFT_X
	move.axis_value = 0.5
	Input.parse_input_event(move)
	await physics_frame
	_preferences.set_gamepad_value(&"movement_deadzone", 0.8)
	await physics_frame
	_expect(body._input_direction.is_zero_approx(),
		"A movement dead zone above the deflection cancels the move intent")
	_preferences.set_gamepad_value(&"movement_deadzone", 0.2)
	await physics_frame
	_expect(is_equal_approx(body._input_direction.length(), 0.375),
		"The default movement dead zone passes the same deflection (%.3f)"
		% body._input_direction.length())
	move.axis_value = 0.0
	Input.parse_input_event(move)
	await physics_frame
	controls.set_capture(false)
	body.queue_free()


func _measure_turn(body: FpsController) -> float:
	var before := body.global_rotation.y
	await physics_frame
	return absf(angle_difference(before, body.global_rotation.y))


## The opt-in stick sprint: the model threshold, the shipped default that keeps
## the sprint on its button, and the pad source that excludes the keyboard.
func _check_stick_sprint() -> void:
	_expect(not GamepadSettings.new().sprint_from_stick(1.0),
		"The stick sprint is off at its default, so an untouched profile never sprints")
	_expect(GamepadSettings.DEFAULTS[&"sprint_stick_enabled"] == false,
		"The shipped default keeps the sprint on its button")
	var settings := GamepadSettings.new()
	settings.set_value(&"sprint_stick_enabled", true)
	settings.set_value(&"sprint_stick_threshold", 0.75)
	_expect(not settings.sprint_from_stick(0.749) and settings.sprint_from_stick(0.75),
		"The stored threshold is the forward travel that starts the sprint")
	settings.set_value(&"sprint_stick_enabled", false)
	_expect(not settings.sprint_from_stick(1.0),
		"Switching the stick sprint off leaves the button as the only trigger")


func _check_stick_sprint_clamping() -> void:
	var settings := GamepadSettings.new()
	var floor_value: float = GamepadSettings.RANGES[&"sprint_stick_threshold"].x
	var top: float = GamepadSettings.RANGES[&"sprint_stick_threshold"].y
	settings.set_value(&"sprint_stick_threshold", 5.0)
	_expect(is_equal_approx(float(settings.get_value(&"sprint_stick_threshold")), top),
		"An out-of-range sprint threshold is clamped to %s" % top)
	settings.set_value(&"sprint_stick_threshold", 0.0)
	_expect(is_equal_approx(float(settings.get_value(&"sprint_stick_threshold")), floor_value),
		"A sprint threshold below its floor is clamped to %s" % floor_value)
	settings.set_value(&"sprint_stick_enabled", 1)
	_expect(settings.get_value(&"sprint_stick_enabled") == false,
		"A non-boolean opt-in falls back to off")


## Seam: the pad starts the sprint without the button, a partial deflection
## walks, a keyboard forward input never sprints, a lateral stick event cannot
## fake a forward one, and the sprint button still works. The body keeps its own
## sprint eligibility either way.
func _check_stick_sprint_seam() -> void:
	var body := (load("res://player/fps_player.tscn") as PackedScene).instantiate() as FpsController
	root.add_child(body)
	var controls := LocalFpsInput.new()
	controls.name = "LocalInput"
	body.add_child(controls)
	await process_frame
	controls.activate()
	_preferences.reset_gamepad()

	var stick := InputEventJoypadMotion.new()
	stick.device = 0
	stick.axis = JOY_AXIS_LEFT_Y
	stick.axis_value = -0.95
	Input.parse_input_event(stick)
	await _settle_input()
	_expect(not body._sprinting,
		"A forward stick does not sprint while the stick sprint stays disabled")

	_preferences.set_gamepad_value(&"sprint_stick_enabled", true)
	_preferences.set_gamepad_value(&"sprint_stick_threshold", 0.75)
	await _settle_input()
	_expect(body._sprinting,
		"A pad stick forward past the threshold starts the sprint without the button")

	stick.axis_value = -0.5
	Input.parse_input_event(stick)
	await _settle_input()
	_expect(not body._sprinting, "A pad stick forward below the threshold walks")

	# A threshold under the movement dead zone must not sprint in place for free.
	_preferences.set_gamepad_value(&"sprint_stick_threshold", 0.35)
	_preferences.set_gamepad_value(&"movement_deadzone", 0.8)
	await _settle_input()
	_expect(not body._sprinting,
		"A stick the movement dead zone keeps still never sprints in place")
	_preferences.set_gamepad_value(&"sprint_stick_threshold", 0.75)
	_preferences.set_gamepad_value(&"movement_deadzone", 0.2)

	stick.axis_value = 0.0
	Input.parse_input_event(stick)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	await _settle_input()
	_expect(not body._sprinting,
		"A keyboard forward input never triggers the pad stick sprint")

	# The key still holds the forward action: a sideways stick event must not be
	# mistaken for a forward one.
	var lateral := InputEventJoypadMotion.new()
	lateral.device = 0
	lateral.axis = JOY_AXIS_LEFT_X
	lateral.axis_value = -0.95
	Input.parse_input_event(lateral)
	await _settle_input()
	_expect(not body._sprinting,
		"A lateral stick event cannot fake a forward stick while a key holds the forward action")

	stick.axis_value = -0.95
	Input.parse_input_event(stick)
	await _settle_input()
	_expect(body._sprinting,
		"A genuine pad stick forward sprints even while a key holds the same action")

	key.pressed = false
	Input.parse_input_event(key)
	await _settle_input()
	_expect(body._sprinting,
		"Releasing the key does not stop the sprint of a stick still held forward")

	stick.axis_value = 0.0
	Input.parse_input_event(stick)
	lateral.axis_value = 0.0
	Input.parse_input_event(lateral)
	await _settle_input()

	Input.action_press(&"sprint")
	await _settle_input()
	_expect(body._sprinting, "The sprint button still works with the stick sprint enabled")
	Input.action_release(&"sprint")
	await _settle_input()
	controls.set_capture(false)
	_preferences.reset_gamepad()
	body.queue_free()


## The input node samples one physics tick after the body it feeds, so a source
## change needs three ticks before the body's sprint flag reflects it.
func _settle_input() -> void:
	for _tick in 3:
		await physics_frame


func _check_clamping() -> void:
	var settings := GamepadSettings.new()
	settings.set_value(&"deadzone_inner", 5.0)
	var top: float = GamepadSettings.RANGES[&"deadzone_inner"].y
	# Single-precision storage: compare with the same tolerance Godot uses.
	_expect(is_equal_approx(float(settings.get_value(&"deadzone_inner")), top),
		"An out-of-range dead zone is clamped to %s" % top)
	settings.set_value(&"curve", -3.0)
	_expect(float(settings.get_value(&"curve")) >= 1.0, "A curve below the range is clamped")
	settings.set_value(&"look_scale_hip_x", 0.0)
	_expect(is_equal_approx(settings.axis_scale(&"hip", true), 0.2),
		"An out-of-range axis scale is clamped")
	settings.set_value(&"look_boost_multiplier", 0.5)
	_expect(is_equal_approx(float(settings.get_value(&"look_boost_multiplier")), 1.0),
		"A boost multiplier below 1 is clamped")
	settings.set_value(&"movement_deadzone", 0.95)
	_expect(is_equal_approx(settings.movement_deadzone(), 0.8),
		"An out-of-range movement dead zone is clamped")


func _check_persistence() -> void:
	_preferences.reset_gamepad()
	_preferences.set_gamepad_value(&"deadzone_inner", 0.31)
	_preferences.set_gamepad_value(&"movement_deadzone", 0.27)
	_preferences.set_gamepad_value(&"look_scale_ads_y", 0.75)
	_preferences.set_gamepad_value(&"look_boost_multiplier", 1.5)
	_preferences.set_gamepad_value(&"sprint_stick_enabled", true)
	_preferences.set_gamepad_value(&"sprint_stick_threshold", 0.6)
	var reloaded := PlayerPreferences.new()
	reloaded.path = PREFERENCES_PATH
	# Mirror the autoload boot sequence without touching the display settings.
	reloaded.gamepad.load_data(JsonFile.read_versioned(PREFERENCES_PATH,
		PlayerPreferences.FORMAT_VERSION, PlayerPreferences.LABEL).get("gamepad", {}))
	_expect(is_equal_approx(float(reloaded.gamepad.get_value(&"deadzone_inner")), 0.31),
		"The dead zone survives a restart")
	_expect(is_equal_approx(reloaded.gamepad.movement_deadzone(), 0.27)
		and is_equal_approx(reloaded.gamepad.axis_scale(&"ads", false), 0.75)
		and is_equal_approx(float(reloaded.gamepad.get_value(&"look_boost_multiplier")), 1.5),
		"The advanced tuning survives a restart")
	_expect(bool(reloaded.gamepad.get_value(&"sprint_stick_enabled"))
		and is_equal_approx(float(reloaded.gamepad.get_value(&"sprint_stick_threshold")), 0.6),
		"The opt-in stick sprint and its threshold survive a restart")
	reloaded.free()
	_preferences.reset_gamepad()


## A file saved before the advanced keys existed must keep its tuning and take
## the neutral defaults for everything it does not know.
func _check_legacy_data() -> void:
	var legacy := GamepadSettings.new()
	legacy.load_data({"deadzone_inner": 0.22, "curve": 2.0})
	_expect(is_equal_approx(float(legacy.get_value(&"deadzone_inner")), 0.22)
		and is_equal_approx(float(legacy.get_value(&"curve")), 2.0),
		"A legacy file keeps its existing tuning")
	_expect(is_equal_approx(legacy.movement_deadzone(), 0.2)
		and is_equal_approx(legacy.axis_scale(&"ads", true), 1.0)
		and is_equal_approx(legacy.time_gain(1.0, 1.0), 1.0)
		and not legacy.sprint_from_stick(1.0),
		"New keys default to the neutral feel when a legacy file omits them")
	var stored := legacy.to_data()
	_expect(stored.has("movement_deadzone") and stored.has("look_scale_ads_y")
		and stored.has("look_boost_multiplier"),
		"A saved profile persists the advanced keys")
	_expect(is_equal_approx(float(GamepadSettings.DEFAULTS[&"look_speed_hip"]), 190.0)
		and is_equal_approx(float(GamepadSettings.DEFAULTS[&"deadzone_inner"]), 0.18),
		"The shipped tuning defaults are unchanged")


## The controller must be rebindable from the settings screen: a pad button is
## capturable, described in words, and swapped on a conflict like a key.
func _check_gamepad_rebinding() -> void:
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_Y
	pad.pressed = true
	_expect(InputBindings.is_bindable(pad), "A gamepad button press is bindable")
	_expect(InputBindings.describe(pad) != "\u2014", "A gamepad button has a readable label")
	var trigger := InputEventJoypadMotion.new()
	trigger.axis = JOY_AXIS_TRIGGER_LEFT
	trigger.axis_value = 1.0
	_expect(InputBindings.is_bindable(trigger), "A full trigger pull is bindable")
	var drift := InputEventJoypadMotion.new()
	drift.axis = JOY_AXIS_RIGHT_X
	drift.axis_value = 0.2
	_expect(not InputBindings.is_bindable(drift), "Stick drift is not captured as a binding")
	_expect(InputBindings.same_input(trigger, drift) == false,
		"A different axis is a different binding")

	InputBindings.restore_defaults()
	var keyboard := InputBindings.primary_event(&"melee")
	var device := InputBindings.Device.GAMEPAD
	var previous := InputBindings.primary_event(&"melee", device)
	var displaced := InputBindings.rebind(&"melee", pad)
	_expect(InputBindings.primary_event(&"melee", device).button_index == JOY_BUTTON_Y,
		"Rebinding melee to a gamepad button applies it")
	_expect(displaced == &"" or InputBindings.primary_event(displaced, device) != null,
		"A conflicting action keeps a binding after the swap")
	InputBindings.restore_defaults()
	_expect(InputBindings.same_input(previous, InputBindings.primary_event(&"melee", device)),
		"Restoring the defaults drops the gamepad override")
	_expect(InputBindings.same_input(keyboard, InputBindings.primary_event(&"melee")),
		"Rebinding a gamepad leaves the keyboard/mouse event alone")


## Regression: capture_defaults used to store only the first event, so saving and
## reloading dropped the gamepad trigger of an action that also has a mouse one.
func _check_multi_event_survives_a_save() -> void:
	InputBindings.restore_defaults()
	var before := InputBindings.action_events(&"fire").size()
	var defaults := InputBindings.capture_defaults()
	_preferences.path = PREFERENCES_PATH
	_preferences.save()
	InputBindings.apply_custom(defaults)
	_expect(InputBindings.action_events(&"fire").size() == before,
		"Every event of an action survives a save and restore (fire had %d)" % before)
	var has_pad := false
	for event in InputBindings.action_events(&"fire"):
		if event is InputEventJoypadMotion:
			has_pad = true
	_expect(has_pad, "The gamepad trigger of fire survives a save and restore")
	InputBindings.restore_defaults()


func _check_inventory_binding_migration() -> void:
	var device := InputBindings.Device.GAMEPAD
	InputBindings.restore_defaults()
	var camera := InputBindings.primary_event(&"toggle_character_view", device)
	var inventory := InputBindings.primary_event(&"toggle_inventory", device)
	_expect(camera.button_index == JOY_BUTTON_BACK and inventory.button_index == JOY_BUTTON_DPAD_DOWN,
		"Camera retains Select; inventory uses D-pad down")
	_expect(InputBindings.find_owner(inventory, &"toggle_inventory") == &"",
		"Inventory default has no other action owner")
	_expect(InputBindings.find_owner(camera, &"toggle_character_view") == &"",
		"Camera default has no other action owner")
	var old := {"gamepad": {"toggle_inventory": [{"pad_button": int(JOY_BUTTON_BACK)}]}}
	InputBindings.apply_custom(old)
	_expect(InputBindings.same_input(inventory, InputBindings.primary_event(&"toggle_inventory", device)),
		"Legacy duplicate inventory binding recovers to D-pad down")
	_expect(InputBindings.same_input(camera, InputBindings.primary_event(&"toggle_character_view", device)),
		"Legacy duplicate preserves camera")
	InputBindings.restore_defaults()
	InputBindings.apply_custom({"gamepad": {"toggle_inventory": [{"pad_button": int(JOY_BUTTON_BACK)}],
		"toggle_character_view": [{"pad_button": int(JOY_BUTTON_DPAD_DOWN)}]}})
	_expect(InputBindings.same_input(camera, InputBindings.primary_event(&"toggle_inventory", device))
		and InputBindings.same_input(inventory, InputBindings.primary_event(&"toggle_character_view", device)),
		"Intentional custom swap is preserved")
	InputBindings.restore_defaults()
	InputBindings.apply_custom({"gamepad": {"toggle_inventory": [],
		"reload": [{"pad_button": int(JOY_BUTTON_DPAD_DOWN)}]}})
	_expect(InputBindings.primary_event(&"toggle_inventory", device) == null,
		"Explicitly unbound inventory stays unbound")
	InputBindings.restore_defaults()
	InputBindings.apply_custom({"gamepad": {"reload": [{"pad_button": int(JOY_BUTTON_DPAD_DOWN)}]}})
	_expect(InputBindings.primary_event(&"toggle_inventory", device) == null
		and InputBindings.same_input(inventory, InputBindings.primary_event(&"reload", device)),
		"Existing custom gameplay binding wins over new inventory default")
	InputBindings.restore_defaults()
	InputBindings.apply_custom({"gamepad": {"toggle_inventory": [{"pad_button": int(JOY_BUTTON_BACK)}],
		"reload": [{"pad_button": int(JOY_BUTTON_DPAD_DOWN)}]}})
	_expect(InputBindings.primary_event(&"toggle_inventory", device) == null,
		"Legacy duplicate cannot steal an occupied recovery button")
	InputBindings.restore_defaults()
	InputBindings.apply_custom({"keyboard_mouse": {"reload": [{"key": int(KEY_E)}]}})
	_expect(InputBindings.primary_event(&"interact") == null
		and InputBindings.primary_event(&"reload").physical_keycode == KEY_E,
		"Existing keyboard gameplay binding wins over new interact default")
	InputBindings.restore_defaults()


func _expect(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)
