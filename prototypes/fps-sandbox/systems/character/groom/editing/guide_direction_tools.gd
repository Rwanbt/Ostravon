extends RefCounted
## Orient the local XZ flow without flattening the authored texture.
## The first edge stays pinned; almost vertical/ambiguous flow is a no-op.
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const MAX_YAW: float = PI / 3.0
const RAMP_FRACTION: float = 0.45
const MIN_LATERAL_FLOW: float = 0.05
const FULL_LATERAL_FLOW: float = 0.15

static func orient(points: PackedVector3Array, local_direction: Vector3, weight: float) -> PackedVector3Array:
	if not is_finite(weight) or weight<0.0 or weight>1.0 or not local_direction.is_finite():
		return PackedVector3Array()
	var target: Vector3 = Vector3(local_direction.x,0.0,local_direction.z)
	var target_length: float = target.length()
	if not is_finite(target_length) or target_length<Guide.EPSILON or not Set.valid_curve(0,points):
		return PackedVector3Array()
	if weight==0.0:
		return points.duplicate()
	var guide := Guide.new()
	if not guide.initialize(points):
		return PackedVector3Array()
	var editable_length: float = guide.arc_length()-guide.lengths[0]
	var ramp: float = editable_length*RAMP_FRACTION
	var flow: Vector3 = _lateral_flow(points,guide.lengths,ramp)
	var lateral_ratio: float = flow.length()/ramp
	if lateral_ratio<=MIN_LATERAL_FLOW:
		return points.duplicate()
	flow = flow.normalized()
	target /= target_length
	var yaw: float = atan2(flow.cross(target).y,flow.dot(target))
	# Fade around the antipode: shortest-turn sign is undefined there.
	# An intermediate stroke can resolve a full reversal without a spatial jump.
	var antipode_weight: float = smoothstep(0.0,deg_to_rad(15.0),PI-absf(yaw))
	yaw = clampf(yaw,-MAX_YAW,MAX_YAW)*weight*smoothstep(MIN_LATERAL_FLOW,FULL_LATERAL_FLOW,lateral_ratio)*antipode_weight
	if absf(yaw)<Guide.EPSILON:
		return points.duplicate()
	return _rotate_edges(points,guide.lengths,ramp,yaw)

static func _lateral_flow(points: PackedVector3Array, lengths: PackedFloat32Array, ramp: float) -> Vector3:
	var flow := Vector3.ZERO
	var remaining: float = ramp
	for index: int in range(1,lengths.size()):
		var amount: float = minf(remaining,lengths[index])
		var edge: Vector3 = points[index+1]-points[index]
		flow += Vector3(edge.x,0.0,edge.z)*(amount/lengths[index])
		remaining -= amount
		if remaining<=0.0:
			break
	return flow

static func _rotate_edges(points: PackedVector3Array, lengths: PackedFloat32Array, ramp: float, yaw: float) -> PackedVector3Array:
	var result := PackedVector3Array([points[0],points[1]])
	var arc: float = 0.0
	for index: int in range(1,lengths.size()):
		var fraction: float = clampf((arc+lengths[index]*0.5)/ramp,0.0,1.0)
		var edge: Vector3 = (points[index+1]-points[index]).rotated(Vector3.UP,yaw*smoothstep(0.0,1.0,fraction))
		var next_point: Vector3 = result[-1]+edge
		# Keep the original local height exactly instead of accumulating roundoff.
		next_point.y = points[index+1].y
		result.append(next_point)
		arc += lengths[index]
	return result if Set.valid_curve(0,result) else PackedVector3Array()
