extends CharacterBody3D
const STEP_CLEARANCE := 0.002
var _capsule := CapsuleShape3D.new()
var _step_hit := KinematicCollision3D.new()
var max_step_height := 0.26
func _ready() -> void:
	var shape := CollisionShape3D.new()
	_capsule.radius = 0.32
	_capsule.height = 1.8
	shape.shape = _capsule
	shape.position.y = 0.9
	add_child(shape)
	floor_snap_length = 0.25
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
