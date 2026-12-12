class_name PlayerPreferences
extends Node

## Player-facing preferences: display, audio and controls, saved per user.
##
## Registered as the "Preferences" autoload.
## WHY: the window mode, the audio buses and the key bindings must be applied at
## boot, before any lab scene, and survive scene changes between the menu, the
## labs and the multiplayer session. Sensitivity, ADS scale, field of view and
## camera view are player preferences applied to every local avatar; the F1
## calibration (MovementSettingsStore) only owns movement and weapon tuning.

signal changed(section: StringName, key: StringName)

const DEFAULT_PATH: String = "user://preferences.json"
## Tests override this project setting to isolate user:// writes.
const PATH_SETTING: String = "preferences/path"
const INVERT_LOOK_SETTING: String = "input/invert_look_y"
## v3 moved sensitivity and field of view out of the F1 calibration file.
const FORMAT_VERSION: int = 4
const CROSSHAIR_SECTION: StringName = &"crosshair"
const HUD_SECTION: StringName = &"hud"
const CHORDS_SECTION: StringName = &"chords"
const TILT_SECTION: StringName = &"tilt"
const HUD_MODEL := preload("res://systems/settings/hud_preferences.gd")
const CAMERA_VIEWS: Array[StringName] = [&"first_person", &"third_person"]
const LEAN_MODES: Array[StringName] = [&"manual", &"context", &"shared"]
const LEAN_ACTIVATIONS: Array[StringName] = [&"hold", &"toggle"]
const LEAN_AUTO_CONDITIONS: Array[StringName] = [&"ads", &"armed", &"always"]
const LEAN_AUTO_DIRECTIONS: Array[StringName] = [&"shoulder", &"movement", &"smart"]
const VIEW_RANGES := {
	&"mouse_sensitivity": Vector2(0.01, 1.0),
	&"ads_sensitivity": Vector2(0.1, 2.0),
	&"base_fov": Vector2(55.0, 110.0),
	&"lean_long_press": Vector2(0.15, 0.60),
	&"lean_auto_distance": Vector2(0.25, 1.20),
	&"lean_auto_delay": Vector2(0.0, 0.50),
}
const LABEL: String = "Player preferences"
## A slider emits a value per step; one write after the movement settles.
const SAVE_DEBOUNCE_SECONDS: float = 0.4

const WINDOW_MODES: Array[StringName] = [&"windowed", &"borderless", &"fullscreen"]
const VSYNC_MODES: Array[StringName] = [&"on", &"adaptive", &"off"]
const FRAME_LIMITS: Array[int] = [0, 30, 60, 120, 144, 165, 240]
const MSAA_LEVELS: Array[int] = [0, 2, 4]
## Only buses with players; Interface and Music return with their sounds.
const AUDIO_BUSES: Array[StringName] = [&"Master", &"Effects"]
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(2560, 1440), Vector2i(3840, 2160),
]

const DEFAULTS := {
	&"display": {
		&"window_mode": &"windowed", &"resolution": Vector2i(1600, 900), &"vsync": &"on",
		&"max_fps": 0, &"render_scale": 1.0, &"msaa": 0,
	},
	&"audio": {&"Master": 0.8, &"Effects": 1.0},
	&"controls": {&"invert_y": false},
	&"view": {
		&"mouse_sensitivity": 0.12, &"ads_sensitivity": 1.0, &"base_fov": 75.0,
		&"camera_view": &"first_person", &"cover_indicator": true,
		&"immersive_roll": true,
		&"lean_mode": &"shared", &"lean_activation": &"hold",
		&"lean_long_press": 0.25, &"lean_auto_enabled": false,
		&"lean_auto_condition": &"ads", &"lean_auto_direction": &"shoulder",
		&"lean_auto_distance": 0.65, &"lean_auto_delay": 0.12,
	},
}

var path: String
var _values: Dictionary = {}
var _hud_profile: Dictionary = HUD_MODEL.defaults()
var _hud_profiles: Dictionary = {}
var _crosshair_profile: Dictionary = {}
var _crosshair_profiles: Dictionary = {}
var _chord_data: Dictionary = {}
var _chord_runtime := GamepadChordRuntime.new()
var _tilt_data: Dictionary = {}
var _tilt_runtime := GamepadTiltRuntime.new()
var _window_focused := true
var _default_bindings: Dictionary = {}
## Display values applied but not yet confirmed, mapped to their saved value.
var _unconfirmed_display: Dictionary = {}
var _save_timer: Timer


