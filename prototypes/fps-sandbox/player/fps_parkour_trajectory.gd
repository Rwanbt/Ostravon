extends RefCounted

enum Action { NONE, VAULT, MANTLE }

const FACE_PROBE_HEIGHT: float = 0.20
const TOP_SAMPLE_INSET: float = 0.04
const SURFACE_TOLERANCE: float = 0.015
const DIMENSION_TOLERANCE: float = 0.004
const EDGE_CLEARANCE: float = 0.06
const LANDING_STEP_UP: float = 0.25
const LANDING_DROP: float = 0.40
const LANDING_SKIN: float = 0.025
const MANTLE_MIN_HEIGHT: float = 0.95
const MANTLE_FLOOR_COSINE: float = 0.97
const MANTLE_SURFACE_TOLERANCE: float = 0.045
const EDGE_SEARCH_STEPS: int = 8
const SWEEP_STEPS: int = 36

var vault_min_height: float
var vault_max_height: float
var vault_max_depth: float
var detect_distance: float
var vault_duration: float
var momentum_keep: float
var mantle_max_height: float
var mantle_min_depth: float
var mantle_duration: float

var action: Action = Action.NONE
var duration: float
var exit_velocity := Vector3.ZERO
var mantle_height: float = 0.0
var mantle_contact := Transform3D.IDENTITY
var mantle_hands_supported := false

var _start: Vector3
var _lift: Vector3
var _cross: Vector3
var _landing: Vector3
var _lift_end: float
var _cross_end: float
var _distances: Vector3
var _speeds: Vector4


func fit(body: CharacterBody3D, direction: Vector3, radius: float, entry_speed: float) -> bool:
	_start = body.global_position
	var ray_from := _start + Vector3.UP * FACE_PROBE_HEIGHT
	var face := _cast_ray(body, ray_from, ray_from + direction * detect_distance)
	if face.is_empty() or direction.dot(face.normal) > -0.65:
		return false
	var face_point: Vector3 = face.position
	var highest := _start.y + maxf(vault_max_height, mantle_max_height) + SURFACE_TOLERANCE
	var top := _surface_at(body, face_point + direction * TOP_SAMPLE_INSET, highest, _start.y)
	if top.is_empty():
		return false
	var top_y: float = top.position.y
	var height := top_y - _start.y
	var floor_cosine := cos(body.floor_max_angle)
	if float(top.normal.y) < floor_cosine:
		return false
	var depth := 0.0
	if height >= vault_min_height - DIMENSION_TOLERANCE \
			and height <= vault_max_height + DIMENSION_TOLERANCE:
		depth = _find_depth(body, face_point, direction, top_y)
	if depth > 0.0:
		action = Action.VAULT
		if not _plan_vault(body, face_point, top_y, direction, radius, depth, entry_speed):
			return false
	else:
		action = Action.MANTLE
		if not _plan_mantle(body, face_point, top_y, direction, radius):
			return false
	var physics_rate := float(Engine.physics_ticks_per_second)
	duration = ceilf(duration * physics_rate) / physics_rate
	_prepare_curve(direction, entry_speed)
	return _sweep_is_clear(body)


func _plan_vault(body: CharacterBody3D, face: Vector3, top_y: float, direction: Vector3,
		radius: float, depth: float, entry_speed: float) -> bool:
	var height := top_y - _start.y
	var rim := radius + EDGE_CLEARANCE
	var face_distance := (face - _start).dot(direction)
	var approach := maxf(face_distance - rim, 0.0)
	var retained_speed := entry_speed * momentum_keep
	_lift = _start + direction * approach
	_lift.y = top_y + EDGE_CLEARANCE
	_cross = _start + direction * (face_distance + depth + rim)
	_cross.y = _lift.y
	var runout := clampf(0.20 + retained_speed * 0.060, 0.22, 0.65)
	var center := _cross + direction * runout
	if not _set_landing(body, center, direction, radius, _start.y + LANDING_STEP_UP,
			_start.y - LANDING_DROP, cos(body.floor_max_angle), LANDING_STEP_UP):
		return false
	var geometry := 0.70 + 0.24 * height / vault_max_height + 0.16 * depth / vault_max_depth
	geometry += 0.12 * approach / detect_distance
	var pace := 1.18 - 0.04 * minf(entry_speed, 9.0)
	duration = vault_duration * clampf(geometry * pace, 0.72, 1.4)
	exit_velocity = direction * retained_speed
	return true


