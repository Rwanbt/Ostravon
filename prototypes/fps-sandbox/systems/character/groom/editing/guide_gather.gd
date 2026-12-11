extends RefCounted
## Authoring-only gather. Each guide retains its arc and two pins. A common
## point is accepted only when every chosen handle reaches it within tolerance.
## No elastic constraint or accessory is implied by the resulting document.
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const TOLERANCE_M: float = 0.005
const HANDLE_TIE_EPSILON_M: float = 0.000002

static func handle_index(points: PackedVector3Array, fraction: float) -> int:
	var guide := Guide.new()
	if not guide.initialize(points) or not is_finite(fraction) or fraction<0.25 or fraction>1.0:
		return -1
	var target: float = guide.arc_length()*fraction
	var arc: float = guide.lengths[0]
	var best: int = 2
	var distance: float = INF
	for index: int in range(2,points.size()):
		arc += guide.lengths[index-1]
		# Equal-distance handles must not switch after floating-point
		# reconstruction of the same rest lengths.
		if absf(arc-target)<distance-HANDLE_TIE_EPSILON_M:
			distance = absf(arc-target)
			best = index
	return best

static func centroid(sources: Dictionary, frames: Dictionary, fraction: float) -> Vector3:
	if sources.size()<2:
		return Vector3.INF
	var center: Vector3 = Vector3.ZERO
	for id: int in sources:
		var points: PackedVector3Array = sources[id]
		var handle: int = handle_index(points,fraction)
		if handle<0 or not frames.has(id) or not frames[id].is_finite():
			return Vector3.INF
		center += frames[id]*points[handle]
	return center/float(sources.size())

static func gather(sources: Dictionary, frames: Dictionary, target: Vector3, fraction: float) -> Dictionary:
	if sources.size()<2 or not target.is_finite():
		return {}
	var changes: Dictionary = {}
	var maximum: float = 0.0
	for id: int in sources:
		var source: PackedVector3Array = sources[id]
		var index: int = handle_index(source,fraction)
		if index<0 or not frames.has(id) or not frames[id].is_finite():
			return {}
		var frame: Transform3D = frames[id]
		if absf(frame.basis.determinant()-1.0)>0.001:
			return {}
		var result: PackedVector3Array = Edit.grab(source,index,frame.affine_inverse()*target,1.0)
		if not Set.valid_curve(id,result):
			return {}
		var error: float = (frame*result[index]).distance_to(target)
		maximum = maxf(maximum,error)
		if error>TOLERANCE_M:
			return {"valid":false,"max_error_m":maximum,"failed_id":id}
		changes[id] = result
	return {"valid":true,"changes":changes,"max_error_m":maximum}
