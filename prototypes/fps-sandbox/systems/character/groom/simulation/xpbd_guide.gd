extends RefCounted
## CPU qualification reference, not a production solver. Two kinematic roots;
## edge distance + second-neighbour distance constraints (bending proxy).
const Geometry = preload("res://systems/character/groom/simulation/collision_geometry.gd")
const StaticContact = preload("res://systems/character/groom/simulation/static_surface_contact.gd")
const PINNED_POINTS: int = 2
const CONTACT_EPSILON: float = 0.000001

var rest: PackedVector3Array
var positions: PackedVector3Array
var velocities: PackedVector3Array
var _edge_lengths: PackedFloat32Array
var _bend_lengths: PackedFloat32Array
var _edge_lambda: PackedFloat32Array
var _bend_lambda: PackedFloat32Array
var _contact_normals: PackedVector3Array
var _friction_budget: PackedFloat32Array
var _collision_bounds: AABB
var _chain_directions: PackedVector3Array
var _chain_pivots: PackedFloat64Array
var _chain_upper: PackedFloat64Array
var _chain_rhs: PackedFloat64Array
var edge_compliance: float = 0.0
var bend_compliance: float = 0.00001
var damping: float = 8.0
var iterations: int = 16
var collision_friction: float = 0.25
## Experimental simultaneous distance solve; retain the sequential reference.
var use_chain_distance: bool = false
## Zero preserves fixed-iteration reference. Positive values are a hard cap
## for residual-driven iterations, with iterations as the minimum budget.
var adaptive_iteration_limit: int = 0
const MAX_ADAPTIVE_ITERATIONS: int = 64
const ADAPTIVE_LENGTH_MAX: float = 0.015
const ADAPTIVE_LENGTH_RMS: float = 0.0075
const ADAPTIVE_CONTACT_M: float = 0.0005
var last_iterations: int = 0
var last_converged: bool = false


func initialize(points: PackedVector3Array) -> bool:
	if points.size() < 4 or points.size() > 64:
		return false
	for i: int in points.size():
		if not points[i].is_finite():
			return false
		if i > 0:
			var length: float = points[i].distance_to(points[i - 1])
			if not is_finite(length) or length < CONTACT_EPSILON:
				return false
		if i > 1 and not is_finite(points[i].distance_to(points[i - 2])):
			return false
	rest = points.duplicate()
	positions = points.duplicate()
	velocities.resize(points.size())
	velocities.fill(Vector3.ZERO)
	_contact_normals.resize(points.size())
	_friction_budget.resize(points.size())
	_edge_lengths.resize(points.size() - 1)
	_bend_lengths.resize(points.size() - 2)
	_edge_lambda.resize(_edge_lengths.size())
	_chain_directions.resize(_edge_lengths.size())
	_chain_pivots.resize(_edge_lengths.size())
	_chain_upper.resize(_edge_lengths.size())
	_chain_rhs.resize(_edge_lengths.size())
	_bend_lambda.resize(_bend_lengths.size())
	for i: int in _edge_lengths.size():
		_edge_lengths[i] = points[i].distance_to(points[i + 1])
	for i: int in _bend_lengths.size():
		_bend_lengths[i] = points[i].distance_to(points[i + 2])
	return true


## Reset to the authored rest curve in the supplied anchor frame.
func reset(anchor: Transform3D = Transform3D.IDENTITY) -> bool:
	if rest.is_empty() or not anchor.is_finite():
		return false
	var transformed: PackedVector3Array = anchor * rest
	if not _finite_vectors(transformed):
		return false
	positions = transformed
	velocities.fill(Vector3.ZERO)
	_edge_lambda.fill(0.0)
	_bend_lambda.fill(0.0)
	last_iterations = 0
	last_converged = false
	return true


## Transport an existing simulation through a rigid frame delta, including velocity.
func transform_state(delta: Transform3D) -> bool:
	if rest.is_empty() or not delta.is_finite() or not _valid_state():
		return false
	var transformed: PackedVector3Array = delta * positions
	var rotated: PackedVector3Array = Transform3D(delta.basis, Vector3.ZERO) * velocities
	if not _finite_vectors(transformed) or not _finite_vectors(rotated):
		return false
	positions = transformed
	velocities = rotated
	return true


