extends RefCounted
## Geometry shared by contact projection and post-solve penetration measurement.
const EPSILON_SQUARED: float = 1.0e-14


static func valid_collider(collider: Dictionary) -> bool:
	if not collider.has_all(["a", "b", "radius"]):
		return false
	if not collider.a is Vector3 or not collider.b is Vector3:
		return false
	if not collider.radius is float and not collider.radius is int:
		return false
	if not collider.a.is_finite() or not collider.b.is_finite():
		return false
	if not is_finite(collider.a.length_squared()) or not is_finite(collider.b.length_squared()):
		return false
	var radius: float = float(collider.radius)
	if not is_finite(radius) or radius <= 0.0 or not is_finite((Vector3.ONE * radius).length_squared()):
		return false
	if not is_finite((collider.b - collider.a).length_squared()):
		return false
	if collider.has("friction"):
		if not collider.friction is float and not collider.friction is int:
			return false
		var friction: float = float(collider.friction)
		if not is_finite(friction) or friction < 0.0:
			return false
	return true


static func capsule_bounds(collider: Dictionary) -> AABB:
	var a: Vector3 = collider.a
	var b: Vector3 = collider.b
	return AABB(a, Vector3.ZERO).expand(b).grow(float(collider.radius))


static func bounds_overlap(a: AABB, b: AABB) -> bool:
	var a_end: Vector3 = a.end
	var b_end: Vector3 = b.end
	# Inclusive comparisons retain degenerate line/point bounds.
	return a.position.x <= b_end.x and a_end.x >= b.position.x and a.position.y <= b_end.y and a_end.y >= b.position.y and a.position.z <= b_end.z and a_end.z >= b.position.z


static func segment_overlaps_bounds(a: Vector3, b: Vector3, bounds: AABB) -> bool:
	var end: Vector3 = bounds.end
	return minf(a.x, b.x) <= end.x and maxf(a.x, b.x) >= bounds.position.x and minf(a.y, b.y) <= end.y and maxf(a.y, b.y) >= bounds.position.y and minf(a.z, b.z) <= end.z and maxf(a.z, b.z) >= bounds.position.z


static func closest_parameters(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> Vector2:
	var u: Vector3 = b - a
	var v: Vector3 = d - c
	var w: Vector3 = a - c
	var uu: float = u.length_squared()
	var vv: float = v.length_squared()
	if uu <= EPSILON_SQUARED:
		return Vector2(0.0, _project(a, c, v, vv))
	if vv <= EPSILON_SQUARED:
		return Vector2(_project(c, a, u, uu), 0.0)
	# Cross products avoid subtracting almost equal dot products when the
	# segments are nearly parallel.
	var cross: Vector3 = u.cross(v)
	var denominator: float = cross.length_squared()
	if denominator > 0.0:
		var s: float = (-w).cross(v).dot(cross) / denominator
		var t: float = (-w).cross(u).dot(cross) / denominator
		if s >= 0.0 and s <= 1.0 and t >= 0.0 and t <= 1.0:
			return Vector2(s, t)
	# A constrained minimum not in the interior is on one of the four boundaries.
	var best := Vector2(0.0, _project(a, c, v, vv))
	var best_distance: float = _distance_squared(w, u, v, best)
	for candidate: Vector2 in [
		Vector2(1.0, _project(b, c, v, vv)),
		Vector2(_project(c, a, u, uu), 0.0),
		Vector2(_project(d, a, u, uu), 1.0)
	]:
		var distance: float = _distance_squared(w, u, v, candidate)
		if distance < best_distance:
			best = candidate
			best_distance = distance
	return best


static func _project(point: Vector3, origin: Vector3, axis: Vector3, length_squared: float) -> float:
	if length_squared <= EPSILON_SQUARED:
		return 0.0
	return clampf((point - origin).dot(axis) / length_squared, 0.0, 1.0)


static func _distance_squared(offset: Vector3, u: Vector3, v: Vector3, parameters: Vector2) -> float:
	return (offset + u * parameters.x - v * parameters.y).length_squared()


static func separation(a: Vector3, b: Vector3, c: Vector3, d: Vector3, parameters: Vector2) -> Vector3:
	return a.lerp(b, parameters.x) - c.lerp(d, parameters.y)


static func contact_normal(delta: Vector3, guide_axis: Vector3, collider_axis: Vector3) -> Vector3:
	if delta.length_squared() > EPSILON_SQUARED:
		return delta.normalized()
	# A coincident closest point has no unique normal. A perpendicular to both
	# axes separates an actual crossing instead of sliding it along itself.
	var normal: Vector3 = guide_axis.cross(collider_axis)
	if normal.length_squared() > EPSILON_SQUARED * guide_axis.length_squared() * collider_axis.length_squared():
		return normal.normalized()
	var axis: Vector3 = guide_axis if guide_axis.length_squared() > EPSILON_SQUARED else collider_axis
	if axis.length_squared() <= EPSILON_SQUARED:
		return Vector3.UP
	var unit: Vector3 = axis.normalized()
	var reference: Vector3 = Vector3.UP if absf(unit.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	return unit.cross(reference).normalized()
