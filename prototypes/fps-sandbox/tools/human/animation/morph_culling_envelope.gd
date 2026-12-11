extends RefCounted
## Offline geometry helper for the morph-culling diagnostic.
##
## It owns only union, containment, compactness and timing arithmetic. Pose
## sampling and vertex extraction stay in the diagnostic; this file never
## touches the scene tree, runtime systems or production bounds.

const MICROSECONDS_PER_MILLISECOND := 1000.0


func empty_union() -> AABB:
	return AABB()


func expand(union: AABB, bounds: AABB) -> AABB:
	if bounds.size == Vector3.ZERO:
		return union
	if union.size == Vector3.ZERO:
		return bounds
	var minimum := union.position.min(bounds.position)
	var maximum := (union.position + union.size).max(bounds.position + bounds.size)
	return AABB(minimum, maximum - minimum)


func compactness(union: AABB, control: AABB) -> Dictionary:
	var union_volume := _volume(union)
	var control_volume := _volume(control)
	var union_diagonal := union.size.length()
	var control_diagonal := control.size.length()
	return {
		"union_aabb": _aabb_to_array(union),
		"control_aabb": _aabb_to_array(control),
		"union_volume_m3": union_volume,
		"control_volume_m3": control_volume,
		"volume_ratio": union_volume / control_volume if control_volume > 0.0 else 0.0,
		"union_diagonal_m": union_diagonal,
		"control_diagonal_m": control_diagonal,
		"diagonal_ratio": union_diagonal / control_diagonal if control_diagonal > 0.0 else 0.0,
		"union_extents_m": [union.size.x, union.size.y, union.size.z],
	}


func containment(union: AABB, vertices: PackedVector3Array) -> Dictionary:
	if union.size == Vector3.ZERO:
		return {"vertices": vertices.size(), "outside": vertices.size(),
			"inside_fraction": 0.0, "max_outside_m": 0.0}
	var outside := 0
	var maximum_outside := 0.0
	for vertex: Vector3 in vertices:
		if union.has_point(vertex):
			continue
		outside += 1
		maximum_outside = maxf(maximum_outside, _outside_distance(union, vertex))
	return {
		"vertices": vertices.size(),
		"outside": outside,
		"inside_fraction": 1.0 - float(outside) / maxi(vertices.size(), 1),
		"max_outside_m": maximum_outside,
	}


func timing(samples_us: Array) -> Dictionary:
	if samples_us.is_empty():
		return {"samples": 0, "total_ms": 0.0, "average_ms": 0.0, "max_ms": 0.0}
	var total := 0
	var maximum := 0
	for sample: int in samples_us:
		total += sample
		maximum = maxi(maximum, sample)
	return {
		"samples": samples_us.size(),
		"total_ms": total / MICROSECONDS_PER_MILLISECOND,
		"average_ms": total / MICROSECONDS_PER_MILLISECOND / samples_us.size(),
		"max_ms": maximum / MICROSECONDS_PER_MILLISECOND,
	}


func _volume(bounds: AABB) -> float:
	if bounds.size == Vector3.ZERO:
		return 0.0
	return bounds.size.x * bounds.size.y * bounds.size.z


func _outside_distance(bounds: AABB, point: Vector3) -> float:
	var minimum := bounds.position
	var maximum := bounds.position + bounds.size
	var closest := point.clamp(minimum, maximum)
	return point.distance_to(closest)


func _aabb_to_array(bounds: AABB) -> Array:
	return [[bounds.position.x, bounds.position.y, bounds.position.z],
		[bounds.size.x, bounds.size.y, bounds.size.z]]
