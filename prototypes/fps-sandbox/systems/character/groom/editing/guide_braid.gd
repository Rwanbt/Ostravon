extends RefCounted
## Exactly three guide polylines, braided in a common rigid body-space frame.
## Alternating adjacent transpositions: left over middle, right over middle.
## No collision simulation, scalp clearance, fibre thickness or physical tie.
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const LENGTH_TOLERANCE_M: float = 0.000002
const MIN_RADIUS_M: float = 0.0005
const MAX_RADIUS_M: float = 0.05
const MAX_TURNS: int = 8
const PHASE_SAMPLES: int = 32
const MIN_FREE_CHORD_RATIO: float = 0.75
const MIN_PHASE_SAMPLES: float = 4.0
const CROSS_EPSILON: float = 0.00000001


## Sources and frames correspond by array index; result curves use that same
## order and original follicle-local coordinates. Radius is adjacent slot
## spacing; turns counts pairs of crossings. Zero axial_length fits the
## largest conservative span. Empty result is an atomic rejection.
static func braid(sources: Array, frames: Array, axis: Vector3, turns: int = 2, radius: float = 0.005, axial_length: float = 0.0) -> Dictionary:
	if sources.size()!=3 or frames.size()!=3 or not axis.is_finite() or turns<1 or turns>MAX_TURNS or not is_finite(radius) or radius<MIN_RADIUS_M or radius>MAX_RADIUS_M or not is_finite(axial_length) or axial_length<0.0:
		return {}
	var input: Dictionary = _prepare(sources,frames,axis)
	if input.is_empty():
		return {}
	var layout: Dictionary = _layout(input,radius)
	if layout.is_empty():
		return {}
	var phases: Array[Dictionary] = _phases(layout.order,turns*2)
	var span: float = _span(input,layout,phases,radius,axial_length)
	var pitch: float = span/phases.size()
	if pitch<2.0*radius or pitch<input.max_edge*MIN_PHASE_SAMPLES:
		return {}
	var curves: Array[PackedVector3Array] = []
	var measured: Array[PackedVector3Array] = []
	var max_error: float = 0.0
	for id: int in 3:
		var path: PackedVector3Array = _reference(input,layout,phases,id,radius,pitch)
		var sampled: PackedVector3Array = _walk(path,input.lengths[id])
		if sampled.size()!=sources[id].size() or sampled[-1].z<layout.start_m+span:
			return {}
		var local: PackedVector3Array = sources[id].duplicate()
		var inverse: Transform3D = frames[id].affine_inverse()
		for index: int in range(2,local.size()):
			local[index] = inverse*(input.origin+layout.basis*sampled[index])
		if not Set.valid_curve(0,local):
			return {}
		var actual := PackedVector3Array()
		for index: int in range(1,local.size()):
			max_error = maxf(max_error,absf(local[index].distance_to(local[index-1])-input.lengths[id][index-1]))
			actual.append(layout.basis.transposed()*(frames[id]*local[index]-input.origin))
		if max_error>LENGTH_TOLERANCE_M or not _increasing(actual):
			return {}
		curves.append(local)
		measured.append(actual)
	var crossings: Array[Dictionary] = _crossings(measured)
	if not _qualified(crossings,phases,layout.start_m,pitch,radius):
		return {}
	return {"curves":curves,"axis":input.axis,"side":layout.basis.x,"depth":layout.basis.y,"origin":input.origin,"start_m":layout.start_m,"end_m":layout.start_m+span,"crossings":crossings,"max_segment_error_m":max_error}


static func _prepare(sources: Array, frames: Array, axis: Vector3) -> Dictionary:
	var lengths: Array[PackedFloat32Array] = []
	var remaining: Array[float] = []
	var pins := PackedVector3Array()
	var flow := PackedVector3Array()
	var origin: Vector3 = Vector3.ZERO
	var max_edge: float = 0.0
	for id: int in 3:
		if not sources[id] is PackedVector3Array or not frames[id] is Transform3D:
			return {}
		var frame: Transform3D = frames[id]
		var guide := Guide.new()
		if not frame.is_finite() or frame.basis.determinant()<=0.0 or not frame.basis.is_equal_approx(frame.basis.orthonormalized()) or not Set.valid_curve(0,sources[id]) or not guide.initialize(sources[id]):
			return {}
		var free: float = guide.arc_length()-guide.lengths[0]
		var chord: Vector3 = frame.basis*(sources[id][-1]-sources[id][1])
		if chord.length()<free*MIN_FREE_CHORD_RATIO:
			return {}
		# Reject a folded/strongly curled guide, not merely a short chord.
		for index: int in range(2,guide.lengths.size()):
			if (sources[id][index]-sources[id][index-1]).angle_to(sources[id][index+1]-sources[id][index])>PI*0.5:
				return {}
		lengths.append(guide.lengths)
		remaining.append(free)
		pins.append(frame*sources[id][1])
		origin += pins[-1]/3.0
		flow.append(chord)
		for index: int in range(1,guide.lengths.size()):
			max_edge = maxf(max_edge,guide.lengths[index])
	var direction: Vector3 = axis.normalized()
	if axis.length_squared()<0.000000000001:
		direction = (flow[0]+flow[1]+flow[2]).normalized()
	if direction.length_squared()<0.5:
		return {}
	for chord: Vector3 in flow:
		if chord.normalized().dot(direction)<0.5:
			return {}
	return {"lengths":lengths,"remaining":remaining,"pins":pins,"axis":direction,"origin":origin,"max_edge":max_edge}


