extends RefCounted
## Pure authoring operation. Positions and directions use the common body frame;
## handles are local curve indices. Each attachment is on a finite-radius ring.
## No collision simulation, fibre thickness or scalp clearance guarantee.
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
const MAX_GUIDES: int = 24
const MIN_RADIUS_M: float = 0.0005
const MAX_RADIUS_M: float = 0.05
const TOLERANCE_M: float = 0.000002
const MAX_TURN: float = PI*55.0/180.0
const MAX_ARC: float = 2.4
const TAIL_BLEND_EDGES: int = 6


## Mode 0 gathers selected guides into a ponytail. Fraction selects the
## nearest authored arc-length handle. Unsupported modes and infeasible inputs
## fail atomically, without modifying the source arrays.
static func style(data: Dictionary, target: Vector3, direction: Vector3, fraction: float, radius: float, mode: int = 0) -> Dictionary:
	if mode!=0 or not target.is_finite() or not direction.is_finite() or direction.length_squared()<0.000000000001:
		return {}
	if not is_finite(fraction) or fraction<0.25 or fraction>0.9 or not is_finite(radius) or radius<MIN_RADIUS_M or radius>MAX_RADIUS_M:
		return {}
	var input: Dictionary = _prepare(data,fraction)
	if input.is_empty():
		return {}
	var axis: Vector3 = direction.normalized()
	if not axis.is_finite() or axis.length_squared()<0.5:
		return {}
	var slots: Dictionary = _slots(input,target,axis,radius)
	var changes: Dictionary = {}
	var handles: Dictionary = {}
	var max_segment: float = 0.0
	var max_attach: float = 0.0
	for id: int in input:
		var entry: Dictionary = input[id]
		var result: Dictionary = _build(entry,id,slots[id],axis)
		if result.is_empty():
			return {}
		changes[id] = result.points
		handles[id] = entry.handle
		max_segment = maxf(max_segment,result.segment_error)
		max_attach = maxf(max_attach,result.attach_error)
	return {"changes":changes,"center":target,"axis":axis,"radius_m":radius,
		"handles":handles,"max_segment_error_m":max_segment,"max_attach_error_m":max_attach}


static func _prepare(data: Dictionary, fraction: float) -> Dictionary:
	if not data.get("sources") is Dictionary or not data.get("frames") is Dictionary:
		return {}
	if data.sources.size()<2 or data.sources.size()>MAX_GUIDES:
		return {}
	var ids: Array[int] = []
	for id: Variant in data.sources:
		if not id is int:
			return {}
		ids.append(id)
	ids.sort()
	var result: Dictionary = {}
	for id: int in ids:
		var source: Variant = data.sources[id]
		var frame: Variant = data.frames.get(id)
		if not source is PackedVector3Array or not frame is Transform3D or not Set.valid_curve(id,source):
			return {}
		if not frame.is_finite() or frame.basis.determinant()<=0.0 or not frame.basis.is_equal_approx(frame.basis.orthonormalized()):
			return {}
		var handle: int = Gather.handle_index(source,fraction)
		if handle<2 or handle>source.size()-3:
			return {}
		var guide := Guide.new()
		if not guide.initialize(source):
			return {}
		result[id] = {"source":source,"frame":frame,"handle":handle,"lengths":guide.lengths,
			"pin":frame*source[1],"tangent":(frame.basis*(source[1]-source[0])).normalized()}
	return result


static func _slots(input: Dictionary, target: Vector3, axis: Vector3, radius: float) -> Dictionary:
	var side: Vector3 = Vector3.RIGHT.slide(axis).normalized()
	if absf(axis.dot(Vector3.RIGHT))>0.9:
		side = Vector3.UP.slide(axis).normalized()
	var depth: Vector3 = axis.cross(side).normalized()
	var ids: Array[int] = []
	ids.assign(input.keys())
	var angles: Dictionary = {}
	for id: int in ids:
		var delta: Vector3 = input[id].pin-target
		angles[id] = atan2(delta.dot(depth),delta.dot(side))
	ids.sort_custom(func(a: int,b: int) -> bool: return angles[a]<angles[b] if angles[a]!=angles[b] else a<b)
	var phase: float = 0.0
	# Fit the common angular offset rather than shifting members by root ID.
	var alignment := Vector2.ZERO
	for slot: int in ids.size():
		var angle: float = angles[ids[slot]]-TAU*float(slot)/ids.size()
		alignment += Vector2(cos(angle),sin(angle))
	if alignment.length_squared()>0.000001:
		phase = alignment.angle()
	var slots: Dictionary = {}
	for slot: int in ids.size():
		var angle: float = phase+TAU*float(slot)/ids.size()
		slots[ids[slot]] = target+radius*(side*cos(angle)+depth*sin(angle))
	return slots