func _ready() -> void:
	path = String(ProjectSettings.get_setting(PATH_SETTING, ""))
	if path.is_empty():
		path = DEFAULT_PATH
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DEBOUNCE_SECONDS
	_save_timer.timeout.connect(save)
	add_child(_save_timer)
	_default_bindings = InputBindings.capture_defaults()
	_values = DEFAULTS.duplicate(true)
	_load()
	apply_all()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _unhandled_input(event: InputEvent) -> void:
	_chord_runtime.feed(event)
	if event.is_action_pressed(&"toggle_fullscreen"):
		var fullscreen: bool = get_value(&"display", &"window_mode") == &"fullscreen"
		# WHY: F11 is a session toggle; only the settings screen confirms a mode.
		preview_display(&"window_mode", &"windowed" if fullscreen else &"fullscreen")
		get_viewport().set_input_as_handled()


## A modal can consume a raw gamepad release before it reaches _unhandled_input;
## reconciling against the device state keeps a synthesized chord from sticking.
func _process(_delta: float) -> void:
	_chord_runtime.poll_physical_state()
	_tilt_runtime.poll()


func get_value(section: StringName, key: StringName) -> Variant:
	return _values.get(section, {}).get(key, DEFAULTS[section][key])


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_focused = false
			_chord_runtime.reset()
			_sync_tilt_suspension()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_window_focused = true
			_sync_tilt_suspension()
		NOTIFICATION_PAUSED:
			_sync_tilt_suspension()
		NOTIFICATION_UNPAUSED:
			_sync_tilt_suspension()
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_EXIT_TREE:
			_chord_runtime.reset()
			_tilt_runtime.reset()
			flush_pending_save()


## Tilt never injects while the tree is paused or the window is unfocused: the
## runtime releases what it held and stays unarmed until the pad is neutral again.
func _sync_tilt_suspension() -> void:
	var tree := get_tree()
	_tilt_runtime.set_suspended(not _window_focused or (tree != null and tree.paused))


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if not connected:
		_chord_runtime.reset(device)
		_tilt_runtime.device_disconnected(device)


## Writes a debounced change now, e.g. before quitting.
func flush_pending_save() -> void:
	if _save_timer != null and not _save_timer.is_stopped():
		_save_timer.stop()
		save()


func has_pending_save() -> bool:
	return _save_timer != null and not _save_timer.is_stopped()


func _persist(debounced: bool) -> void:
	if debounced and _save_timer != null and _save_timer.is_inside_tree():
		_save_timer.start()
	else:
		flush_pending_save()
		save()


func set_value(section: StringName, key: StringName, value: Variant, debounced := false) -> void:
	if not DEFAULTS.has(section) or not DEFAULTS[section].has(key):
		push_warning("Unknown preference %s/%s." % [section, key])
		return
	_values[section][key] = _sanitised(section, key, value)
	if section == &"display":
		_unconfirmed_display.erase(key)
	_apply(section, key)
	_persist(debounced)
	changed.emit(section, key)


## Applies a display value for this session only; save() keeps writing the
## last confirmed value until confirm_display() is called.
func preview_display(key: StringName, value: Variant) -> void:
	if not DEFAULTS[&"display"].has(key):
		push_warning("Unknown display preference %s." % key)
		return
	if not _unconfirmed_display.has(key):
		_unconfirmed_display[key] = get_value(&"display", key)
	_values[&"display"][key] = _sanitised(&"display", key, value)
	if _values[&"display"][key] == _unconfirmed_display[key]:
		_unconfirmed_display.erase(key)
	_apply(&"display", key)
	changed.emit(&"display", key)


func confirm_display() -> void:
	_unconfirmed_display.clear()
	save()


func revert_display() -> void:
	var restored := _unconfirmed_display.duplicate()
	_unconfirmed_display.clear()
	for key: StringName in restored:
		_values[&"display"][key] = restored[key]
		_apply(&"display", key)
		changed.emit(&"display", key)


