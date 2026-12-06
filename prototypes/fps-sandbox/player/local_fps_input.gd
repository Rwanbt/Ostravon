class_name LocalFpsInput
extends Node

@export_range(0.01, 1.0) var mouse_sensitivity: float = 0.12

@onready var _player: FpsController = get_parent() as FpsController

var _active := false
var _captured := false
var _suspended := false
# A crouch tap shorter than one physics tick is invisible to Input polling.
var _crouch_tap_pending := false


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
	if event.is_action_pressed(&"crouch"):
		_crouch_tap_pending = true
	if event.is_action_pressed(&"release_mouse"):
		_set_capture(false)
	elif event is InputEventMouseButton and event.pressed and not _captured:
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		_set_capture(true)
	elif event is InputEventMouseMotion and _captured:
		var motion: Vector2 = event.screen_relative
		var radians_per_pixel := deg_to_rad(mouse_sensitivity)
		_player.apply_look(-motion.x * radians_per_pixel, -motion.y * radians_per_pixel)
	else:
		return
	get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	var crouch_tap := _crouch_tap_pending
	_crouch_tap_pending = false
	if not _captured or _suspended:
		return
	_player.set_move_intent(
		Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward"),
		Input.is_action_pressed(&"sprint"), Input.is_action_pressed(&"crouch") or crouch_tap)
	if Input.is_action_just_pressed(&"jump"):
		_player.request_jump()
	if Input.is_action_just_pressed(&"toggle_prone"):
		_player.request_prone_toggle()


func _set_capture(captured: bool) -> void:
	_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
	if not captured:
		_player.set_move_intent(Vector2.ZERO, false, false)
