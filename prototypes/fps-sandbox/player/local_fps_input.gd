class_name LocalFpsInput
extends Node

signal capture_changed(captured: bool)
## Discrete presses sampled on a physics tick, as a bit set for network commands.
enum Press { CROUCH = 1, JUMP = 2, PRONE = 4, DODGE = 8 }

## Written by the player preferences; read here so input never depends on UI.
const INVERT_LOOK_SETTING: String = "input/invert_look_y"

## Headless suites register no pad but still simulate its axis on device 0, so
## that device is always read; a lone pad uses it, and a missing one reads as a
## centred axis.
const PAD_FALLBACK_DEVICE: int = 0

signal move_sampled(direction: Vector2, sprint: bool, crouch: bool, presses: int)

var network_input := false
var lean_side := 0
var shoulder_side := 1
var _lean_input := LeanInput.new()

@onready var _weapon := get_parent().get_node_or_null("GunplayWeapon") as GunplayWeapon

@export_range(0.01, 1.0) var mouse_sensitivity: float = 0.12
## Player multiplier on top of the weapon's calibrated ADS sensitivity.
var ads_sensitivity: float = 1.0

## Gamepad conditioning, shared with the settings screen so one value has one
## owner. Falls back to the defaults when the autoload is absent in a test.
@onready var _gamepad: GamepadSettings = (
	(get_node_or_null("/root/Preferences") as PlayerPreferences).gamepad
	if get_node_or_null("/root/Preferences") != null else GamepadSettings.new())

@onready var _player: FpsController = get_parent() as FpsController
@onready var _preferences := get_node_or_null("/root/Preferences") as PlayerPreferences

var _active := false
var _captured := false
var _suspended := false
var _look_suspended := false
# A crouch tap shorter than one physics tick is invisible to Input polling.
var _crouch_tap_pending := false
var _crouch_release_pending := false
var _jump_tap_pending := false
# A dodge tap shorter than one physics tick must still start the roll.
var _dodge_tap_pending := false
# Time-based look stages read these; they restart when the stick recentres or
# the capture drops, so a boost never survives a pause or a release.
var _look_deflected_time := 0.0
var _look_boost_time := 0.0


## Every local avatar (solo, host, client) owns one LocalFpsInput, so applying
## the view preferences here reaches all of them without a scene-specific hook.
func _ready() -> void:
	if _preferences == null:
		return
	# The tilt neutral learned while the main menu was open is not the grip the
	# player holds when the avatar spawns; learn it again from this scene.
	_preferences.recenter_tilt()
	_apply_view_preferences(&"view", &"")
	_preferences.changed.connect(_apply_view_preferences)


func _apply_view_preferences(section: StringName, key: StringName) -> void:
	if section != &"view":
		return
	mouse_sensitivity = float(_preferences.get_value(&"view", &"mouse_sensitivity"))
	ads_sensitivity = float(_preferences.get_value(&"view", &"ads_sensitivity"))
	var camera := _player.get_node_or_null("ViewPivot/FirstPersonCamera") as FpsCameraEffects
	if camera != null:
		camera.base_fov = float(_preferences.get_value(&"view", &"base_fov"))
		camera.set_immersive_roll_enabled(bool(_preferences.get_value(&"view", &"immersive_roll")))
	if String(key).begins_with("lean_"):
		_reset_lean_input()


func activate() -> void:
	_active = true
	_player.first_person_camera.make_current()
	var presentation := _player.get_node_or_null("Presentation") as FpsPresentation
	if presentation != null and _preferences != null \
			and _preferences.get_value(&"view", &"camera_view") == &"third_person":
		presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	_set_capture(true)


func is_captured() -> bool:
	return _captured


func set_capture(captured: bool) -> void:
	if _suspended and captured:
		return
	_set_capture(captured)


func set_suspended(suspended: bool) -> void:
	_suspended = suspended
	if suspended:
		_reset_lean_input()
		_reset_gamepad_look()
		_crouch_tap_pending = false
		_crouch_release_pending = false
		_jump_tap_pending = false
		_dodge_tap_pending = false
		_player.swim_ascend = false
		_player.set_move_intent(Vector2.ZERO, false, false)


## The radial menu reads the same mouse/stick while it is open; look must freeze
## without suspending movement or the whole input capture.
func set_look_suspended(suspended: bool) -> void:
	_look_suspended = suspended
	if suspended:
		_reset_gamepad_look()


func _exit_tree() -> void:
	if _captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _active:
		_set_capture(false)


