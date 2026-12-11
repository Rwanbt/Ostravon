extends RefCounted
## Static, length-preserving correction against the fitted rest body.
## Local signed distances are not a global inside/outside certificate.
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const SEARCH_M: float = 0.020
const INWARD_TOLERANCE: float = 0.00025
const PIN_TOLERANCE: float = 0.002
const LENGTH_TOLERANCE: float = 0.000002
const ROOT_MATCH_M: float = 0.00005
const QUERY_MARGIN_M: float = 0.000005
const TURN_STEPS: Array[float] = [0.15,0.3,0.5,0.8,1.2,1.8,3.0]

static func correct(fitted: Dictionary, curves: Dictionary, surface: PickSurface) -> Dictionary:
	if surface==null or not surface.is_rest_pose() or not surface.prepare_contacts() or curves.is_empty():
		return {}
	if not fitted.get("positions") is PackedVector3Array or not fitted.get("frames") is Array:
		return {}
	if fitted.positions.size()!=Set.ROOT_COUNT or fitted.frames.size()!=Set.ROOT_COUNT:
		return {}
	var revision: int = surface.geometry_revision()
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: Variant in curves:
		if not id is int or not curves[id] is PackedVector3Array or not Set.valid_curve(id,curves[id]):
			return {}
		if not fitted.frames[id] is Basis or not fitted.positions[id].is_finite():
			return {}
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		if not _valid_frame(frame.basis):
			return {}
		var root_contact: Dictionary = surface.nearest_contact(frame.origin,ROOT_MATCH_M)
		if root_contact.is_empty() or root_contact.normal.dot(frame.basis.y)<0.5:
			return {}
		var corrected: PackedVector3Array = _correct_guide(frame,curves[id],surface)
		if not Set.valid_curve(id,corrected):
			return {}
		result[id] = corrected
	return result if surface.geometry_revision()==revision else {}

static func _valid_frame(frame: Basis) -> bool:
	return frame.is_finite() and absf(frame.determinant()-1.0)<0.001 and absf(frame.x.length_squared()-1.0)<0.001 and absf(frame.y.length_squared()-1.0)<0.001 and absf(frame.z.length_squared()-1.0)<0.001 and absf(frame.x.dot(frame.y))<0.001 and absf(frame.x.dot(frame.z))<0.001 and absf(frame.y.dot(frame.z))<0.001

static func _correct_guide(frame: Transform3D, source: PackedVector3Array, surface: PickSurface) -> PackedVector3Array:
	var result := PackedVector3Array([source[0],source[1]])
	var start: Vector3 = frame*source[1]
	var start_contact: Dictionary = surface.nearest_contact(start,SEARCH_M)
	if _inward(start_contact,PIN_TOLERANCE) or _inward(surface.nearest_contact(frame*source[0].lerp(source[1],0.5),SEARCH_M),PIN_TOLERANCE):
		return PackedVector3Array()
	var previous: Vector3 = frame.basis*(source[1]-source[0]).normalized()
	var raw_max: float = 0.0
	for index: int in range(2,source.size()):
		raw_max = maxf(raw_max,(source[index-1]-source[index-2]).angle_to(source[index]-source[index-1]))
	var turn_limit: float = maxf(PI*0.5,minf(deg_to_rad(110.0),raw_max+deg_to_rad(5.0))) if raw_max<=deg_to_rad(110.0) else raw_max
	for index: int in range(2,source.size()):
		var edge: Vector3 = source[index]-source[index-1]
		var length: float = edge.length()
		var desired: Vector3 = (frame.basis*edge).normalized()
		var choice: Dictionary = _select_edge(frame,result[-1],length,desired,previous,start_contact,surface,turn_limit)
		if choice.is_empty():
			return PackedVector3Array()
		var next_point: Vector3 = choice.local
		if absf(next_point.distance_to(result[-1])-length)>LENGTH_TOLERANCE:
			return PackedVector3Array()
		previous = (frame.basis*(next_point-result[-1])).normalized()
		result.append(next_point)
		start_contact = choice.end_contact
	return result

static func _inward(contact: Dictionary, tolerance: float = INWARD_TOLERANCE) -> bool:
	return contact.get("sign_reliable",false) and contact.signed_distance < -tolerance

