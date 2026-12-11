extends SceneTree

## Gamepad conditioning: dead zones, curve, per-stage look speed and the
## aim-assist policy, plus their persistence in the player preferences.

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
	_check_look_speeds()
	await _check_no_hidden_slowdown()
	_check_clamping()
	_check_persistence()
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


func _check_clamping() -> void:
	var settings := GamepadSettings.new()
	settings.set_value(&"deadzone_inner", 5.0)
	var top: float = GamepadSettings.RANGES[&"deadzone_inner"].y
	# Single-precision storage: compare with the same tolerance Godot uses.
	_expect(is_equal_approx(float(settings.get_value(&"deadzone_inner")), top),
		"An out-of-range dead zone is clamped to %s" % top)
	settings.set_value(&"curve", -3.0)
	_expect(float(settings.get_value(&"curve")) >= 1.0, "A curve below the range is clamped")


func _check_persistence() -> void:
	_preferences.reset_gamepad()
	_preferences.set_gamepad_value(&"deadzone_inner", 0.31)
	var reloaded := PlayerPreferences.new()
	reloaded.path = PREFERENCES_PATH
	# Mirror the autoload boot sequence without touching the display settings.
	reloaded.gamepad.load_data(JsonFile.read_versioned(PREFERENCES_PATH,
		PlayerPreferences.FORMAT_VERSION, PlayerPreferences.LABEL).get("gamepad", {}))
	_expect(is_equal_approx(float(reloaded.gamepad.get_value(&"deadzone_inner")), 0.31),
		"The dead zone survives a restart")
	reloaded.free()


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