## Legacy single sphere API; zero radius disables the obstacle.
func step(dt: float, anchor: Transform3D, gravity: Vector3, sphere: Vector4 = Vector4.ZERO) -> bool:
	if not sphere.is_finite() or sphere.w < 0.0:
		return false
	var colliders: Array[Dictionary] = []
	if sphere.w > 0.0:
		var center := Vector3(sphere.x, sphere.y, sphere.z)
		colliders.append({"a": center, "b": center, "radius": sphere.w})
	return step_colliders(dt, anchor, gravity, colliders)


## Colliders are in the same frame as anchor * rest; a == b denotes a sphere.
## Optional per-collider friction overrides collision_friction.
func step_colliders(dt: float, anchor: Transform3D, gravity: Vector3, colliders: Array[Dictionary]) -> bool:
	return _step(dt, anchor, gravity, colliders, null)


## Caller must supply a fitted surface matching the unskinned body-space pose.
func step_static_surface(dt: float, anchor: Transform3D, gravity: Vector3, contact: StaticContact) -> bool:
	if contact == null or not contact.ready():
		return false
	return _step(dt, anchor, gravity, [], contact)


func _step(dt: float, anchor: Transform3D, gravity: Vector3, colliders: Array[Dictionary], contact: StaticContact) -> bool:
	var state: Dictionary = begin_coupled_step(dt,anchor,gravity,colliders,contact)
	if state.is_empty():
		return false
	var budget: int = maxi(iterations, adaptive_iteration_limit)
	for pass_index: int in budget:
		if not iterate_coupled_step(state):
			rollback_coupled_step(state)
			return false
		last_iterations = pass_index + 1
		if adaptive_iteration_limit > 0 and last_iterations >= iterations and (last_iterations % 2 == 0 or last_iterations == budget):
			if coupled_converged(state):
				last_converged = true
				break
	return finish_coupled_step(state)


## Split the existing substep so several guides can share a joint projection
## between prediction and each ordinary length/contact pass.
func begin_coupled_step(dt: float, anchor: Transform3D, gravity: Vector3, colliders: Array[Dictionary], contact: StaticContact) -> Dictionary:
	if not _valid_step(dt, anchor, gravity, colliders):
		return {}
	if contact!=null and not contact.ready():
		return {}
	var previous: PackedVector3Array = positions.duplicate()
	var previous_velocities: PackedVector3Array = velocities.duplicate()
	for i: int in PINNED_POINTS:
		positions[i] = anchor * rest[i]
		velocities[i] = (positions[i] - previous[i]) / dt
	var attenuation: float = exp(-damping * dt)
	for i: int in range(PINNED_POINTS, positions.size()):
		velocities[i] = velocities[i] * attenuation + gravity * dt
		positions[i] += velocities[i] * dt
	_edge_lambda.fill(0.0)
	_bend_lambda.fill(0.0)
	_contact_normals.fill(Vector3.ZERO)
	_friction_budget.fill(0.0)
	var collider_bounds: Array[AABB] = []
	for collider: Dictionary in colliders:
		collider_bounds.append(Geometry.capsule_bounds(collider))
	var edge_alpha: float = edge_compliance / (dt * dt)
	var bend_alpha: float = bend_compliance / (dt * dt)
	last_iterations = 0
	last_converged = false
	if contact != null:
		contact.begin_step(positions.size())
	return {"previous":previous,"previous_velocities":previous_velocities,"dt":dt,"anchor":anchor,"colliders":colliders,"bounds":collider_bounds,"contact":contact,"edge_alpha":edge_alpha,"bend_alpha":bend_alpha}