## Evaluate the final float32 local endpoint, not an idealized world point.
## Unknown nearest signs do not imply exterior; reject every observed free
## edge crossing, including unsigned crossings.
static func _trial(frame: Transform3D, local_start: Vector3, length: float, direction: Vector3, start_contact: Dictionary, surface: PickSurface) -> Dictionary:
	var local_end: Vector3 = local_start+(frame.basis.transposed()*direction).normalized()*length
	var a: Vector3 = frame*local_start
	var b: Vector3 = frame*local_end
	var end_contact: Dictionary = surface.nearest_contact(b,SEARCH_M)
	var midpoint: Vector3 = a.lerp(b,0.5)
	var start_distance: float = start_contact.get("distance",SEARCH_M)
	var end_distance: float = end_contact.get("distance",SEARCH_M)
	var middle_contact: Dictionary = {}
	var hit: Dictionary = {}
	# Any chord intersection requires d(a,S)+d(b,S)<=|ab|. A midpoint
	# with a positive lower bound cannot have an inward reliable sign
	# unless both endpoints are deep inside; still query midpoint for
	# the diagnostic sign band unless distance certifies it is outside it.
	if start_distance<=SEARCH_M+length*0.5 or end_distance<=SEARCH_M+length*0.5:
		middle_contact = surface.nearest_contact(midpoint,SEARCH_M)
	if start_distance+end_distance<=a.distance_to(b)+QUERY_MARGIN_M:
		hit = surface.segment_contact(a,b)
	var valid: bool = hit.is_empty() and not _inward(end_contact) and not _inward(middle_contact)
	return {"local":local_end,"end_contact":end_contact,"middle_contact":middle_contact,"hit":hit,"valid":valid}

static func _select_edge(frame: Transform3D, local_start: Vector3, length: float, desired: Vector3, previous: Vector3, start_contact: Dictionary, surface: PickSurface, turn_limit: float) -> Dictionary:
	var initial: Vector3 = _bounded_direction(previous,desired,turn_limit)
	var trial: Dictionary = _trial(frame,local_start,length,initial,start_contact,surface)
	if trial.valid:
		return trial
	var normals: Array[Vector3] = []
	for contact: Dictionary in [trial.hit,trial.middle_contact,trial.end_contact,start_contact]:
		if contact.get("sign_reliable",false) and contact.normal.length_squared()>0.5:
			var normal: Vector3 = contact.normal.normalized()
			var duplicate: bool = false
			for existing: Vector3 in normals:
				if existing.dot(normal)>0.98:
					duplicate = true
					break
			if not duplicate:
				normals.append(normal)
	normals.append(frame.basis.y)
	# Minimal deflection first; larger outward turns only on failure.
	for strength: float in TURN_STEPS:
		var best: Dictionary = {}
		var best_score: float = -INF
		for normal: Vector3 in normals:
			var direction: Vector3 = (desired+normal*strength).normalized()
			if direction.length_squared()<0.5:
				continue
			direction = _bounded_direction(previous,direction,turn_limit)
			var candidate: Dictionary = _trial(frame,local_start,length,direction,start_contact,surface)
			if candidate.valid:
				var score: float = desired.dot(direction)+0.15*previous.dot(direction)
				if score>best_score:
					best_score = score
					best = candidate
		if not best.is_empty():
			return best
	return _fallback(frame,local_start,length,desired,previous,normals,start_contact,surface,turn_limit)

static func _bounded_direction(previous: Vector3, desired: Vector3, turn_limit: float) -> Vector3:
	# Reserve a tiny angular margin for reconstructing the float32 local edge.
	return Guide.turn_toward(previous,desired,turn_limit-0.0001)

static func _fallback(frame: Transform3D, local_start: Vector3, length: float, desired: Vector3, previous: Vector3, normals: Array[Vector3], start_contact: Dictionary, surface: PickSurface, turn_limit: float) -> Dictionary:
	var directions: Array[Vector3] = normals.duplicate()
	directions.append(previous)
	# Deterministic bounded spherical search for a way around concave features.
	for index: int in 32:
		var y: float = 1.0-2.0*(float(index)+0.5)/32.0
		var radius: float = sqrt(1.0-y*y)
		var phase: float = float(index)*2.399963229728653
		directions.append(Vector3(cos(phase)*radius,y,sin(phase)*radius))
	directions.sort_custom(func(a: Vector3,b: Vector3) -> bool:
		return a.dot(desired)+0.15*a.dot(previous)>b.dot(desired)+0.15*b.dot(previous))
	for direction: Vector3 in directions:
		var trial: Dictionary = _trial(frame,local_start,length,_bounded_direction(previous,direction,turn_limit),start_contact,surface)
		if trial.valid:
			return trial
	return {}