func _unhandled_input(event: InputEvent) -> void:
	if not _active or _suspended:
		return
	if _captured and _handle_lean_event(event):
		get_viewport().set_input_as_handled()
		return
	if _captured and event.is_action_pressed(&"crouch"):
		_crouch_tap_pending = true
	elif _captured and event.is_action_released(&"crouch"):
		_crouch_release_pending = true
	if _captured and event.is_action_pressed(&"jump"):
		_jump_tap_pending = true
	if _captured and event.is_action_pressed(&"dodge_roll"):
		_dodge_tap_pending = true
	if event.is_action_pressed(&"release_mouse") or event.is_action_pressed(&"pause"):
		_set_capture(false)
	elif event is InputEventMouseButton and event.pressed and not _captured:
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		_set_capture(true)
	elif event is InputEventMouseMotion and _captured and not _look_suspended:
		var motion: Vector2 = event.screen_relative
		var multiplier := 1.0
		if _weapon != null:
			multiplier = _weapon.sensitivity_multiplier() \
				* lerpf(1.0, ads_sensitivity, _weapon.handling.aim_fraction)
		var radians_per_pixel := deg_to_rad(mouse_sensitivity) * multiplier
		var vertical := 1.0 if ProjectSettings.get_setting(INVERT_LOOK_SETTING, false) else -1.0
		_player.apply_look(-motion.x * radians_per_pixel, vertical * motion.y * radians_per_pixel)
	else:
		return
	get_viewport().set_input_as_handled()


## The right stick is a rate, not a delta: a held deflection turns the view by a
## speed, with the inner dead zone removing drift and the curve shaping the
## middle of the travel. The response curve stays the single owner of the
## deflection profile; the per-zoom axis scale and the optional time stages
## (acceleration, sustained boost) are applied on top of the resulting turn.
func _sample_gamepad_look(delta: float) -> void:
	if not _captured or _suspended or _look_suspended or not InputMap.has_action(&"look_left"):
		_reset_gamepad_look()
		return
	# Read raw strength so the configurable radial dead zone is applied once.
	var stick := Vector2(
		Input.get_action_raw_strength(&"look_right") - Input.get_action_raw_strength(&"look_left"),
		Input.get_action_raw_strength(&"look_down") - Input.get_action_raw_strength(&"look_up"))
	var magnitude := stick.length()
	var strength := _gamepad.response(magnitude)
	if is_zero_approx(strength):
		_reset_gamepad_look()
		return
	_look_deflected_time += delta
	if magnitude >= float(_gamepad.get_value(&"look_boost_threshold")):
		_look_boost_time += delta
	else:
		_look_boost_time = 0.0
	var stage := _zoom_stage()
	var rate := _gamepad.look_rate(stage)
	var turn := stick.normalized() * strength * _gamepad.time_gain(
		_look_deflected_time, _look_boost_time) * rate * delta
	var horizontal := turn.x * _gamepad.axis_scale(stage, true)
	var vertical := turn.y * _gamepad.axis_scale(stage, false)
	_player.apply_look(horizontal if _gamepad.get_value(&"invert_x") else -horizontal,
		vertical if _gamepad.get_value(&"invert_y") else -vertical)


func _reset_gamepad_look() -> void:
	_look_deflected_time = 0.0
	_look_boost_time = 0.0


## Forward travel of the movement stick alone, in [0, 1], read from the joypad
## events the forward action is bound to. The action strengths also carry the
## keyboard and cannot separate the two sources, so the opt-in stick sprint must
## read the pad itself: a key never starts it, a lateral stick event never fakes
## a forward one, and a remapped pad axis is followed like the movement itself.
func _pad_forward_travel() -> float:
	var devices: Array[int] = Input.get_connected_joypads()
	if not devices.has(PAD_FALLBACK_DEVICE):
		devices.append(PAD_FALLBACK_DEVICE)
	var travel := 0.0
	for event: InputEvent in InputMap.action_get_events(&"move_forward"):
		if event is InputEventJoypadMotion:
			var motion := event as InputEventJoypadMotion
			for device: int in devices:
				travel = maxf(travel, motion.axis_value * Input.get_joy_axis(device, motion.axis))
		elif event is InputEventJoypadButton:
			var button := event as InputEventJoypadButton
			for device: int in devices:
				if Input.is_joy_button_pressed(device, button.button_index):
					travel = 1.0
	return clampf(travel, 0.0, 1.0)


## The opt-in stick sprint only fires while the stick actually moves the player:
## a threshold below the movement dead zone must not sprint in place and drain
## the endurance budget for nothing.
func _stick_sprint_requested(direction: Vector2) -> bool:
	return _gamepad.stick_sprint_enabled() and direction.y < 0.0 \
		and _gamepad.sprint_from_stick(_pad_forward_travel())


func _zoom_stage() -> StringName:
	var weapon := _weapon
	if weapon == null:
		return &"hip"
	return &"ads" if weapon.aim_requested else &"hip"