## The gamepad conditioning is owned by GamepadSettings but persisted here, so a
## player keeps one settings file whatever the input device.
var gamepad := GamepadSettings.new()


func set_gamepad_value(key: StringName, value: Variant, debounced := false) -> void:
	gamepad.set_value(key, value)
	_persist(debounced)
	changed.emit(&"gamepad", key)


func reset_gamepad() -> void:
	gamepad.load_data(GamepadSettings.DEFAULTS)
	InputBindings.restore_device_defaults(_default_bindings, InputBindings.Device.GAMEPAD)
	_chord_data = {}
	_chord_runtime.configure(_chord_data)
	_tilt_data = GamepadTilt.defaults()
	_tilt_runtime.configure(_tilt_data)
	save()
	changed.emit(&"gamepad", &"")
	changed.emit(CHORDS_SECTION, &"")
	changed.emit(TILT_SECTION, &"")


## Gamepad chords are an alternate activation on an existing InputMap action.
## They are stored apart from the simple bindings: configuring one never
## rewrites InputBindings and never changes project InputMap defaults.

func chord_for(action: StringName) -> Array:
	var sequence: Variant = _chord_data.get(String(action))
	return (sequence as Array).duplicate(true) if sequence is Array else []


func chord_actions() -> Array[StringName]:
	var actions: Array[StringName] = []
	for key: String in _chord_data:
		actions.append(StringName(key))
	return actions


func chords() -> Dictionary:
	return _chord_data.duplicate(true)


## Saves a chord for one action. Returns {ok, errors, conflicts, saved}:
## `ok == false` means nothing was applied or written; conflicts are trigger
## overlaps with unrelated simple bindings and only pass when the caller accepts
## them explicitly with `allow_trigger_overlap`.
func set_chord(action: StringName, primitives: Array, allow_trigger_overlap := false) -> Dictionary:
	var validation := GamepadChordRuntime.validate(
		action, _chord_data, primitives, allow_trigger_overlap)
	if not validation.ok:
		return validation
	var candidate: Dictionary = validation.chords
	return _apply_chords(candidate, action)


func clear_chord(action: StringName) -> Dictionary:
	if not _chord_data.has(String(action)):
		var unchanged := GamepadChordRuntime.empty_edit()
		unchanged.ok = true
		unchanged.saved = true
		return unchanged
	var candidate := _chord_data.duplicate(true)
	candidate.erase(String(action))
	return _apply_chords(candidate, action)


func reset_chords() -> Dictionary:
	return _apply_chords({}, &"")


func begin_chord_capture() -> void:
	_chord_runtime.set_capture_active(true)
	# The capture owns the pad: a tilt never injects during it, and the tilt stays
	# unarmed afterwards until the pad is back to neutral.
	_tilt_runtime.set_capture_active(true)


func end_chord_capture() -> void:
	_chord_runtime.set_capture_active(false)
	_tilt_runtime.set_capture_active(false)


func is_chord_capture_active() -> bool:
	return _chord_runtime.is_capture_active()


func _apply_chords(candidate: Dictionary, action: StringName) -> Dictionary:
	var previous := _chord_data
	_chord_data = candidate
	_chord_runtime.configure(_chord_data)
	var error := save()
	if error != OK:
		_chord_data = previous
		_chord_runtime.configure(_chord_data)
		var failed := GamepadChordRuntime.empty_edit()
		failed.errors.append("Cannot save preferences (error %d)." % error)
		return failed
	var saved := GamepadChordRuntime.empty_edit()
	saved.ok = true
	saved.saved = true
	changed.emit(CHORDS_SECTION, action)
	return saved


func _load_chords(stored: Variant) -> void:
	_chord_data = GamepadChordRuntime.sanitise(stored)
	_chord_runtime.configure(_chord_data)


## Controller tilt is an alternate activation: the assigned action is held while
## the pad is rolled past the threshold and released once it is back at neutral.
## It never rewrites the simple bindings or the chords, so the same action can be
## reached by any of the three paths.

func tilt() -> Dictionary:
	return _tilt_data.duplicate(true)