func iterate_coupled_step(state: Dictionary) -> bool:
	var bend_alpha: float = state.bend_alpha
	var edge_alpha: float = state.edge_alpha
	var anchor: Transform3D = state.anchor
	var contact: StaticContact = state.contact
	var colliders: Array[Dictionary] = state.colliders
	var collider_bounds: Array[AABB] = state.bounds
	for i: int in _bend_lengths.size():
		_bend_lambda[i] = _distance(i, i + 2, _bend_lengths[i], bend_alpha, _bend_lambda[i])
	if use_chain_distance:
		if not _solve_chain_distance(edge_alpha, anchor.basis):
			return false
	else:
		for i: int in _edge_lengths.size():
			_edge_lambda[i] = _distance(i, i + 1, _edge_lengths[i], edge_alpha, _edge_lambda[i])
	if contact != null:
		contact.project(positions, PINNED_POINTS, _apply_contact, collision_friction)
	elif not colliders.is_empty():
		_collision_bounds = AABB(positions[0], Vector3.ZERO)
		for point: Vector3 in positions:
			_collision_bounds = _collision_bounds.expand(point)
		for i: int in colliders.size():
			if Geometry.bounds_overlap(_collision_bounds, collider_bounds[i]):
				_collide(colliders[i], collider_bounds[i])
	return true


func coupled_converged(state: Dictionary) -> bool:
	return _converged(state.colliders,state.bounds,state.contact)


func finish_coupled_step(state: Dictionary) -> bool:
	var previous: PackedVector3Array = state.previous
	var dt: float = state.dt
	for i: int in range(PINNED_POINTS, positions.size()):
		velocities[i] = _contact_velocity(i, (positions[i] - previous[i]) / dt, dt)
	if not _valid_state():
		rollback_coupled_step(state)
		return false
	return true


func rollback_coupled_step(state: Dictionary) -> void:
	positions = state.previous
	velocities = state.previous_velocities


func _valid_step(dt: float, anchor: Transform3D, gravity: Vector3, colliders: Array[Dictionary]) -> bool:
	if not is_finite(dt) or dt <= 0.0 or dt > 0.02 or dt * dt == 0.0 or not anchor.is_finite() or not gravity.is_finite():
		return false
	if not _valid_state() or iterations < 1 or adaptive_iteration_limit < 0:
		return false
	if adaptive_iteration_limit > 0 and (adaptive_iteration_limit < iterations or adaptive_iteration_limit > MAX_ADAPTIVE_ITERATIONS):
		return false
	for value: float in [edge_compliance, bend_compliance, damping, collision_friction]:
		if not is_finite(value) or value < 0.0:
			return false
	if not is_finite(edge_compliance / (dt * dt)) or not is_finite(bend_compliance / (dt * dt)):
		return false
	for i: int in PINNED_POINTS:
		if not (anchor * rest[i]).is_finite():
			return false
	return _valid_colliders(colliders)


func _valid_state() -> bool:
	return not rest.is_empty() and positions.size() == rest.size() and velocities.size() == rest.size() and _finite_vectors(positions) and _finite_vectors(velocities)


func _finite_vectors(values: PackedVector3Array) -> bool:
	for value: Vector3 in values:
		if not value.is_finite() or not is_finite(value.length_squared()):
			return false
	return true


func _valid_colliders(colliders: Array[Dictionary]) -> bool:
	for collider: Dictionary in colliders:
		if not Geometry.valid_collider(collider):
			return false
	return true


func _converged(colliders: Array[Dictionary], bounds: Array[AABB], contact: StaticContact = null) -> bool:
	var squared_error: float = 0.0
	for i: int in range(PINNED_POINTS - 1, _edge_lengths.size()):
		var error: float = absf(positions[i].distance_to(positions[i + 1]) / _edge_lengths[i] - 1.0)
		if not is_finite(error) or error > ADAPTIVE_LENGTH_MAX:
			return false
		squared_error += error * error
	if squared_error > ADAPTIVE_LENGTH_RMS * ADAPTIVE_LENGTH_RMS * (_edge_lengths.size() - PINNED_POINTS + 1):
		return false
	if contact != null:
		return contact.converged(positions, PINNED_POINTS, ADAPTIVE_CONTACT_M)
	# Check actual final geometry; a prior contact correction can re-enter
	# another obstacle, so the magnitude of the last correction is insufficient.
	for j: int in colliders.size():
		if not Geometry.bounds_overlap(_collision_bounds, bounds[j]):
			continue
		var collider: Dictionary = colliders[j]
		var c: Vector3 = collider.a
		var d: Vector3 = collider.b
		var radius: float = float(collider.radius)
		for i: int in range(PINNED_POINTS - 1, positions.size() - 1):
			if not Geometry.segment_overlaps_bounds(positions[i], positions[i + 1], bounds[j]):
				continue
			var a: Vector3 = positions[i]
			var b: Vector3 = positions[i + 1]
			if i == PINNED_POINTS - 1 and _point_depth(a, c, d, radius) > 0.0:
				a = b
			var parameters: Vector2 = Geometry.closest_parameters(a, b, c, d)
			if radius - Geometry.separation(a, b, c, d, parameters).length() > ADAPTIVE_CONTACT_M:
				return false
	return true


