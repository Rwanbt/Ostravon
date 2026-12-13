extends RefCounted
## Transport body-local parent polyline to a neighboring sampled follicle.
## The shortest-arc normal rotation is full at the first edge, then fades
## over the scaled arc length. Distal directions retain the parent drape.
## No collision or pin solve; attached strands must use the existing path.
const FULL_ROTATION_M: float = 0.005
const FADE_END_M: float = 0.050
const MAX_POINTS: int = 64
const MIN_EDGE_M: float = 0.000001

static func transport(points: PackedVector3Array,parent_normal: Vector3,root: Vector3,normal: Vector3,length_scale: float,strength: float = 1.0) -> PackedVector3Array:
	if points.size()<4 or points.size()>MAX_POINTS or not root.is_finite() or not points[0].is_finite():
		return PackedVector3Array()
	if not _unit(parent_normal) or not _unit(normal) or parent_normal.dot(normal)<0.25:
		return PackedVector3Array()
	if not is_finite(length_scale) or length_scale<=0.0 or length_scale>4.0 or not is_finite(strength) or strength<0.0 or strength>1.0:
		return PackedVector3Array()
	var rotation := Quaternion(parent_normal,normal)
	var result := PackedVector3Array()
	result.resize(points.size())
	result[0] = root
	var arc: float = 0.0
	# Identity and zero-strength paths retain the original arithmetic exactly.
	var rigid: bool = strength==0.0 or parent_normal==normal
	var distal_rotation: Quaternion = Quaternion.IDENTITY if strength==1.0 else Quaternion.IDENTITY.slerp(rotation,1.0-strength)
	for i: int in range(1,points.size()):
		var edge: Vector3 = points[i]-points[i-1]
		var distance: float = edge.length()
		if not points[i].is_finite() or not is_finite(distance) or distance<MIN_EDGE_M:
			return PackedVector3Array()
		var midpoint: float = (arc+distance*0.5)*length_scale
		arc += distance
		if arc>1.000002:
			return PackedVector3Array()
		if rigid or i==1 or midpoint<=FULL_ROTATION_M:
			# Preserve the exact historic first edge, and rigid prefix.
			result[i] = root+rotation*(points[i]-points[0])*length_scale
		elif midpoint>=FADE_END_M:
			var delta: Vector3 = edge if strength==1.0 else distal_rotation*edge
			result[i] = result[i-1]+delta*length_scale
		else:
			var influence: float = 1.0-strength*smoothstep(FULL_ROTATION_M,FADE_END_M,midpoint)
			var local_rotation: Quaternion = Quaternion.IDENTITY.slerp(rotation,influence)
			result[i] = result[i-1]+(local_rotation*edge)*length_scale
		if not result[i].is_finite():
			return PackedVector3Array()
	if arc<0.001 or (result[1]-root).dot(normal)<=0.0:
		return PackedVector3Array()
	return result

static func _unit(normal: Vector3) -> bool:
	return normal.is_finite() and absf(normal.length_squared()-1.0)<=0.001