func _plan_mantle(body: CharacterBody3D, face: Vector3, top_y: float,
		direction: Vector3, radius: float) -> bool:
	var height := top_y - _start.y
	if height < MANTLE_MIN_HEIGHT or height > mantle_max_height + DIMENSION_TOLERANCE:
		return false
	mantle_height = height
	var rim := radius + EDGE_CLEARANCE
	var required_depth := maxf(mantle_min_depth, rim * 2.0 + 0.12)
	var across := direction.cross(Vector3.UP)
	for travel in [rim, required_depth - EDGE_CLEARANCE]:
		for side in [-radius * 0.65, radius * 0.65]:
			var sample: Vector3 = face + direction * float(travel) + across * float(side)
			if not _has_level_support(body, sample, top_y):
				return false
	var face_distance := (face - _start).dot(direction)
	_lift = _start + direction * maxf(face_distance - rim, 0.0)
	_lift.y = top_y + 0.12
	_cross = _start + direction * (face_distance + rim)
	_cross.y = _lift.y
	var center := _start + direction * (face_distance + required_depth * 0.55)
	if not _set_landing(body, center, direction, radius, top_y + MANTLE_SURFACE_TOLERANCE,
			top_y - MANTLE_SURFACE_TOLERANCE, MANTLE_FLOOR_COSINE, MANTLE_SURFACE_TOLERANCE):
		return false
	var hand_center := Vector3(face.x, top_y, face.z) + direction * 0.045
	mantle_hands_supported = _has_level_support(body, hand_center - across * 0.21, top_y) \
		and _has_level_support(body, hand_center + across * 0.21, top_y)
	mantle_contact = Transform3D(Basis(across, Vector3.UP, -direction), hand_center)
	duration = mantle_duration * lerpf(0.82, 1.12, clampf(height / 2.0, 0.0, 1.0))
	return true


func _prepare_curve(direction: Vector3, entry_speed: float) -> void:
	_distances = Vector3((_lift - _start).dot(direction), (_cross - _lift).dot(direction),
		(_landing - _cross).dot(direction))
	# Size each phase for its travel, including lift and descent, before matching
	# tangents in meters per second across the boundaries.
	var weights := Vector3(Vector2(_distances.x, (_lift.y - _start.y) * 0.72).length(),
		_distances.y, Vector2(_distances.z, (_cross.y - _landing.y) * 0.72).length())
	var total := weights.x + weights.y + weights.z
	_lift_end = weights.x / total
	_cross_end = (weights.x + weights.y) / total
	var lift_speed := _distances.x / (duration * _lift_end)
	var cross_speed := _distances.y / (duration * (_cross_end - _lift_end))
	var land_speed := _distances.z / (duration * (1.0 - _cross_end))
	_speeds = Vector4(minf(entry_speed, lift_speed * 2.0), _join_speed(lift_speed, cross_speed),
		_join_speed(cross_speed, land_speed), minf(exit_velocity.length(), land_speed * 2.0))


## Fitted plan as plain values, so network prediction can rebuild a trajectory
## that is already under way without probing the world again.
func to_state() -> Array:
	return [action, duration, exit_velocity, mantle_height, mantle_contact, mantle_hands_supported,
		_start, _lift, _cross, _landing, _lift_end, _cross_end, _distances, _speeds]


func restore_state(state: Array) -> void:
	action = state[0]
	duration = state[1]
	exit_velocity = state[2]
	mantle_height = state[3]
	mantle_contact = state[4]
	mantle_hands_supported = state[5]
	_start = state[6]
	_lift = state[7]
	_cross = state[8]
	_landing = state[9]
	_lift_end = state[10]
	_cross_end = state[11]
	_distances = state[12]
	_speeds = state[13]


func mantle_clip_phase(progress: float) -> float:
	if progress <= _lift_end:
		return 0.43 * progress / _lift_end
	if progress <= _cross_end:
		return lerpf(0.43, 0.78, inverse_lerp(_lift_end, _cross_end, progress))
	return lerpf(0.78, 1.0, inverse_lerp(_cross_end, 1.0, progress))


