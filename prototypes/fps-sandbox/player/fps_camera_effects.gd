class_name FpsCameraEffects
extends Camera3D

## Visual-only layer of the first-person camera.
##
## Handles sprint field of view, procedural head bob, stair step smoothing and
## the optional immersion effects: lateral movement tilt, landing dip and slide
## framing. It never writes to the character body: all movement physics stays
## in FpsController, this node only offsets the camera locally.
##
## Every immersion intensity can be disabled by setting it to zero; the effects
## are independent from the physics tuning so they can be compared in isolation.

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

@export_group("Movement tilt")
## Maximum roll in degrees when strafing at walk speed. Zero disables it.
@export_range(0.0, 5.0) var movement_tilt_degrees: float = 1.2
@export_range(0.0, 30.0) var movement_tilt_rate: float = 9.0

@export_group("Landing")
## Downward camera offset in meters after a hard landing. Zero disables it.
@export_range(0.0, 0.12) var landing_dip: float = 0.03
## Fall speed in m/s that maps to the full dip; slower landings scale down.
@export_range(1.0, 30.0) var landing_reference_speed: float = 9.0
@export_range(0.0, 30.0) var landing_recovery_rate: float = 8.0

@export_group("Slide framing")
## Extra camera drop while sliding, in meters. Zero disables it.
@export_range(0.0, 0.4) var slide_camera_drop: float = 0.10
## Extra field of view while sliding, in degrees.
@export_range(0.0, 15.0) var slide_fov_boost: float = 4.0
@export_range(0.0, 30.0) var slide_transition_rate: float = 10.0

@export_group("Vault framing")
@export_range(0.0, 1.0) var vault_camera_weight: float = 1.0

@export_group("Dodge roll")
## Immersive follows the actual skeleton turn. Comfort follows the same head
## height but keeps a level horizon throughout the roll.
@export var immersive_roll_enabled: bool = true
@export_range(0.0, 1.0) var roll_head_follow_weight: float = 1.0
@export_range(0.0, 60.0) var roll_head_follow_rate: float = 36.0

@export_group("Lean")
@export_range(0.0, 1.0) var lean_camera_rotation_weight: float = 1.0

const SMOOTHING_FAST_RATE: float = 38.0
const SMOOTHING_SLOW_RATE: float = 7.0
const BOB_FADE_RATE: float = 6.0
## A fall slower than this is a stair step, not a landing worth a camera dip.
## A standing jump lands at about 4.5 m/s, so the dip stays reserved for real
## impacts instead of the short walk-off at the bottom of a staircase.
const MIN_LANDING_SPEED: float = 4.0

var weapon_zoom: float = 0.0
var weapon_aim_fov: float = 56.0
var weapon_kick := Vector2.ZERO
var weapon_aim_recoil := Vector2.ZERO
var network_view_offset := Vector3.ZERO
## Local offset produced by the immersion effects alone, without the network
## correction or the render interpolation added to the final camera position.
var effects_offset := Vector3.ZERO

var _motion_fov: float = 75.0
var _player: FpsController
var _step_offset: float = 0.0
var _previous_body_y: float = 0.0
var _bob_phase: float = 0.0
var _bob_weight: float = 0.0
var _bob_x: float = 0.0
var _bob_y: float = 0.0
var _tilt: float = 0.0
var _landing_offset: float = 0.0
var _slide_blend: float = 0.0
var _previous_on_floor: bool = true
var _previous_vertical_speed: float = 0.0
var _vault_blend: float = 0.0
var _roll_head_offset: float = 0.0
var _visual: CharacterVisual
var _parkour_view_y: float = 0.0
# Eye position at the last two physics ticks. The camera blends them itself so
# that a stair snap absorbed by _step_offset is not also spread over a tick.
var _tick_eye_previous := Vector3.ZERO
var _tick_eye_current := Vector3.ZERO
var _tick_step_snap: float = 0.0


func _ready() -> void:
	# The camera follows the interpolated eye position but keeps the current
	# look rotation, so mouse input never waits for the next physics tick.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_player = _find_player()
	if is_instance_valid(_player):
		_visual = _player.get_node_or_null("CharacterVisual") as CharacterVisual
	fov = base_fov
	_motion_fov = base_fov
	position = Vector3.ZERO
	if is_instance_valid(_player):
		_previous_body_y = _player.global_position.y
		_parkour_view_y = _previous_body_y
		_player.stepped_down.connect(_on_player_stepped_down)
		_player.respawned.connect(_on_player_respawned)
		_reset_tick_eye()


func _on_player_stepped_down(drop: float) -> void:
	if stair_camera_smoothing <= 0.0 or drop <= 0.0:
		return
	var limit := _player.max_step_height * 1.5
	var absorbed := clampf(_step_offset + drop, -limit, limit) - _step_offset
	_step_offset += absorbed
	_tick_step_snap -= absorbed