func tilt_action(direction: StringName) -> StringName:
	return GamepadTilt.action_for(_tilt_data, direction)


## Assigns (or clears with an empty action) one tilt direction. Returns
## {ok, errors, saved, config}: `ok == false` means nothing was applied or written.
func set_tilt_action(direction: StringName, action: StringName) -> Dictionary:
	var validation := GamepadTilt.assign(_tilt_data, direction, action)
	if not validation.ok:
		return validation
	return _apply_tilt(validation.config, direction)


func set_tilt_invert(invert: bool) -> Dictionary:
	return _apply_tilt(GamepadTilt.with_invert(_tilt_data, invert), &"invert")


func reset_tilt() -> Dictionary:
	return _apply_tilt(GamepadTilt.defaults(), &"")


## Best sensor-capable pad, for the settings status line. Play-time ownership of
## the active pad stays in the runtime; this read-only scan only reports.
func motion_sensor_pad() -> int:
	var pads := Input.get_connected_joypads()
	pads.sort()
	for device: int in pads:
		if Input.has_joy_motion_sensors(device):
			return device
	return -1


func tilt_status() -> Dictionary:
	return _tilt_runtime.status()


func _apply_tilt(candidate: Dictionary, key: StringName) -> Dictionary:
	var previous := _tilt_data
	_tilt_data = candidate
	_tilt_runtime.configure(_tilt_data)
	var error := save()
	if error != OK:
		_tilt_data = previous
		_tilt_runtime.configure(_tilt_data)
		return {
			"ok": false,
			"errors": ["Cannot save preferences (error %d)." % error],
			"saved": false,
			"config": _tilt_data.duplicate(true),
		}
	changed.emit(TILT_SECTION, key)
	return {"ok": true, "errors": [], "saved": true, "config": _tilt_data.duplicate(true)}


func _load_tilt(stored: Variant) -> void:
	_tilt_data = GamepadTilt.sanitise(stored)
	_tilt_runtime.configure(_tilt_data)


func rebind(action: StringName, event: InputEvent) -> StringName:
	var displaced := InputBindings.rebind(action, event)
	save()
	changed.emit(&"controls", action)
	return displaced


func reset_controls() -> void:
	InputBindings.restore_device_defaults(_default_bindings, InputBindings.Device.KEYBOARD_MOUSE)
	_values[&"controls"] = DEFAULTS[&"controls"].duplicate(true)
	_apply(&"controls", &"invert_y")
	save()
	changed.emit(&"controls", &"")


func hud_profile() -> Dictionary:
	return _hud_profile.duplicate(true)


func set_hud_profile(profile: Dictionary) -> void:
	var validated := HUD_MODEL.sanitize(profile)
	if validated == _hud_profile:
		return
	_hud_profile = validated
	_persist(true)
	changed.emit(HUD_SECTION, &"active")


func hud_profiles() -> Dictionary:
	return _hud_profiles.duplicate(true)


func set_hud_profiles(profiles: Dictionary) -> void:
	var validated := HUD_MODEL.sanitize_custom_profiles(profiles)
	if validated == _hud_profiles:
		return
	_hud_profiles = validated
	_persist(true)
	changed.emit(HUD_SECTION, &"profiles")


func crosshair_profile() -> Dictionary:
	return _crosshair_profile.duplicate(true)


func set_crosshair_profile(profile: Dictionary) -> void:
	var validated := CrosshairPreferences.sanitize(profile)
	if validated == _crosshair_profile:
		return
	_crosshair_profile = validated
	_persist(true)
	changed.emit(CROSSHAIR_SECTION, &"active")


func crosshair_profiles() -> Dictionary:
	return _crosshair_profiles.duplicate(true)


func set_crosshair_profiles(profiles: Dictionary) -> void:
	var validated := CrosshairPreferences.sanitize_custom_profiles(profiles)
	if validated == _crosshair_profiles:
		return
	_crosshair_profiles = validated
	_persist(true)
	changed.emit(CROSSHAIR_SECTION, &"profiles")


func apply_all() -> void:
	for section: StringName in DEFAULTS:
		for key: StringName in DEFAULTS[section]:
			_apply(section, key)


