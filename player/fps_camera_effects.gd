class_name FpsCameraEffects
extends Camera3D

## Visual-only layer of the first-person camera.
##
## Handles sprint field of view, procedural head bob and stair step smoothing.
## It never writes to the character body: all movement physics stays in
## FpsController, this node only offsets the camera locally.

@export_group("Field of view")
@export_range(40.0, 130.0) var base_fov: float = 75.0
@export_range(40.0, 130.0) var sprint_fov: float = 82.0
## Higher values reach the sprint field of view faster. Zero snaps instantly.
@export_range(0.0, 30.0) var fov_transition_rate: float = 8.0

@export_group("Head bob")
## Vertical amplitude in meters. Zero disables the effect.
@export_range(0.0, 0.08) var head_bob_intensity: float = 0.015
@export_range(0.5, 4.0) var head_bob_frequency: float = 1.7

@export_group("Stair smoothing")
## Zero disables the effect, one is the softest camera.
@export_range(0.0, 1.0) var stair_camera_smoothing: float = 0.5

const SMOOTHING_FAST_RATE: float = 38.0
const SMOOTHING_SLOW_RATE: float = 7.0
const BOB_FADE_RATE: float = 6.0

var _player: FpsController
var _step_offset: float = 0.0
var _previous_body_y: float = 0.0
var _bob_phase: float = 0.0
var _bob_weight: float = 0.0
var _bob_x: float = 0.0
var _bob_y: float = 0.0


func _ready() -> void:
	_player = _find_player()
	fov = base_fov
	position = Vector3.ZERO
	if is_instance_valid(_player):
		_previous_body_y = _player.global_position.y
		_player.stepped_down.connect(_on_player_stepped_down)


func _on_player_stepped_down(drop: float) -> void:
	if stair_camera_smoothing <= 0.0 or drop <= 0.0:
		return
	var limit := _player.max_step_height * 1.5
	_step_offset = clampf(_step_offset + drop, -limit, limit)


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_player):
		return
	var body_y := _player.global_position.y
	var delta_y := body_y - _previous_body_y
	_previous_body_y = body_y

	if stair_camera_smoothing <= 0.0:
		_step_offset = 0.0
		return

	# A fast vertical fall is physics, not a step: leave the camera attached.
	if _player.velocity.y < -1.0:
		return

	# A stair step up moves the body by one riser in a single frame, while a ramp
	# moves it by a few centimeters per frame. Only the ascending step is absorbed
	# here; descending steps are reported precisely by the controller so ramp
	# descent stays rigid.
	var threshold := _player.max_step_height * 0.45
	var limit := _player.max_step_height * 1.5
	if delta_y > threshold and delta_y <= limit:
		_step_offset = clampf(_step_offset - delta_y, -limit, limit)


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	_decay_step_offset(delta)
	_update_field_of_view(delta)
	_update_head_bob(delta)
	position = Vector3(_bob_x, _bob_y + _step_offset, 0.0)


func _decay_step_offset(delta: float) -> void:
	if _step_offset == 0.0:
		return
	var rate := lerpf(SMOOTHING_FAST_RATE, SMOOTHING_SLOW_RATE,
		clampf(stair_camera_smoothing, 0.0, 1.0))
	_step_offset = lerpf(_step_offset, 0.0, 1.0 - exp(-rate * delta))
	if absf(_step_offset) < 0.0005:
		_step_offset = 0.0


func _update_field_of_view(delta: float) -> void:
	var target := base_fov
	if _player.get_movement_state() == FpsController.State.SPRINTING:
		target = sprint_fov
	if fov_transition_rate <= 0.0:
		fov = target
		return
	fov = lerpf(fov, target, 1.0 - exp(-fov_transition_rate * delta))
	if absf(fov - target) < 0.01:
		fov = target


func _update_head_bob(delta: float) -> void:
	var walk_reference := maxf(_player.walk_speed, 0.01)
	var speed_ratio := clampf(_player.horizontal_speed / walk_reference, 0.0, 1.6)
	var moving := _player.is_on_floor() and speed_ratio > 0.05
	_bob_weight = move_toward(_bob_weight, 1.0 if moving else 0.0, BOB_FADE_RATE * delta)
	_bob_phase += TAU * head_bob_frequency * (0.75 + 0.5 * speed_ratio) * delta
	var amplitude := head_bob_intensity * speed_ratio * _bob_weight
	if amplitude <= 0.0:
		_bob_x = 0.0
		_bob_y = 0.0
		return
	_bob_y = absf(sin(_bob_phase)) * amplitude
	_bob_x = cos(_bob_phase) * amplitude * 0.5


func _find_player() -> FpsController:
	var node: Node = get_parent()
	while node != null:
		if node is FpsController:
			return node as FpsController
		node = node.get_parent()
	return null