static func _build(entry: Dictionary, id: int, attachment: Vector3, axis: Vector3) -> Dictionary:
	var chord: Vector3 = attachment-entry.pin
	var distance: float = chord.length()
	if not is_finite(distance) or distance<TOLERANCE_M:
		return {}
	var lengths: PackedFloat32Array = entry.lengths.slice(1,entry.handle)
	var arc: Dictionary = _arc(lengths,distance)
	if arc.is_empty():
		return {}
	var forward: Vector3 = chord/distance
	var bow: Vector3 = _bow(forward,entry.tangent,axis,arc)
	var body: PackedVector3Array = _approach(entry.pin,forward,bow,lengths,arc)
	if body.is_empty():
		return {}
	var tangent: Vector3 = (body[-1]-body[-2]).normalized()
	var tail_edges: int = entry.lengths.size()-entry.handle
	var tail_blend: int = mini(tail_edges,TAIL_BLEND_EDGES)
	for index: int in range(tail_edges):
		var weight: float = smoothstep(0.0,1.0,float(index+1)/tail_blend)
		var aim: Vector3 = Guide.turn_toward(tangent,axis,tangent.angle_to(axis)*weight)
		body.append(body[-1]+aim*entry.lengths[entry.handle+index])
	var local: PackedVector3Array = entry.source.duplicate()
	var inverse: Transform3D = entry.frame.affine_inverse()
	for index: int in range(2,local.size()):
		local[index] = inverse*body[index-1]
	return _measure(id,entry,local,attachment,axis)


## All approach edges are chords of one circle. Solve its curvature so the
## end-to-end chord matches the requested handle while retaining each edge.
static func _arc(lengths: PackedFloat32Array, distance: float) -> Dictionary:
	var total: float = 0.0
	for length: float in lengths:
		total += length
	if distance>total+TOLERANCE_M:
		return {}
	if total-distance<=0.0000001:
		return {"curvature":0.0,"angle":0.0}
	var upper: float = MAX_ARC/total
	if _angle(lengths,upper)>MAX_ARC:
		var lower: float = 0.0
		for iteration: int in 32:
			var middle: float = (lower+upper)*0.5
			if _angle(lengths,middle)>MAX_ARC:
				upper = middle
			else:
				lower = middle
		upper = lower
	if _chord(lengths,upper)>distance+0.0000001:
		return {}
	var lower: float = 0.0
	for iteration: int in 40:
		var middle: float = (lower+upper)*0.5
		if _chord(lengths,middle)>distance:
			lower = middle
		else:
			upper = middle
	var curvature: float = (lower+upper)*0.5
	return {"curvature":curvature,"angle":_angle(lengths,curvature)}


static func _angle(lengths: PackedFloat32Array, curvature: float) -> float:
	var angle: float = 0.0
	for length: float in lengths:
		angle += 2.0*asin(clampf(length*curvature*0.5,-1.0,1.0))
	return angle


static func _chord(lengths: PackedFloat32Array, curvature: float) -> float:
	return 2.0*sin(_angle(lengths,curvature)*0.5)/curvature


static func _bow(forward: Vector3, tangent: Vector3, axis: Vector3, arc: Dictionary) -> Vector3:
	# The start and end tangents lie on opposite sides of the chord. Fit the
	# bow to both directions so the root and tail do not have sharp bends.
	var side: Vector3 = Vector3.RIGHT.slide(forward).normalized()
	if absf(forward.dot(Vector3.RIGHT))>0.9:
		side = Vector3.UP.slide(forward).normalized()
	var depth: Vector3 = forward.cross(side).normalized()
	var best: Vector3 = side
	var best_score: float = INF
	for index: int in 32:
		var angle: float = TAU*float(index)/32.0
		var candidate: Vector3 = side*cos(angle)+depth*sin(angle)
		var first: Vector3 = forward*cos(arc.angle*0.5)+candidate*sin(arc.angle*0.5)
		var last: Vector3 = forward*cos(arc.angle*0.5)-candidate*sin(arc.angle*0.5)
		var score: float = first.angle_to(tangent)*2.0+last.angle_to(axis)
		if score<best_score:
			best_score = score
			best = candidate
	return best


static func _approach(pin: Vector3, forward: Vector3, bow: Vector3, lengths: PackedFloat32Array, arc: Dictionary) -> PackedVector3Array:
	var points := PackedVector3Array([pin])
	var angle: float = -arc.angle*0.5
	for length: float in lengths:
		var turn: float = 2.0*asin(clampf(length*arc.curvature*0.5,-1.0,1.0))
		var middle: float = angle+turn*0.5
		points.append(points[-1]+length*(forward*cos(middle)-bow*sin(middle)))
		angle += turn
	return points


static func _measure(id: int, entry: Dictionary, points: PackedVector3Array, attachment: Vector3, axis: Vector3) -> Dictionary:
	if not Set.valid_curve(id,points):
		return {}
	var max_error: float = 0.0
	var previous: Vector3 = (points[1]-points[0]).normalized()
	for index: int in range(1,points.size()):
		var edge: Vector3 = points[index]-points[index-1]
		max_error = maxf(max_error,absf(edge.length()-entry.lengths[index-1]))
		if previous.angle_to(edge.normalized())>MAX_TURN:
			return {}
		previous = edge.normalized()
	var attach_error: float = (entry.frame*points[entry.handle]).distance_to(attachment)
	if max_error>TOLERANCE_M or attach_error>TOLERANCE_M or (entry.frame.basis*previous).dot(axis)<0.99999:
		return {}
	return {"points":points,"segment_error":max_error,"attach_error":attach_error}
