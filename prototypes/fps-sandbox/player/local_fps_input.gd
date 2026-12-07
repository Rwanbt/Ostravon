class_name LocalFpsInput
extends Node

signal capture_changed(captured: bool)
## Discrete presses sampled on a physics tick, as a bit set for network commands.
enum Press { CROUCH = 1, JUMP = 2, PRONE = 4 }

## Written by the player preferences; read here so input never depends on UI.
const INVERT_LOOK_SETTING: String = "input/invert_look_y"

signal move_sampled(direction: Vector2, sprint: bool, crouch: bool, presses: int)

var network_input := false

@onready var _weapon := get_parent().get_node_or_null("GunplayWeapon") as GunplayWeapon

@export_range(0.01, 1.0) var mouse_sensitivity: float = 0.12

@onready var _player: FpsController = get_parent() as FpsController

var _active := false
var _captured := false
var _suspended := false
# A crouch tap shorter than one physics tick is invisible to Input polling.
var _crouch_tap_pending := false
var _crouch_release_pending := false
var _jump_tap_pending := false


func activate() -> void:
	_active = true
	_player.first_person_camera.make_current()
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
	if event.is_action_pressed(&"release_mouse"):
		_set_capture(false)
	elif event is InputEventMouseButton and event.pressed and not _captured:
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		_set_capture(true)
	elif event is InputEventMouseMotion and _captured:
		var motion: Vector2 = event.screen_relative
		var multiplier := _weapon.sensitivity_multiplier() if _weapon != null else 1.0
		var radians_per_pixel := deg_to_rad(mouse_sensitivity) * multiplier
		var vertical := 1.0 if ProjectSettings.get_setting(INVERT_LOOK_SETTING, false) else -1.0
		_player.apply_look(-motion.x * radians_per_pixel, vertical * motion.y * radians_per_pixel)
	else:
		return
	get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	var crouch_tap := _crouch_tap_pending
	var crouch_release := _crouch_release_pending
	var jump_tap := _jump_tap_pending
	_crouch_tap_pending = false
	_crouch_release_pending = false
	_jump_tap_pending = false
	if not _captured or _suspended:
		if network_input:
			move_sampled.emit(Vector2.ZERO, false, false, 0)
		return
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var sprint := Input.is_action_pressed(&"sprint")
	var crouch := Input.is_action_pressed(&"crouch")
	var jump := jump_tap or Input.is_action_just_pressed(&"jump")
	var prone := Input.is_action_just_pressed(&"toggle_prone")
	if network_input:
		var presses := (Press.CROUCH if crouch_tap else 0) | (Press.JUMP if jump else 0) \
			| (Press.PRONE if prone else 0)
		move_sampled.emit(direction, sprint, crouch, presses)
		return
	_player.set_move_intent(direction, sprint, crouch, crouch_tap, crouch_release)
	if jump:
		_player.request_jump()
	if prone:
		_player.request_prone_toggle()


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
		_player.set_move_intent(Vector2.ZERO, false, false)
