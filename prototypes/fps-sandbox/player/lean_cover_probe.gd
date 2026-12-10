class_name LeanCoverProbe
extends RefCounted

const HEAD_RADIUS := 0.14
const TORSO_RADIUS := 0.22
const TORSO_OFFSET_WEIGHT := 0.60
const MINIMUM_AUTO_FRACTION := 0.35

var _shape := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


func clear_fraction(body: FpsController, side: int, reach: float, margin: float) -> float:
	if side == 0:
		return 0.0
	var eye := neutral_eye(body)
	var motion := body.global_basis.x.normalized() * (reach * side)
	var head := _sweep(body, eye, motion, HEAD_RADIUS, margin)
	var torso := _sweep(body, body.global_position.lerp(eye, 0.75),
		motion * TORSO_OFFSET_WEIGHT, TORSO_RADIUS, margin)
	return minf(head, torso)


func find_side(body: FpsController, distance: float, preferred: int, smart: bool,
		reach: float, margin: float) -> int:
	var eye := neutral_eye(body)
	var pivot := body.first_person_camera.get_parent() as Node3D
	var forward := -pivot.global_basis.z.normalized()
	if not _ray_blocked(body, eye, eye + forward * distance):
		return 0
	var sides := [preferred, -preferred] if smart else [preferred]
	for side: int in sides:
		if side == 0:
			continue
		var fraction := clear_fraction(body, side, reach, margin)
		if fraction < MINIMUM_AUTO_FRACTION:
			continue
		var shifted := eye + body.global_basis.x.normalized() * (reach * side * fraction)
		# A wall straight ahead is not a lean opportunity. Only an accessible
		# edge with a clear local sight line is an automatic candidate.
		if not _ray_blocked(body, shifted, shifted + forward * (distance + reach)):
			return side
	return 0


static func neutral_eye(body: FpsController) -> Vector3:
	var pivot := body.first_person_camera.get_parent() as Node3D
	return body.global_transform * Vector3(0.0, pivot.position.y, pivot.position.z)


func _sweep(body: FpsController, origin: Vector3, motion: Vector3, radius: float, margin: float) -> float:
	_shape.radius = radius + margin
	_query.shape = _shape
	_query.transform = Transform3D(Basis.IDENTITY, origin)
	_query.motion = motion
	_query.collision_mask = body.collision_mask
	_query.exclude = [body.get_rid()]
	var space := body.get_world_3d().direct_space_state
	var result := space.cast_motion(_query)
	var safe := result[0] if result.size() == 2 else 0.0
	# cast_motion ignores initial overlaps. Verify the destination as well.
	_query.motion = Vector3.ZERO
	_query.transform.origin = origin + motion * safe
	if not space.intersect_shape(_query, 1).is_empty():
		return 0.0
	return safe


func _ray_blocked(body: FpsController, from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, body.collision_mask, [body.get_rid()])
	return not body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