func _distance(a: int, b: int, length: float, alpha: float, accumulated: float) -> float:
	var delta: Vector3 = positions[b] - positions[a]
	var distance: float = delta.length()
	if distance < CONTACT_EPSILON:
		return accumulated
	var weight_a: float = 0.0 if a < PINNED_POINTS else 1.0
	var weight_b: float = 0.0 if b < PINNED_POINTS else 1.0
	var denominator: float = weight_a + weight_b + alpha
	if denominator <= 0.0:
		return accumulated
	var change: float = (-(distance - length) - alpha * accumulated) / denominator
	var correction: Vector3 = delta / distance * change
	positions[a] -= correction * weight_a
	positions[b] += correction * weight_b
	return accumulated + change


## Solve the linearized XPBD stretch constraints as one chain. Consecutive
## edges share one dynamic mass, so J W J^T is symmetric tridiagonal.
func _solve_chain_distance(alpha: float, anchor_basis: Basis) -> bool:
	var first: int = PINNED_POINTS - 1
	var last: int = _edge_lengths.size() - 1
	# Thomas forward elimination, with the first fully pinned edge omitted.
	for i: int in range(first, last + 1):
		var delta: Vector3 = positions[i + 1] - positions[i]
		var distance: float = delta.length()
		if not is_finite(distance):
			return false
		var direction: Vector3 = delta / distance if distance >= CONTACT_EPSILON else (anchor_basis * (rest[i + 1] - rest[i])).normalized()
		_chain_directions[i] = direction
		var diagonal: float = (1.0 if i == first else 2.0) + alpha
		var rhs: float = _edge_lengths[i] - distance - alpha * _edge_lambda[i]
		if i > first:
			var off_diagonal: float = -_chain_directions[i - 1].dot(direction)
			_chain_upper[i - 1] = off_diagonal
			var factor: float = off_diagonal / _chain_pivots[i - 1]
			diagonal -= factor * off_diagonal
			rhs -= factor * _chain_rhs[i - 1]
		if not is_finite(diagonal) or diagonal <= 1.0e-12 or not is_finite(rhs):
			return false
		_chain_pivots[i] = diagonal
		_chain_rhs[i] = rhs
	# Back substitution; overwrite rhs with delta lambda.
	for i: int in range(last, first - 1, -1):
		var rhs: float = _chain_rhs[i]
		if i < last:
			rhs -= _chain_upper[i] * _chain_rhs[i + 1]
		_chain_rhs[i] = rhs / _chain_pivots[i]
		_edge_lambda[i] += _chain_rhs[i]
	# All corrections use the same linearization; neither pinned point moves.
	for i: int in range(PINNED_POINTS, positions.size()):
		var correction: Vector3 = _chain_directions[i - 1] * _chain_rhs[i - 1]
		if i <= last:
			correction -= _chain_directions[i] * _chain_rhs[i]
		positions[i] += correction
	return true


func _point_depth(point: Vector3, c: Vector3, d: Vector3, radius: float) -> float:
	var parameters: Vector2 = Geometry.closest_parameters(point, point, c, d)
	return maxf(0.0, radius - Geometry.separation(point, point, c, d, parameters).length())


func _collide(collider: Dictionary, bounds: AABB) -> void:
	var c: Vector3 = collider.a
	var d: Vector3 = collider.b
	var radius: float = float(collider.radius)
	var friction: float = float(collider.get("friction", collision_friction))
	for i: int in range(PINNED_POINTS - 1, positions.size() - 1):
		if not Geometry.segment_overlaps_bounds(positions[i], positions[i + 1], bounds):
			continue
		# A pinned point inside a convex obstacle cannot have a clear attached
		# segment. Project its free endpoint, and report this exception separately.
		if i == PINNED_POINTS - 1 and _point_depth(positions[i], c, d, radius) > 0.0:
			_project_contact(i + 1, i + 1, c, d, radius, friction)
		else:
			_project_contact(i, i + 1, c, d, radius, friction)