func _physics_process(delta: float) -> void:
	_sample_gamepad_look(delta)
	var crouch_tap := _crouch_tap_pending
	var crouch_release := _crouch_release_pending
	var jump_tap := _jump_tap_pending
	var dodge_tap := _dodge_tap_pending
	_crouch_tap_pending = false
	_crouch_release_pending = false
	_jump_tap_pending = false
	_dodge_tap_pending = false
	if not _captured or _suspended:
		_player.swim_ascend = false
		if network_input:
			move_sampled.emit(Vector2.ZERO, false, false, 0)
		return
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward",
		_gamepad.movement_deadzone())
	# The button always sprints; the stick adds the opt-in threshold on its own
	# forward travel, never replacing the button or the body's sprint eligibility.
	var sprint := Input.is_action_pressed(&"sprint") or _stick_sprint_requested(direction)
	_sample_lean(delta, direction, sprint)
	var crouch := Input.is_action_pressed(&"crouch")
	var jump := jump_tap or Input.is_action_just_pressed(&"jump")
	var prone := Input.is_action_just_pressed(&"toggle_prone")
	var dodge := dodge_tap or Input.is_action_just_pressed(&"dodge_roll")
	if network_input:
		var presses := (Press.CROUCH if crouch_tap else 0) | (Press.JUMP if jump else 0) \
			| (Press.PRONE if prone else 0) | (Press.DODGE if dodge else 0)
		move_sampled.emit(direction, sprint, crouch, presses)
		return
	_player.swim_ascend = Input.is_action_pressed(&"jump")
	_player.set_move_intent(direction, sprint, crouch, crouch_tap, crouch_release)
	if jump:
		_player.request_jump()
	if prone:
		_player.request_prone_toggle()
	if dodge:
		_player.request_dodge_roll()


func _set_capture(captured: bool) -> void:
	var changed := _captured != captured
	_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
	if changed:
		capture_changed.emit(captured)
	if not captured:
		_reset_lean_input()
		_reset_gamepad_look()
		_crouch_tap_pending = false
		_crouch_release_pending = false
		_jump_tap_pending = false
		_dodge_tap_pending = false
		_player.swim_ascend = false
		_player.set_move_intent(Vector2.ZERO, false, false)


func _lean_pref(key: StringName) -> Variant:
	return _preferences.get_value(&"view", key) if _preferences != null else PlayerPreferences.DEFAULTS[&"view"][key]


func _handle_lean_event(event: InputEvent) -> bool:
	var presentation := _player.get_node_or_null("Presentation") as FpsPresentation
	if presentation == null:
		return false
	if event.is_action_pressed(&"swap_shoulder") and not event.is_echo():
		if _lean_pref(&"lean_mode") == &"shared":
			_lean_input.press_shoulder()
		else:
			presentation.swap_shoulder()
		return true
	if event.is_action_released(&"swap_shoulder"):
		if _lean_input.release_shoulder():
			presentation.swap_shoulder()
		return true
	if _lean_pref(&"lean_activation") == &"toggle" and not event.is_echo():
		if event.is_action_pressed(&"lean_left"):
			_lean_input.toggle_direction(-1)
			return true
		if event.is_action_pressed(&"lean_right"):
			_lean_input.toggle_direction(1)
			return true
		if event.is_action_pressed(&"lean"):
			_lean_input.toggle_context()
			return true
	return false


func _sample_lean(delta: float, direction: Vector2, sprint: bool) -> void:
	var presentation := _player.get_node_or_null("Presentation") as FpsPresentation
	if presentation == null:
		return
	var shoulder := 1 if presentation.get_shoulder() == FpsPresentation.Shoulder.RIGHT else -1
	shoulder_side = shoulder
	var toggle: bool = _lean_pref(&"lean_activation") == &"toggle"
	_lean_input.advance_shoulder(delta, float(_lean_pref(&"lean_long_press")), toggle)
	var left := Input.is_action_pressed(&"lean_left")
	var right := Input.is_action_pressed(&"lean_right")
	var context := Input.is_action_pressed(&"lean")
	var preferred := shoulder
	if _lean_pref(&"lean_mode") == &"manual" and absf(direction.x) > 0.2:
		preferred = int(signf(direction.x))
	lean_side = _lean_input.manual_side(left, right, context, preferred, toggle)
	var manual := left or right or context or _lean_input.shoulder_long or lean_side != 0
	if manual or sprint or not _auto_lean_enabled():
		_lean_input.update_auto(0, delta, 0.0)
	else:
		var mode: StringName = _lean_pref(&"lean_auto_direction")
		preferred = shoulder
		if mode == &"movement" and absf(direction.x) > 0.2:
			preferred = int(signf(direction.x))
		elif mode == &"smart" and _lean_input.auto_side != 0:
			preferred = _lean_input.auto_side
		var candidate := _player.lean.auto_candidate(_player, float(_lean_pref(&"lean_auto_distance")),
			preferred, mode == &"smart", _lean_input.auto_side)
		lean_side = _lean_input.update_auto(candidate, delta, float(_lean_pref(&"lean_auto_delay")))
	if not network_input:
		_player.lean.set_intent(lean_side)


func _auto_lean_enabled() -> bool:
	if not bool(_lean_pref(&"lean_auto_enabled")):
		return false
	match _lean_pref(&"lean_auto_condition"):
		&"ads": return _weapon != null and _weapon.equipped and Input.is_action_pressed(&"aim")
		&"armed": return _weapon != null and _weapon.equipped
	return true


func _reset_lean_input() -> void:
	_lean_input.reset()
	lean_side = 0
	if _player != null:
		_player.lean.set_intent(0)
