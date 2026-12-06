class_name FpsController
extends CharacterBody3D

signal stepped_down(drop: float)

enum State { IDLE, WALKING, SPRINTING, CROUCHED, AIRBORNE }

@export_group("Movement")
@export_range(0.0, 20.0) var walk_speed: float = 4.5
@export_range(0.0, 20.0) var sprint_speed: float = 7.5
@export_range(0.0, 20.0) var crouch_speed: float = 2.2
@export_range(0.0, 30.0) var jump_impulse: float = 4.5
@export_range(0.0, 60.0) var acceleration: float = 20.0
@export_range(0.0, 60.0) var deceleration: float = 18.0
## How fast the walk/sprint target speed blends, in m/s per second. Zero snaps.
@export_range(0.0, 60.0) var sprint_transition_rate: float = 30.0
@export_range(0.0, 1.0) var air_control: float = 0.35
@export_range(0.0, 0.5) var max_step_height: float = 0.26

@export_group("Stance")
@export_range(0.7, 3.0) var standing_height: float = 1.8
@export_range(0.7, 3.0) var crouching_height: float = 1.1
@export_range(0.1, 10.0) var stance_speed: float = 3.5

@export_group("Respawn")
@export var fall_limit: float = -12.0

@onready var first_person_camera: Camera3D = $ViewPivot/FirstPersonCamera
@onready var _view_pivot: Node3D = $ViewPivot
@onready var _collision: CollisionShape3D = $Capsule

const EYE_INSET: float = 0.12
const STEP_CLEARANCE: float = 0.002
const STEP_DOWN_GRACE: float = 0.12
const STOP_SPEED: float = 0.05

var horizontal_speed: float = 0.0
var _capsule: CapsuleShape3D
var _headroom_shape := CapsuleShape3D.new()
var _step_hit := KinematicCollision3D.new()
var _input_direction := Vector2.ZERO
var _sprint_requested := false
var _crouch_requested := false
var _jump_requested := false
var _spawn_position := Vector3.ZERO
var _spawn_yaw: float = 0.0
var _smoothed_target_speed: float = 0.0
var _step_down_grace: float = 0.0


func _ready() -> void:
	_capsule = _collision.shape.duplicate() as CapsuleShape3D
	_collision.shape = _capsule
	_headroom_shape.radius = _capsule.radius
	_smoothed_target_speed = walk_speed
	set_spawn_transform(global_transform)


func set_spawn_transform(spawn: Transform3D) -> void:
	_spawn_position = spawn.origin
	_spawn_yaw = spawn.basis.get_euler().y
	respawn()


func respawn() -> void:
	global_position = _spawn_position
	global_rotation = Vector3(0.0, _spawn_yaw, 0.0)
	_view_pivot.rotation.x = 0.0
	_set_height(standing_height)
	velocity = Vector3.ZERO
	horizontal_speed = 0.0
	_smoothed_target_speed = walk_speed
	_jump_requested = false
	reset_physics_interpolation()


func set_move_intent(direction: Vector2, sprint: bool, crouch: bool) -> void:
	_input_direction = direction.limit_length()
	_sprint_requested = sprint
	_crouch_requested = crouch


func request_jump() -> void:
	_jump_requested = true


func apply_look(yaw_delta: float, pitch_delta: float) -> void:
	rotate_y(yaw_delta)
	_view_pivot.rotation.x = clampf(_view_pivot.rotation.x + pitch_delta,
		deg_to_rad(-89.0), deg_to_rad(89.0))


func get_movement_state() -> State:
	if not is_on_floor():
		return State.AIRBORNE
	if _is_crouched():
		return State.CROUCHED
	if horizontal_speed <= STOP_SPEED:
		return State.IDLE
	return State.SPRINTING if _sprint_requested else State.WALKING