func _project_contact(a: int, b: int, c: Vector3, d: Vector3, radius: float, friction: float) -> void:
	var parameters: Vector2 = Geometry.closest_parameters(positions[a], positions[b], c, d)
	var delta: Vector3 = Geometry.separation(positions[a], positions[b], c, d, parameters)
	var depth: float = radius - delta.length()
	if depth <= 0.0:
		return
	var normal: Vector3 = Geometry.contact_normal(delta, positions[b] - positions[a], d - c)
	var weight_a: float = 0.0 if a < PINNED_POINTS else 1.0 - parameters.x
	var weight_b: float = parameters.x
	var denominator: float = weight_a * weight_a + weight_b * weight_b
	if denominator <= Geometry.EPSILON_SQUARED:
		return
	# Cap the correction of a near-pinned contact to avoid ejecting a guide
	# when the contact Jacobian is almost zero; further passes resolve it.
	var correction: float = minf(depth / denominator, 4.0 * depth / sqrt(denominator))
	if weight_a > 0.0:
		_apply_contact(a, normal, weight_a * correction, friction)
	if weight_b > 0.0:
		_apply_contact(b, normal, weight_b * correction, friction)


func _apply_contact(index: int, normal: Vector3, distance: float, friction: float) -> void:
	positions[index] += normal * distance
	# A correction can move the guide into the next collider within the same
	# iteration, so the broadphase envelope must remain conservative.
	_collision_bounds = _collision_bounds.expand(positions[index])
	_contact_normals[index] += normal * distance
	_friction_budget[index] += distance * friction


func _contact_velocity(index: int, velocity: Vector3, dt: float) -> Vector3:
	var normal: Vector3 = _contact_normals[index]
	if normal.length_squared() <= Geometry.EPSILON_SQUARED:
		return velocity
	normal = normal.normalized()
	var normal_speed: float = velocity.dot(normal)
	var tangent: Vector3 = velocity - normal * normal_speed
	var tangent_speed: float = tangent.length()
	var friction_speed: float = _friction_budget[index] / dt
	if tangent_speed > CONTACT_EPSILON:
		tangent *= maxf(0.0, 1.0 - friction_speed / tangent_speed)
	return normal * maxf(0.0, normal_speed) + tangent


## Maximum actual segment penetration in metres, excluding only pinned exceptions.
## Invalid input/state returns INF rather than reporting false clearance.
func max_penetration(colliders: Array[Dictionary]) -> float:
	return float(penetration_metrics(colliders).max_penetration_m)


func penetration_metrics(colliders: Array[Dictionary]) -> Dictionary:
	if not _valid_state() or not _valid_colliders(colliders):
		return {"valid": false, "max_penetration_m": INF, "pinned_exception_max_m": INF, "segment_count": 0, "pinned_exception_count": 0}
	var maximum: float = 0.0
	var pinned_maximum: float = 0.0
	var count: int = 0
	var exceptions: int = 0
	for collider: Dictionary in colliders:
		var c: Vector3 = collider.a
		var d: Vector3 = collider.b
		var radius: float = float(collider.radius)
		for i: int in positions.size() - 1:
			var parameters: Vector2 = Geometry.closest_parameters(positions[i], positions[i + 1], c, d)
			var depth: float = maxf(0.0, radius - Geometry.separation(positions[i], positions[i + 1], c, d, parameters).length())
			if i < PINNED_POINTS - 1 or (i == PINNED_POINTS - 1 and _point_depth(positions[i], c, d, radius) > 0.0):
				pinned_maximum = maxf(pinned_maximum, depth)
				exceptions += int(depth > 0.0)
				if i == PINNED_POINTS - 1:
					maximum = maxf(maximum, _point_depth(positions[i + 1], c, d, radius))
			else:
				maximum = maxf(maximum, depth)
				count += 1
	return {"valid": true, "max_penetration_m": maximum, "pinned_exception_max_m": pinned_maximum, "segment_count": count, "pinned_exception_count": exceptions}
