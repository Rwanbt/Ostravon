class_name LocalFpsInput
extends Node

signal capture_changed(captured: bool)
## Discrete presses sampled on a physics tick, as a bit set for network commands.
enum Press { CROUCH = 1, JUMP = 2, PRONE = 4, DODGE = 8 }

## Written by the player preferences; read here so input never depends on UI.
const INVERT_LOOK_SETTING: String = "input/invert_look_y"

signal move_sampled(direction: Vector2, sprint: bool, crouch: bool, presses: int)

var network_input := false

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
# A crouch tap shorter than one physics tick is invisible to Input polling.
var _crouch_tap_pending := false
var _crouch_release_pending := false
var _jump_tap_pending := false
# A dodge tap shorter than one physics tick must still start the roll.
var _dodge_tap_pending := false


## Every local avatar (solo, host, client) owns one LocalFpsInput, so applying
## the view preferences here reaches all of them without a scene-specific hook.
func _ready() -> void:
	if _preferences == null:
		return
	_apply_view_preferences(&"view", &"")
	_preferences.changed.connect(_apply_view_preferences)


func _apply_view_preferences(section: StringName, _key: StringName) -> void:
	if section != &"view":
		return
	mouse_sensitivity = float(_preferences.get_value(&"view", &"mouse_sensitivity"))
	ads_sensitivity = float(_preferences.get_value(&"view", &"ads_sensitivity"))
	var camera := _player.get_node_or_null("ViewPivot/FirstPersonCamera") as FpsCameraEffects
	if camera != null:
		camera.base_fov = float(_preferences.get_value(&"view", &"base_fov"))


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
		_crouch_tap_pending = false
		_crouch_release_pending = false
		_jump_tap_pending = false
		_dodge_tap_pending = false
		_player.swim_ascend = false
		_player.set_move_intent(Vector2.ZERO, false, false)


func _exit_tree() -> void:
	if _captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _active:
		_set_capture(false)


func _unhandled_input(event: InputEvent) -> void:
	if not _active or _suspended:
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
	elif event is InputEventMouseMotion and _captured:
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
## middle of the travel.
func _sample_gamepad_look(delta: float) -> void:
	if not _captured or _suspended or not InputMap.has_action(&"look_left"):
		return
	# Read raw strength so the configurable radial dead zone is applied once.
	var stick := Vector2(
		Input.get_action_raw_strength(&"look_right") - Input.get_action_raw_strength(&"look_left"),
		Input.get_action_raw_strength(&"look_down") - Input.get_action_raw_strength(&"look_up"))
	var strength := _gamepad.response(stick.length())
	if is_zero_approx(strength):
		return
	var stage := _zoom_stage()
	var rate := _gamepad.look_rate(stage)
	var turn := stick.normalized() * strength * rate * delta
	_player.apply_look(turn.x if _gamepad.get_value(&"invert_x") else -turn.x,
		turn.y if _gamepad.get_value(&"invert_y") else -turn.y)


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
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var sprint := Input.is_action_pressed(&"sprint")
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
		_crouch_tap_pending = false
		_crouch_release_pending = false
		_jump_tap_pending = false
		_dodge_tap_pending = false
		_player.swim_ascend = false
		_player.set_move_intent(Vector2.ZERO, false, false)