func _physics_process(delta: float) -> void:
	if global_position.y < fall_limit:
		respawn()
		return

	_update_stance(delta)
	var grounded := is_on_floor()
	_step_down_grace = STEP_DOWN_GRACE if grounded else maxf(0.0, _step_down_grace - delta)
	var jumping := _jump_requested and grounded
	_jump_requested = false
	var direction := global_basis * Vector3(_input_direction.x, 0.0, _input_direction.y)
	var wanted_speed := sprint_speed if _sprint_requested else walk_speed
	if _is_crouched():
		wanted_speed = crouch_speed
	# Blend the walk/sprint/stance target so speed changes never snap.
	if sprint_transition_rate > 0.0:
		_smoothed_target_speed = move_toward(_smoothed_target_speed, wanted_speed,
			sprint_transition_rate * delta)
	else:
		_smoothed_target_speed = wanted_speed
	var target := Vector2(direction.x, direction.z) * _smoothed_target_speed
	var horizontal := Vector2(velocity.x, velocity.z)
	horizontal = horizontal.move_toward(target, _movement_rate(target, horizontal, grounded) * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	if jumping:
		velocity.y = jump_impulse
	elif not grounded:
		velocity.y += get_gravity().y * delta
	elif horizontal.length_squared() > 0.0 and max_step_height > 0.0:
		_try_step_up(Vector3(horizontal.x, 0.0, horizontal.y) * delta, target)

	move_and_slide()
	# Walking off a tread leaves the capsule suspended above the next step while
	# its rounded bottom clears the edge, so a fast walker would free-fall over
	# several treads. Snap down to the next floor when the drop is a single step;
	# the visual layer then absorbs the snap like an ascending one. The short
	# grace window covers the frames needed to clear the upper riser.
	if not is_on_floor() and not jumping and velocity.y <= 0.0 and velocity.y > -1.0 \
			and _step_down_grace > 0.0 and max_step_height > 0.0 \
			and Vector2(velocity.x, velocity.z).length() > STOP_SPEED:
		_try_step_down()
	var actual_velocity := get_real_velocity()
	horizontal_speed = Vector2(actual_velocity.x, actual_velocity.z).length()


func _movement_rate(target: Vector2, horizontal: Vector2, grounded: bool) -> float:
	var target_length := target.length()
	var rate := deceleration if target_length <= 0.0001 else acceleration
	if target_length > 0.0001:
		var direction := target / target_length
		# Turning and accelerating use acceleration; moving against the intent
		# or above the target speed uses deceleration.
		if horizontal.dot(direction) < 0.0 or horizontal.length() > target_length:
			rate = deceleration
	if not grounded:
		rate *= air_control
	return rate


func _update_stance(delta: float) -> void:
	var target := standing_height
	if _crouch_requested or (_is_crouched() and not _has_standing_clearance()):
		target = minf(crouching_height, standing_height)
	if not is_equal_approx(_capsule.height, target):
		_set_height(move_toward(_capsule.height, target, stance_speed * delta))


func _set_height(height: float) -> void:
	_capsule.height = height
	_collision.position.y = height * 0.5
	_view_pivot.position.y = height - EYE_INSET


func _is_crouched() -> bool:
	return _capsule.height < standing_height - STEP_CLEARANCE


func _has_standing_clearance() -> bool:
	var rise := standing_height - _capsule.height
	# Test the volume swept by the upper cap without testing the occupied floor.
	_headroom_shape.height = _capsule.radius * 2.0 + rise
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _headroom_shape
	query.transform = Transform3D(Basis.IDENTITY,
		global_position + Vector3.UP * (_capsule.height - _capsule.radius + rise * 0.5))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _try_step_up(motion: Vector3, target_velocity: Vector2) -> void:
	if not test_move(global_transform, motion, _step_hit):
		return
	var minimum_floor_normal := cos(floor_max_angle)
	if _step_hit.get_normal().dot(up_direction) >= minimum_floor_normal:
		return

	# Look past the capsule rim to find the tread instead of the riser.
	var rim := global_position + motion + motion.normalized() * (_capsule.radius + safe_margin)
	var probe := PhysicsRayQueryParameters3D.create(
		rim + Vector3.UP * (max_step_height + STEP_CLEARANCE),
		rim + Vector3.UP * STEP_CLEARANCE, collision_mask, [get_rid()])
	var tread := get_world_3d().direct_space_state.intersect_ray(probe)
	if tread.is_empty():
		return
	var tread_normal: Vector3 = tread.normal
	if tread_normal.dot(up_direction) < minimum_floor_normal:
		return
	var tread_position: Vector3 = tread.position
	var lift := Vector3.UP * (tread_position.y - global_position.y + STEP_CLEARANCE)
	var raised := global_transform.translated(lift)
	if test_move(global_transform, lift) or test_move(raised, motion):
		return
	global_position += lift
	# A body that was already blocked has lost its horizontal velocity. Restore
	# the intended speed so it carries onto the tread instead of slipping back;
	# without this, low acceleration and air control loop forever at the riser.
	velocity.x = target_velocity.x
	velocity.z = target_velocity.y
	velocity.y = 0.0


func _try_step_down() -> void:
	# Probe below the capsule footprint for a tread no deeper than one step.
	# The probe sits slightly behind the axis: when the rounded bottom clears an
	# edge, the supporting tread is under the trailing half of the capsule.
	var horizontal := Vector2(velocity.x, velocity.z).normalized()
	var back := Vector3(-horizontal.x, 0.0, -horizontal.y) * _capsule.radius * 0.75
	var from := global_position + back + up_direction * STEP_CLEARANCE
	var to := from - up_direction * max_step_height
	var probe := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [get_rid()])
	var tread := get_world_3d().direct_space_state.intersect_ray(probe)
	if tread.is_empty() or tread.normal.dot(up_direction) < cos(floor_max_angle):
		return
	var drop := global_position.y - float(tread.position.y)
	if drop <= STEP_CLEARANCE:
		return
	var before := global_position
	var collision := move_and_collide(-up_direction * drop)
	if collision != null and collision.get_normal().dot(up_direction) < cos(floor_max_angle):
		# A wall crossed the path on the way down: cancel the snap.
		global_position = before
		return
	velocity.y = 0.0
	stepped_down.emit(before.y - global_position.y)