func _on_player_respawned() -> void:
	_step_offset = 0.0
	_landing_offset = 0.0
	_slide_blend = 0.0
	_tilt = 0.0
	_previous_on_floor = true
	_previous_vertical_speed = 0.0
	_vault_blend = 0.0
	_roll_head_offset = 0.0
	_parkour_view_y = _player.global_position.y
	_reset_tick_eye()


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_player):
		return
	if _player.is_parkouring():
		_previous_body_y = _player.global_position.y
		_previous_vertical_speed = 0.0
		_previous_on_floor = false
	else:
		_track_landing()
		_track_stair_steps()
	_record_tick_eye()


func _record_tick_eye() -> void:
	_tick_eye_previous = _tick_eye_current + Vector3.UP * _tick_step_snap
	_tick_eye_current = (get_parent() as Node3D).global_position
	_tick_step_snap = 0.0


func _reset_tick_eye() -> void:
	_tick_eye_current = (get_parent() as Node3D).global_position
	_tick_eye_previous = _tick_eye_current
	_tick_step_snap = 0.0


func _track_landing() -> void:
	var on_floor := _player.is_on_floor()
	if on_floor and not _previous_on_floor and _previous_vertical_speed < -MIN_LANDING_SPEED:
		var impact := clampf(-_previous_vertical_speed / landing_reference_speed, 0.0, 1.0)
		_landing_offset = -landing_dip * impact
	_previous_on_floor = on_floor
	_previous_vertical_speed = _player.velocity.y


func _track_stair_steps() -> void:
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
		var absorbed := clampf(_step_offset - delta_y, -limit, limit) - _step_offset
		_step_offset += absorbed
		_tick_step_snap -= absorbed


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	_decay_step_offset(delta)
	_update_landing(delta)
	_update_movement_tilt(delta)
	_update_slide_framing(delta)
	_update_roll_head_follow(delta)
	_update_field_of_view(delta)
	_update_head_bob(delta)
	var parkour_offset := _update_parkour_framing(delta)
	network_view_offset *= exp(-16.0 * delta)
	var pivot := get_parent() as Node3D
	effects_offset = Vector3(_bob_x,
		_bob_y + _step_offset + _landing_offset - slide_camera_drop * _slide_blend
		+ parkour_offset, 0.0)
	# Head height is measured in world space. An eye-height correction in the
	# pitched pivot's local Y would push the camera forward into nearby walls.
	effects_offset += pivot.global_basis.inverse() * (Vector3.UP * _roll_head_offset)
	position = effects_offset + pivot.global_basis.inverse() * (network_view_offset + _interpolation_offset(pivot))
	var recoil_and_framing := Basis.from_euler(Vector3(
		deg_to_rad(-3.0) * _vault_blend + deg_to_rad(weapon_kick.x + weapon_aim_recoil.x),
		deg_to_rad(weapon_kick.y + weapon_aim_recoil.y), _tilt + _lean_visual_angle()))
	var visual_turn := _roll_visual_turn(pivot)
	# Compose the rendered somersault ahead of cosmetic recoil. Shot direction is
	# resolved from the ViewPivot by gunplay, so this never changes ballistics.
	basis = visual_turn * recoil_and_framing


func _interpolation_offset(pivot: Node3D) -> Vector3:
	if not get_tree().physics_interpolation or not pivot.global_position.is_equal_approx(_tick_eye_current):
		# Moved since the last tick (teleport, network replay outside physics):
		# show the current position rather than a stale blend.
		return Vector3.ZERO
	var fraction := Engine.get_physics_interpolation_fraction()
	return _tick_eye_previous.lerp(_tick_eye_current, fraction) - _tick_eye_current


func _update_parkour_framing(delta: float) -> float:
	var body_y := _player.global_position.y
	var target := vault_camera_weight * sin(PI * _player.get_parkour_progress())
	_vault_blend = lerpf(_vault_blend, target, 1.0 - exp(-22.0 * delta))
	if not _player.is_parkouring() and _vault_blend < 0.001:
		_vault_blend = 0.0
		_parkour_view_y = body_y
		return 0.0
	_parkour_view_y = lerpf(_parkour_view_y, body_y, 1.0 - exp(-28.0 * delta))
	return vault_camera_weight * clampf(_parkour_view_y - body_y, -0.18, 0.18) - 0.075 * _vault_blend


func _decay_step_offset(delta: float) -> void:
	if _step_offset == 0.0:
		return
	var rate := lerpf(SMOOTHING_FAST_RATE, SMOOTHING_SLOW_RATE,
		clampf(stair_camera_smoothing, 0.0, 1.0))
	_step_offset = lerpf(_step_offset, 0.0, 1.0 - exp(-rate * delta))
	if absf(_step_offset) < 0.0005:
		_step_offset = 0.0