func save() -> Error:
	var stored := {}
	for section: StringName in _values:
		var entries := {}
		for key: StringName in _values[section]:
			var value: Variant = _values[section][key]
			if section == &"display" and _unconfirmed_display.has(key):
				value = _unconfirmed_display[key]
			entries[String(key)] = _to_json(value)
		stored[String(section)] = entries
	stored["bindings"] = InputBindings.capture_custom(_default_bindings)
	stored["gamepad"] = gamepad.to_data()
	stored[String(CHORDS_SECTION)] = _chord_data.duplicate(true)
	stored[String(TILT_SECTION)] = _tilt_data.duplicate(true)
	var profiles := {}
	for profile_name: String in _crosshair_profiles:
		profiles[profile_name] = CrosshairPreferences.to_data(_crosshair_profiles[profile_name])
	stored[String(CROSSHAIR_SECTION)] = {
		"active": CrosshairPreferences.to_data(_crosshair_profile), "profiles": profiles,
	}
	stored[String(HUD_SECTION)] = _hud_profile.duplicate(true)
	stored["hud_profiles"] = _hud_profiles.duplicate(true)
	stored["version"] = FORMAT_VERSION
	return JsonFile.write_atomic(path, stored)


func available_resolutions() -> Array[Vector2i]:
	var screen := DisplayServer.screen_get_size()
	var fitting: Array[Vector2i] = []
	for size in RESOLUTIONS:
		if screen.x <= 0 or (size.x <= screen.x and size.y <= screen.y):
			fitting.append(size)
	return fitting


func _load() -> void:
	var parsed := JsonFile.read_versioned(path, FORMAT_VERSION, LABEL)
	for section: StringName in DEFAULTS:
		var stored: Variant = parsed.get(String(section), {})
		if not stored is Dictionary:
			continue
		for key: StringName in DEFAULTS[section]:
			if stored.has(String(key)):
				_values[section][key] = _sanitised(section, key, _from_json(DEFAULTS[section][key], stored[String(key)]))
	var bindings: Variant = parsed.get("bindings", {})
	if int(parsed.get("version", FORMAT_VERSION)) == 1:
		bindings = InputBindings.migrate_v1(bindings)
	InputBindings.apply_custom(bindings)
	gamepad.load_data(parsed.get("gamepad", {}))
	_load_chords(parsed.get(String(CHORDS_SECTION)))
	_load_tilt(parsed.get(String(TILT_SECTION)))
	if int(parsed.get("version", 0)) < 3:
		_migrate_view_from_calibration()
	_hud_profile = HUD_MODEL.sanitize(parsed.get(String(HUD_SECTION)))
	_hud_profiles = HUD_MODEL.sanitize_custom_profiles(parsed.get("hud_profiles"))
	_load_crosshairs(parsed)


func _load_crosshairs(parsed: Dictionary) -> void:
	var stored: Variant = parsed.get(String(CROSSHAIR_SECTION))
	if stored is Dictionary:
		_crosshair_profile = CrosshairPreferences.sanitize(stored.get("active"))
		_crosshair_profiles = CrosshairPreferences.sanitize_custom_profiles(stored.get("profiles"))
		return
	_crosshair_profile = CrosshairPreferences.preset("precision")
	_crosshair_profiles = {}
	if int(parsed.get("version", 0)) >= FORMAT_VERSION:
		return
	var calibration: Dictionary = MovementSettingsStore.new().load_settings().get("values", {})
	if not calibration.has(&"dynamic_reticle"):
		return
	_crosshair_profile = CrosshairPreferences.preset("classic")
	var dynamic_enabled := float(calibration[&"dynamic_reticle"]) >= 0.5
	var ranged: Dictionary = _crosshair_profile["ranged"]
	ranged["dynamic"] = dynamic_enabled
	ranged["center"]["enabled"] = not dynamic_enabled
	ranged["spread"]["enabled"] = dynamic_enabled
	# The old toggle remains readable until the new owner has durably saved it.
	_persist(true)


## Before v3 the sensitivity and field of view lived in the F1 calibration file;
## adopt them once so an upgrade never resets a player's aim.
func _migrate_view_from_calibration() -> void:
	var calibration: Dictionary = MovementSettingsStore.new().load_settings().get("values", {})
	for key: StringName in [&"mouse_sensitivity", &"base_fov"]:
		if calibration.has(key):
			_values[&"view"][key] = _sanitised(&"view", key, calibration[key])