static func _layout(input: Dictionary, radius: float) -> Dictionary:
	var side: Vector3 = Vector3.ZERO
	for first: int in 3:
		for second: int in range(first+1,3):
			var delta: Vector3 = (input.pins[second]-input.pins[first]).slide(input.axis)
			if delta.length_squared()>side.length_squared():
				side = delta
	if side.length()<radius*0.5 or side.length()>radius*12.0:
		return {}
	side = side.normalized()
	var basis := Basis(side,input.axis.cross(side).normalized(),input.axis)
	var pins := PackedVector3Array()
	for pin: Vector3 in input.pins:
		pins.append(basis.transposed()*(pin-input.origin))
	var order: Array[int] = [0,1,2]
	order.sort_custom(func(a: int,b: int) -> bool: return pins[a].x<pins[b].x)
	for slot: int in 2:
		if pins[order[slot+1]].x-pins[order[slot]].x<radius*0.2:
			return {}
	var start: float = -INF
	var approach: float = radius*2.0
	for slot: int in 3:
		var pin: Vector3 = pins[order[slot]]
		start = maxf(start,pin.z)
		approach = maxf(approach,Vector2(pin.x-(slot-1)*radius,pin.y).length())
	start += approach
	var lead: Array[float] = [0.0,0.0,0.0]
	for slot: int in 3:
		lead[order[slot]] = pins[order[slot]].distance_to(Vector3((slot-1)*radius,0,start))
	return {"basis":basis,"pins":pins,"order":order,"start_m":start,"lead":lead}


static func _phases(order: Array[int], count: int) -> Array[Dictionary]:
	var slots: Array[int] = order.duplicate()
	var result: Array[Dictionary] = []
	for phase: int in count:
		var left: int = phase%2
		var right: int = left+1
		var over: int = slots[left] if left==0 else slots[right]
		result.append({"slots":slots.duplicate(),"left":slots[left],"right":slots[right],"over":over,"slot":left})
		var swap: int = slots[left]
		slots[left] = slots[right]
		slots[right] = swap
	return result


static func _span(input: Dictionary, layout: Dictionary, phases: Array[Dictionary], radius: float, requested: float) -> float:
	var active: Array[int] = [0,0,0]
	for phase: Dictionary in phases:
		active[phase.left] += 1
		active[phase.right] += 1
	var upper: float = INF
	for id: int in 3:
		upper = minf(upper,input.remaining[id]-layout.lead[id])
	if upper<=0.0:
		return 0.0
	if requested>0.0:
		return requested if _fits(input,layout,active,phases.size(),radius,requested) else 0.0
	var lower: float = 0.0
	for iteration: int in 24:
		var middle: float = (lower+upper)*0.5
		if _fits(input,layout,active,phases.size(),radius,middle):
			lower = middle
		else:
			upper = middle
	return lower


static func _fits(input: Dictionary, layout: Dictionary, active: Array[int], count: int, radius: float, span: float) -> bool:
	var pitch: float = span/count
	var active_length: float = sqrt(pitch*pitch+pow(PI*radius*0.5,2.0))
	for id: int in 3:
		var required: float = layout.lead[id]+active[id]*active_length+(count-active[id])*pitch
		if required+LENGTH_TOLERANCE_M*4.0>input.remaining[id]:
			return false
	return true