func mantle_hand_weight(progress: float) -> float:
	if not mantle_hands_supported:
		return 0.0
	return smoothstep(0.0, _lift_end * 0.28, progress) \
		* (1.0 - smoothstep(_lift_end, _cross_end, progress))


func position_at(progress: float) -> Vector3:
	if progress <= _lift_end:
		return _sample(_start, _lift, progress / _lift_end, Vector2(_speeds.x, _speeds.y)
			* (duration * _lift_end) / maxf(_distances.x, DIMENSION_TOLERANCE))
	if progress <= _cross_end:
		return _sample(_lift, _cross, inverse_lerp(_lift_end, _cross_end, progress),
			Vector2(_speeds.y, _speeds.z) * (duration * (_cross_end - _lift_end)) / _distances.y)
	return _sample(_cross, _landing, inverse_lerp(_cross_end, 1.0, progress),
		Vector2(_speeds.z, _speeds.w) * (duration * (1.0 - _cross_end)) / _distances.z)


func _join_speed(before: float, after: float) -> float:
	return 2.0 * before * after / (before + after)


func _sample(from: Vector3, to: Vector3, weight: float, tangents: Vector2) -> Vector3:
	var eased := smoothstep(0.0, 1.0, weight)
	var horizontal := eased + weight * (1.0 - weight) * (
		tangents.x * (1.0 - weight) - tangents.y * weight)
	var point := from.lerp(to, horizontal)
	point.y = lerpf(from.y, to.y, eased)
	return point


func _find_depth(body: CharacterBody3D, face: Vector3, direction: Vector3, top_y: float) -> float:
	var inside := TOP_SAMPLE_INSET
	var outside := vault_max_depth + DIMENSION_TOLERANCE
	if _near_top(body, face + direction * outside, top_y):
		return 0.0
	for sample in EDGE_SEARCH_STEPS:
		var middle := (inside + outside) * 0.5
		if _near_top(body, face + direction * middle, top_y):
			inside = middle
		else:
			outside = middle
	return outside


func _near_top(body: CharacterBody3D, point: Vector3, top_y: float) -> bool:
	return not _surface_at(body, point, top_y + SURFACE_TOLERANCE, top_y - SURFACE_TOLERANCE).is_empty()


func _has_level_support(body: CharacterBody3D, point: Vector3, top_y: float) -> bool:
	var hit := _surface_at(body, point, top_y + MANTLE_SURFACE_TOLERANCE,
		top_y - MANTLE_SURFACE_TOLERANCE)
	return not hit.is_empty() and float(hit.normal.y) >= MANTLE_FLOOR_COSINE


func _set_landing(body: CharacterBody3D, center: Vector3, direction: Vector3, radius: float,
		highest: float, lowest: float, floor_cosine: float, height_tolerance: float) -> bool:
	var hit := _surface_at(body, center, highest, lowest)
	if hit.is_empty() or float(hit.normal.y) < floor_cosine:
		return false
	var floor_y: float = hit.position.y
	var across := direction.cross(Vector3.UP)
	for axis: Vector3 in [direction, -direction, across, -across]:
		var support := _surface_at(body, center + axis * radius * 0.8, highest, lowest)
		if support.is_empty() or float(support.normal.y) < floor_cosine \
				or absf(float(support.position.y) - floor_y) > height_tolerance:
			return false
	_landing = center
	_landing.y = floor_y + LANDING_SKIN
	return true


func _sweep_is_clear(body: CharacterBody3D) -> bool:
	var pose := body.global_transform
	for sample in range(1, SWEEP_STEPS + 1):
		var next := position_at(float(sample) / SWEEP_STEPS)
		if body.test_move(pose, next - pose.origin):
			return false
		pose.origin = next
	return true


func _surface_at(body: CharacterBody3D, point: Vector3, top_y: float, bottom_y: float) -> Dictionary:
	return _cast_ray(body, Vector3(point.x, top_y, point.z), Vector3(point.x, bottom_y, point.z))


func _cast_ray(body: CharacterBody3D, from: Vector3, to: Vector3) -> Dictionary:
	var probe := PhysicsRayQueryParameters3D.create(from, to, body.collision_mask, [body.get_rid()])
	return body.get_world_3d().direct_space_state.intersect_ray(probe)
