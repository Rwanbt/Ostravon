extends RefCounted
## Parallel transport prevents the abrupt ribbon flips caused by crossing
## every segment tangent with the original scalp normal.
const EPSILON: float=0.000001

static func transport(points: PackedVector3Array,initial_side: Vector3) -> Array[Basis]:
	var frames: Array[Basis]=[]
	if points.size()<2 or not initial_side.is_finite():
		return frames
	var tangent: Vector3=(points[1]-points[0]).normalized()
	if tangent.length_squared()<EPSILON:
		return frames
	var side: Vector3=(initial_side-tangent*initial_side.dot(tangent)).normalized()
	if side.length_squared()<EPSILON:
		side=tangent.cross(Vector3.RIGHT if absf(tangent.x)<0.8 else Vector3.UP).normalized()
	for index: int in points.size():
		var next: Vector3=(points[mini(index+1,points.size()-1)]-points[maxi(index-1,0)]).normalized()
		if next.length_squared()<EPSILON or tangent.dot(next)<-0.9999:
			return []
		side=Quaternion(tangent,next)*side
		side=(side-next*side.dot(next)).normalized()
		if side.length_squared()<EPSILON:
			return []
		frames.append(Basis(side,next,side.cross(next).normalized()))
		tangent=next
	return frames