static func _reference(input: Dictionary, layout: Dictionary, phases: Array[Dictionary], id: int, radius: float, pitch: float) -> PackedVector3Array:
	var slot: int = layout.order.find(id)
	var path := PackedVector3Array([layout.pins[id],Vector3((slot-1)*radius,0,layout.start_m)])
	for phase_index: int in phases.size():
		var phase: Dictionary = phases[phase_index]
		slot = phase.slots.find(id)
		for sample: int in range(1,PHASE_SAMPLES+1):
			var t: float = float(sample)/PHASE_SAMPLES
			var x: float = (slot-1)*radius
			var y: float = 0.0
			if id==phase.left or id==phase.right:
				var center: float = (phase.slot-0.5)*radius
				var sign_x: float = -1.0 if id==phase.left else 1.0
				x = center+sign_x*radius*0.5*cos(PI*t)
				y = (1.0 if id==phase.over else -1.0)*radius*0.5*sin(PI*t)
			path.append(Vector3(x,y,layout.start_m+(phase_index+t)*pitch))
	# Residual length is a straight tail; no invisible length rescaling.
	path.append(path[-1]+Vector3(0,0,input.remaining[id]+0.01))
	return path


## Walk forward along the reference polyline. Intersect each authored
## edge-length sphere with its first exit on the reference, so samples keep
## their original chord lengths rather than approximate arc-length resampling.
static func _walk(path: PackedVector3Array, lengths: PackedFloat32Array) -> PackedVector3Array:
	var result := PackedVector3Array([Vector3.ZERO,path[0]])
	var cursor: int = 1
	for index: int in range(1,lengths.size()):
		var start: Vector3 = result[-1]
		var length: float = lengths[index]
		var inside: Vector3 = start
		while cursor<path.size() and start.distance_to(path[cursor])<length:
			inside = path[cursor]
			cursor += 1
		if cursor>=path.size():
			return PackedVector3Array()
		var outside: Vector3 = path[cursor]
		for iteration: int in 25:
			var middle: Vector3 = inside.lerp(outside,0.5)
			if start.distance_to(middle)<length:
				inside = middle
			else:
				outside = middle
		result.append(inside.lerp(outside,0.5))
	return result


static func _increasing(points: PackedVector3Array) -> bool:
	for index: int in range(1,points.size()):
		if points[index].z<=points[index-1].z:
			return false
	return true


static func _at_z(points: PackedVector3Array, z: float) -> Vector3:
	for index: int in range(1,points.size()):
		if z<=points[index].z:
			return points[index-1].lerp(points[index],clampf((z-points[index-1].z)/(points[index].z-points[index-1].z),0.0,1.0))
	return points[-1]


## Reconstruct crossings on the OUTPUT polylines, not the reference phase
## labels. Merge their axial sample positions; x difference is linear on
## every interval. Exact zero at a knot is handled by the next nonzero sign.
static func _crossings(curves: Array[PackedVector3Array]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for first: int in 3:
		for second: int in range(first+1,3):
			# Include the complete shared axial extent, not just the intended
			# braid section. An extra crossing in the approach/tail is invalid.
			var start: float = maxf(curves[first][0].z,curves[second][0].z)
			var end: float = minf(curves[first][-1].z,curves[second][-1].z)
			if end<=start:
				return []
			var knots: Array[float] = [start,end]
			for strand: int in [first,second]:
				for point: Vector3 in curves[strand]:
					if point.z>start and point.z<end:
						knots.append(point.z)
			knots.sort()
			var last_z: float = start
			var last_difference: float = _at_z(curves[first],start).x-_at_z(curves[second],start).x
			var zero_z: float = NAN
			if absf(last_difference)<=CROSS_EPSILON:
				return []
			for z: float in knots:
				if z<=last_z:
					continue
				var difference: float = _at_z(curves[first],z).x-_at_z(curves[second],z).x
				if absf(difference)<=CROSS_EPSILON:
					if is_finite(zero_z) and z-zero_z>CROSS_EPSILON:
						return []
					zero_z = z
					continue
				if difference*last_difference<0.0:
					var crossing_z: float = zero_z if is_finite(zero_z) else lerpf(last_z,z,-last_difference/(difference-last_difference))
					var depth: float = _at_z(curves[first],crossing_z).y-_at_z(curves[second],crossing_z).y
					result.append({"first":first,"second":second,"over":first if depth>0.0 else second,"z_m":crossing_z,"gap_m":absf(depth)})
				zero_z = NAN
				last_z = z
				last_difference = difference
			if is_finite(zero_z):
				return []
	result.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.z_m<b.z_m)
	return result


static func _qualified(crossings: Array[Dictionary], phases: Array[Dictionary], start: float, pitch: float, radius: float) -> bool:
	if crossings.size()!=phases.size():
		return false
	for index: int in phases.size():
		var phase: Dictionary = phases[index]
		var cross: Dictionary = crossings[index]
		if cross.first!=mini(phase.left,phase.right) or cross.second!=maxi(phase.left,phase.right) or cross.over!=phase.over or cross.gap_m<radius*0.4:
			return false
		var fraction: float = (cross.z_m-start)/pitch
		if absf(fraction-(index+0.5))>0.2:
			return false
		cross["phase"] = fraction
	return true