func _update_landing(delta: float) -> void:
	if _landing_offset == 0.0:
		return
	if landing_recovery_rate <= 0.0:
		_landing_offset = 0.0
		return
	_landing_offset = lerpf(_landing_offset, 0.0, 1.0 - exp(-landing_recovery_rate * delta))
	if absf(_landing_offset) < 0.0005:
		_landing_offset = 0.0


func _update_movement_tilt(delta: float) -> void:
	if _visual != null and _visual.is_roll_visual_active():
		_tilt = 0.0
		return
	var target := 0.0
	if movement_tilt_degrees > 0.0 and _player.is_on_floor():
		var lateral_speed := _player.velocity.dot(_player.global_basis.x)
		var reference := maxf(_player.walk_speed, 0.01)
		# Negative roll leans into a right strafe; the horizon tilts the other way.
		target = -clampf(lateral_speed / reference, -1.5, 1.5) * deg_to_rad(movement_tilt_degrees)
	if movement_tilt_rate <= 0.0:
		_tilt = target
	else:
		_tilt = lerpf(_tilt, target, 1.0 - exp(-movement_tilt_rate * delta))
	if absf(_tilt) < 0.0001:
		_tilt = 0.0


func _update_slide_framing(delta: float) -> void:
	var target := 1.0 if _player.get_posture() == FpsController.Posture.SLIDING else 0.0
	if slide_transition_rate <= 0.0:
		_slide_blend = target
	else:
		_slide_blend = lerpf(_slide_blend, target, 1.0 - exp(-slide_transition_rate * delta))
	if _slide_blend < 0.0005:
		_slide_blend = 0.0


func set_immersive_roll_enabled(enabled: bool) -> void:
	immersive_roll_enabled = enabled


func _update_roll_head_follow(delta: float) -> void:
	var target := 0.0
	if _visual != null and _visual.is_roll_visual_active():
		var capsule := _player.get_node_or_null("Capsule") as CollisionShape3D
		if capsule != null and capsule.shape is CapsuleShape3D:
			var shape := capsule.shape as CapsuleShape3D
			var head_y := _visual.get_head_global_position().y - _player.global_position.y
			# Keep the viewpoint inside the occupied collision capsule. A visual hand
			# or head may briefly reach beyond the collider during the dive.
			var inset := shape.radius * 0.5
			var safe_y := clampf(head_y, inset, shape.height - inset)
			target = (safe_y - (get_parent() as Node3D).position.y) * roll_head_follow_weight
	if roll_head_follow_rate <= 0.0:
		_roll_head_offset = target
	else:
		_roll_head_offset = lerpf(_roll_head_offset, target,
			1.0 - exp(-roll_head_follow_rate * delta))
	if absf(_roll_head_offset) < 0.0005 and is_zero_approx(target):
		_roll_head_offset = 0.0


func _roll_visual_turn(pivot: Node3D) -> Basis:
	if not immersive_roll_enabled or _visual == null or not _visual.is_roll_visual_active():
		return Basis.IDENTITY
	var axis := _visual.get_roll_axis()
	if axis.is_zero_approx():
		return Basis.IDENTITY
	var angle := _visual.get_roll_rotation()
	# The frozen axis belongs to world space. Conjugating with the current look
	# pivot allows free mouse look without twisting the roll toward the gaze.
	return pivot.global_basis.inverse() * Basis(axis, angle) * pivot.global_basis


func _lean_visual_angle() -> float:
	if _player.is_dodge_rolling() or (_visual != null and _visual.is_roll_visual_active()):
		return 0.0
	return -_player.lean.angle() * lean_camera_rotation_weight


func _update_field_of_view(delta: float) -> void:
	var target := base_fov
	if _player.get_movement_state() == FpsController.State.SPRINTING:
		target = sprint_fov
	target += slide_fov_boost * _slide_blend
	if fov_transition_rate <= 0.0:
		_motion_fov = target
	else:
		_motion_fov = lerpf(_motion_fov, target, 1.0 - exp(-fov_transition_rate * delta))
		if absf(_motion_fov - target) < 0.01:
			_motion_fov = target
	fov = lerpf(_motion_fov, weapon_aim_fov, weapon_zoom)


func _update_head_bob(delta: float) -> void:
	var walk_reference := maxf(_player.walk_speed, 0.01)
	var speed_ratio := clampf(_player.horizontal_speed / walk_reference, 0.0, 1.6)
	var posture := _player.get_posture()
	var stepping := posture == FpsController.Posture.UPRIGHT or posture == FpsController.Posture.PRONE
	var moving := _player.is_on_floor() and speed_ratio > 0.05 and stepping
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