func _apply(section: StringName, key: StringName) -> void:
	var value: Variant = get_value(section, key)
	match section:
		&"display": _apply_display(key, value)
		&"audio": _apply_volume(key, value)
		&"controls": ProjectSettings.set_setting(INVERT_LOOK_SETTING, bool(value))


func _apply_display(key: StringName, value: Variant) -> void:
	match key:
		&"max_fps": Engine.max_fps = int(value)
		&"render_scale": get_viewport().scaling_3d_scale = float(value)
		&"msaa": get_viewport().msaa_3d = _msaa_mode(int(value))
	if DisplayServer.get_name() == "headless":
		return
	match key:
		&"window_mode": _apply_window_mode(value)
		&"resolution": _apply_window_size(value)
		&"vsync": DisplayServer.window_set_vsync_mode(_vsync_mode(value))


func _apply_window_mode(mode: StringName) -> void:
	match mode:
		&"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		&"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			_apply_window_size(get_value(&"display", &"resolution"))


func _apply_window_size(size: Vector2i) -> void:
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var screen := DisplayServer.screen_get_usable_rect()
	size = Vector2i(mini(size.x, screen.size.x), mini(size.y, screen.size.y))
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)


func _apply_volume(bus: StringName, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(index, linear <= 0.0)


## Any value from a file or a caller is untrusted: a wrong type or a non-finite
## number falls back to the default instead of reaching the engine.
func _sanitised(section: StringName, key: StringName, value: Variant) -> Variant:
	var fallback: Variant = DEFAULTS[section][key]
	if fallback is bool:
		return value if value is bool else fallback
	if fallback is StringName:
		var choices: Array[StringName] = _choices_for(key)
		if (value is String or value is StringName) and StringName(value) in choices:
			return StringName(value)
		return fallback
	if fallback is Vector2i:
		return value if value is Vector2i and value.x >= 640 and value.y >= 360 else fallback
	if not SettingsValues.is_finite_number(value):
		return fallback
	match key:
		&"max_fps": return int(value) if int(value) in FRAME_LIMITS else fallback
		&"msaa": return int(value) if int(value) in MSAA_LEVELS else fallback
		&"render_scale": return clampf(float(value), 0.5, 1.0)
	if section == &"audio":
		return clampf(float(value), 0.0, 1.0)
	if VIEW_RANGES.has(key):
		var span: Vector2 = VIEW_RANGES[key]
		return clampf(float(value), span.x, span.y)
	return fallback


static func _choices_for(key: StringName) -> Array[StringName]:
	match key:
		&"window_mode": return WINDOW_MODES
		&"vsync": return VSYNC_MODES
		&"camera_view": return CAMERA_VIEWS
		&"lean_mode": return LEAN_MODES
		&"lean_activation": return LEAN_ACTIVATIONS
		&"lean_auto_condition": return LEAN_AUTO_CONDITIONS
		&"lean_auto_direction": return LEAN_AUTO_DIRECTIONS
	return []


static func _to_json(value: Variant) -> Variant:
	if value is Vector2i:
		return [value.x, value.y]
	if value is StringName:
		return String(value)
	return value


static func _from_json(fallback: Variant, stored: Variant) -> Variant:
	if fallback is Vector2i:
		if stored is Array and stored.size() == 2 and SettingsValues.is_finite_number(stored[0]) \
				and SettingsValues.is_finite_number(stored[1]):
			return Vector2i(int(stored[0]), int(stored[1]))
		return fallback
	return stored


static func _vsync_mode(mode: StringName) -> DisplayServer.VSyncMode:
	match mode:
		&"off": return DisplayServer.VSYNC_DISABLED
		&"adaptive": return DisplayServer.VSYNC_ADAPTIVE
	return DisplayServer.VSYNC_ENABLED


static func _msaa_mode(samples: int) -> Viewport.MSAA:
	match samples:
		2: return Viewport.MSAA_2X
		4: return Viewport.MSAA_4X
	return Viewport.MSAA_DISABLED
