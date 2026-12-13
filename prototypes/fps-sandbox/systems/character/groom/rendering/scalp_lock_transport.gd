extends RefCounted
## Opt-in transport for free daughter strands in a coherent ringlet.
## Targets keep the parent's indexed phase; reconstruction preserves each
## scaled edge rather than shortening the strand when its offsets gather.
## No collision or attachment solve. Callers must exclude pinned strands.
const MAX_POINTS: int = 64
const MIN_EDGE_M: float = 0.000001
const MAX_ARC_M: float = 1.000002
const MIN_NORMAL_DOT: float = 0.25
const GATHER_START_M: float = 0.004
const GATHER_END_M: float = 0.045
const TIP_RESIDUAL: float = 0.04
const MID_RESIDUAL: float = 0.10
const LENGTH_TOLERANCE_M: float = 0.000002
const RELATIVE_LENGTH_TOLERANCE: float = 0.001
const MIN_DIRECTION_DOT: float = 0.35


static func transport(points: PackedVector3Array,parent_normal: Vector3,root: Vector3,normal: Vector3,length_scale: float,strength: float,spread: float = 0.0) -> PackedVector3Array:
	if points.size()<4 or points.size()>MAX_POINTS or not root.is_finite() or not points[0].is_finite():
		return PackedVector3Array()
	if not _unit(parent_normal) or not _unit(normal) or parent_normal.dot(normal)<MIN_NORMAL_DOT:
		return PackedVector3Array()
	if not is_finite(length_scale) or length_scale<=0.0 or length_scale>4.0 or not is_finite(strength) or strength<0.0 or strength>1.0 or not is_finite(spread) or spread<0.0 or spread>1.0:
		return PackedVector3Array()
	var arc: PackedFloat64Array = _arc(points)
	if arc.is_empty() or (points[1]-points[0]).dot(parent_normal)<=0.0:
		return PackedVector3Array()
	var rotation := Quaternion(parent_normal,normal)
	var result := PackedVector3Array()
	result.resize(points.size())
	result[0] = root
	result[1] = root+rotation*(points[1]-points[0])*length_scale
	if (result[1]-root).dot(normal)<=0.0:
		return PackedVector3Array()
	if strength==0.0 or (root==points[0] and normal==parent_normal):
		for i: int in range(2,points.size()):
			result[i] = root+rotation*(points[i]-points[0])*length_scale
	else:
		_gather(points,arc,result,rotation,length_scale,strength,spread)
	return result if _valid_lengths(points,arc,result,length_scale) else PackedVector3Array()


static func _gather(points: PackedVector3Array,arc: PackedFloat64Array,result: PackedVector3Array,rotation: Quaternion,scale: float,strength: float,spread: float) -> void:
	var parent_root: Vector3 = points[0]
	var root_offset: Vector3 = result[0]-parent_root
	var scaled_arc: float = arc[-1]*scale
	var fade_end: float = minf(GATHER_END_M,scaled_arc*0.45)
	var fade_start: float = minf(GATHER_START_M,fade_end*0.25)
	var distal_rotation: Quaternion = Quaternion.IDENTITY.slerp(rotation,1.0-strength)
	for i: int in range(2,points.size()):
		var distance: float = arc[i]*scale
		var gather: float = smoothstep(fade_start,fade_end,distance)
		var turn: Quaternion = distal_rotation if gather>=1.0 else Quaternion.IDENTITY.slerp(rotation,1.0-strength*gather)
		var residual: float = lerpf(MID_RESIDUAL,TIP_RESIDUAL,smoothstep(0.75,1.0,arc[i]/arc[-1]))
		# Independent residual follicle offset; never alters distal rotation.
		if spread>0.0:
			residual = lerpf(residual,1.0,spread)
		var target: Vector3 = parent_root+turn*(points[i]-parent_root)*scale
		target += root_offset*(1.0-strength*gather*(1.0-residual))
		var reference: Vector3 = turn*(points[i]-points[i-1]).normalized()
		var direction: Vector3 = _direction(result[i-1],target,reference)
		result[i] = result[i-1]+direction*(arc[i]-arc[i-1])*scale


static func _direction(previous: Vector3,target: Vector3,reference: Vector3) -> Vector3:
	var delta: Vector3 = target-previous
	if delta.length_squared()<MIN_EDGE_M*MIN_EDGE_M:
		return reference
	var direction: Vector3 = delta.normalized()
	# A target can fall behind an exact-length edge during gathering. Bound
	# the turn against the corresponding parent tangent to avoid a fold.
	var alignment: float = direction.dot(reference)
	if alignment>=MIN_DIRECTION_DOT:
		return direction
	var lateral: Vector3 = direction.slide(reference).normalized()
	if lateral.length_squared()<0.5:
		return reference
	return (reference*MIN_DIRECTION_DOT+lateral*sqrt(1.0-MIN_DIRECTION_DOT*MIN_DIRECTION_DOT)).normalized()


static func _arc(points: PackedVector3Array) -> PackedFloat64Array:
	var arc := PackedFloat64Array()
	arc.resize(points.size())
	for i: int in range(1,points.size()):
		var edge: float = points[i].distance_to(points[i-1])
		if not points[i].is_finite() or not is_finite(edge) or edge<MIN_EDGE_M:
			return PackedFloat64Array()
		arc[i] = arc[i-1]+edge
		if arc[i]>MAX_ARC_M:
			return PackedFloat64Array()
	return arc if arc[-1]>=0.001 else PackedFloat64Array()


static func _valid_lengths(points: PackedVector3Array,arc: PackedFloat64Array,result: PackedVector3Array,scale: float) -> bool:
	var actual: float = 0.0
	for i: int in range(1,result.size()):
		var edge: float = result[i].distance_to(result[i-1])
		var expected: float = points[i].distance_to(points[i-1])*scale
		if not result[i].is_finite() or not is_finite(edge) or edge<MIN_EDGE_M or absf(edge-expected)>maxf(LENGTH_TOLERANCE_M,expected*RELATIVE_LENGTH_TOLERANCE):
			return false
		actual += edge
	return absf(actual-arc[-1]*scale)<=maxf(LENGTH_TOLERANCE_M,arc[-1]*scale*RELATIVE_LENGTH_TOLERANCE)


static func _unit(normal: Vector3) -> bool:
	return normal.is_finite() and absf(normal.length_squared()-1.0)<=0.001
