extends RefCounted
## Three bundles of explicit guides. Radius is adjacent bundle-center spacing;
## turns counts pairs of crossings. All lengths are in metres. Atomic result.
## The authored geometry is not a scalp/fibre collision or dynamics solution.
const Braid = preload("res://systems/character/groom/editing/guide_braid.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const MAX_GUIDES: int = 24
const OFFSET_FRACTION: float = 0.1


static func braid(data: Dictionary, bundles: Array, turns: int, radius: float) -> Dictionary:
	if turns<1 or turns>Braid.MAX_TURNS or not is_finite(radius) or radius<Braid.MIN_RADIUS_M or radius>Braid.MAX_RADIUS_M:
		return {}
	var input: Dictionary = _prepare(data,bundles)
	if input.is_empty():
		return {}
	var layout: Dictionary = _layout(input,radius)
	if layout.is_empty():
		return {}
	var phases: Array[Dictionary] = Braid._phases(layout.order,turns*2)
	var span: float = _span(input,layout,phases,radius)
	var pitch: float = span/phases.size()
	if pitch<2.0*radius or pitch<input.max_edge*Braid.MIN_PHASE_SAMPLES:
		return {}
	var output: Dictionary = _sample(input,layout,phases,radius,pitch)
	if output.is_empty():
		return {}
	var metrics: Dictionary = _qualify(input,layout,phases,output.actual,pitch,radius)
	if metrics.is_empty():
		return {}
	return {"changes":output.changes,"crossings":phases.size(),"pair_crossings":metrics.count,
		"origin":input.origin,"axis":input.axis,"side":layout.basis.x,"depth":layout.basis.y,
		"start_m":layout.start_m,"end_m":layout.start_m+span,
		"max_segment_error_m":output.max_error,"min_depth_gap_m":metrics.gap}


static func _prepare(data: Dictionary, bundles: Array) -> Dictionary:
	if bundles.size()!=3 or not data.get("sources") is Dictionary or not data.get("frames") is Dictionary:
		return {}
	var guides: Dictionary = {}
	var groups: Array = []
	var origin := Vector3.ZERO
	var flow := Vector3.ZERO
	var max_edge: float = 0.0
	for group: int in 3:
		if not bundles[group] is Array or bundles[group].is_empty() or bundles[group].size()+guides.size()>MAX_GUIDES:
			return {}
		var ids: Array[int] = []
		for id: Variant in bundles[group]:
			if not id is int or guides.has(id):
				return {}
			var entry: Dictionary = _guide(data,id)
			if entry.is_empty():
				return {}
			guides[id] = entry
			ids.append(id)
		ids.sort()
		for id: int in ids:
			var entry: Dictionary = guides[id]
			origin += entry.pin
			flow += entry.flow
			for index: int in range(1,entry.lengths.size()):
				max_edge = maxf(max_edge,entry.lengths[index])
		groups.append(ids)
	var axis: Vector3 = flow.normalized()
	if axis.length_squared()<0.5:
		return {}
	for entry: Dictionary in guides.values():
		if entry.flow.normalized().dot(axis)<0.5:
			return {}
	return {"guides":guides,"groups":groups,"origin":origin/guides.size(),"axis":axis,"max_edge":max_edge}


static func _guide(data: Dictionary, id: int) -> Dictionary:
	var source: Variant = data.sources.get(id)
	var frame: Variant = data.frames.get(id)
	if not source is PackedVector3Array or not frame is Transform3D or not Set.valid_curve(id,source):
		return {}
	if not frame.is_finite() or frame.basis.determinant()<=0.0 or not frame.basis.is_equal_approx(frame.basis.orthonormalized()):
		return {}
	var guide := Guide.new()
	if not guide.initialize(source):
		return {}
	var free: float = guide.arc_length()-guide.lengths[0]
	var chord: Vector3 = frame.basis*(source[-1]-source[1])
	if chord.length()<free*Braid.MIN_FREE_CHORD_RATIO:
		return {}
	for index: int in range(2,guide.lengths.size()):
		if (source[index]-source[index-1]).angle_to(source[index+1]-source[index])>PI*0.5:
			return {}
	return {"source":source,"frame":frame,"pin":frame*source[1],"flow":chord,
		"lengths":guide.lengths,"remaining":free}


static func _layout(input: Dictionary, radius: float) -> Dictionary:
	var centers := PackedVector3Array()
	for group: Array in input.groups:
		var center := Vector3.ZERO
		for id: int in group:
			center += input.guides[id].pin/float(group.size())
		centers.append(center)
	var side := Vector3.ZERO
	for first: int in 3:
		for second: int in range(first+1,3):
			var delta: Vector3 = (centers[second]-centers[first]).slide(input.axis)
			if delta.length_squared()>side.length_squared():
				side = delta
	if side.length()<radius*0.5 or side.length()>radius*12.0:
		return {}
	side = side.normalized()
	var basis := Basis(side,input.axis.cross(side).normalized(),input.axis)
	var pins: Dictionary = {}
	for id: int in input.guides:
		pins[id] = basis.transposed()*(input.guides[id].pin-input.origin)
	var order: Array[int] = [0,1,2]
	order.sort_custom(func(a: int,b: int) -> bool: return centers[a].dot(side)<centers[b].dot(side))
	var layout: Dictionary = _slots(input.groups,pins,order,radius)
	if layout.is_empty():
		return {}
	layout["basis"] = basis
	layout["pins"] = pins
	layout["order"] = order
	return layout


static func _slots(groups: Array, pins: Dictionary, order: Array[int], radius: float) -> Dictionary:
	var offsets: Dictionary = {}
	var start: float = -INF
	var approach: float = 2.0*radius
	var previous_max: float = -INF
	for slot: int in 3:
		var ids: Array = groups[order[slot]].duplicate()
		ids.sort_custom(func(a: int,b: int) -> bool: return pins[a].x<pins[b].x if pins[a].x!=pins[b].x else a<b)
		if pins[ids[0]].x-previous_max<radius*0.05:
			return {}
		previous_max = pins[ids[-1]].x
		for index: int in ids.size():
			var id: int = ids[index]
			var fraction: float = float(index)/float(ids.size()-1) if ids.size()>1 else 0.5
			var offset: float = lerpf(-radius*OFFSET_FRACTION,radius*OFFSET_FRACTION,fraction)
			offsets[id] = offset
			var pin: Vector3 = pins[id]
			start = maxf(start,pin.z)
			approach = maxf(approach,Vector2(pin.x-(slot-1)*radius-offset,pin.y).length())
	start += approach
	var lead: Dictionary = {}
	for slot: int in 3:
		for id: int in groups[order[slot]]:
			lead[id] = pins[id].distance_to(Vector3((slot-1)*radius+offsets[id],0,start))
	return {"offsets":offsets,"lead":lead,"start_m":start}


static func _span(input: Dictionary, layout: Dictionary, phases: Array[Dictionary], radius: float) -> float:
	var active: Array[int] = [0,0,0]
	for phase: Dictionary in phases:
		active[phase.left] += 1
		active[phase.right] += 1
	var upper: float = INF
	for id: int in input.guides:
		upper = minf(upper,input.guides[id].remaining-layout.lead[id])
	if upper<=0.0:
		return 0.0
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
	for group: int in 3:
		for id: int in input.groups[group]:
			var required: float = layout.lead[id]+active[group]*active_length+(count-active[group])*pitch
			if required+Braid.LENGTH_TOLERANCE_M*4.0>input.guides[id].remaining:
				return false
	return true


static func _sample(input: Dictionary, layout: Dictionary, phases: Array[Dictionary], radius: float, pitch: float) -> Dictionary:
	var changes: Dictionary = {}
	var actual: Dictionary = {}
	var max_error: float = 0.0
	for group: int in 3:
		for id: int in input.groups[group]:
			var entry: Dictionary = input.guides[id]
			var path: PackedVector3Array = _reference(entry,layout,phases,group,id,radius,pitch)
			var sampled: PackedVector3Array = Braid._walk(path,entry.lengths)
			if sampled.size()!=entry.source.size() or sampled[-1].z<layout.start_m+phases.size()*pitch:
				return {}
			var local: PackedVector3Array = entry.source.duplicate()
			var inverse: Transform3D = entry.frame.affine_inverse()
			for index: int in range(2,local.size()):
				local[index] = inverse*(input.origin+layout.basis*sampled[index])
			if not Set.valid_curve(id,local):
				return {}
			var measured := PackedVector3Array()
			for index: int in range(1,local.size()):
				max_error = maxf(max_error,absf(local[index].distance_to(local[index-1])-entry.lengths[index-1]))
				measured.append(layout.basis.transposed()*(entry.frame*local[index]-input.origin))
			if max_error>Braid.LENGTH_TOLERANCE_M or not Braid._increasing(measured):
				return {}
			changes[id] = local
			actual[id] = measured
	return {"changes":changes,"actual":actual,"max_error":max_error}


static func _reference(entry: Dictionary, layout: Dictionary, phases: Array[Dictionary], group: int, id: int, radius: float, pitch: float) -> PackedVector3Array:
	# Reuse the qualified three-guide centerline and exact chord walker. Fixed
	# lateral offsets keep members distinct while crossing as a coherent bundle.
	var center_layout: Dictionary = {"order":layout.order,"start_m":layout.start_m,"pins":PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.ZERO])}
	var center_input: Dictionary = {"remaining":[entry.remaining,entry.remaining,entry.remaining]}
	var path: PackedVector3Array = Braid._reference(center_input,center_layout,phases,group,radius,pitch)
	path[0] = layout.pins[id]
	for index: int in range(1,path.size()):
		path[index].x += layout.offsets[id]
	return path


static func _qualify(input: Dictionary, layout: Dictionary, phases: Array[Dictionary], actual: Dictionary, pitch: float, radius: float) -> Dictionary:
	var count: int = 0
	var gap: float = INF
	for first: int in 3:
		for second: int in range(first+1,3):
			var expected: Array[Dictionary] = []
			for index: int in phases.size():
				var phase: Dictionary = phases[index]
				if mini(phase.left,phase.right)==first and maxi(phase.left,phase.right)==second:
					expected.append({"phase":index,"over":phase.over})
			for a: int in input.groups[first]:
				for b: int in input.groups[second]:
					var result: Dictionary = _pair(actual[a],actual[b],expected,first,layout.start_m,pitch,radius)
					if result.is_empty():
						return {}
					count += result.count
					gap = minf(gap,result.gap)
	return {"count":count,"gap":gap}


static func _pair(a: PackedVector3Array, b: PackedVector3Array, expected: Array[Dictionary], first: int, start_m: float, pitch: float, radius: float) -> Dictionary:
	# Sweep the union of actual axial knots; the lateral difference is linear
	# between knots. Lead-in and tail are included, so extra crossings fail.
	var start: float = maxf(a[0].z,b[0].z)
	var end: float = minf(a[-1].z,b[-1].z)
	if end<=start:
		return {}
	var knots: Array[float] = [start,end]
	for line: PackedVector3Array in [a,b]:
		for point: Vector3 in line:
			if point.z>start and point.z<end:
				knots.append(point.z)
	knots.sort()
	var previous_z: float = start
	var previous: float = Braid._at_z(a,start).x-Braid._at_z(b,start).x
	if absf(previous)<=Braid.CROSS_EPSILON:
		return {}
	var zero_z: float = NAN
	var count: int = 0
	var min_gap: float = INF
	for z: float in knots:
		if z<=previous_z:
			continue
		var difference: float = Braid._at_z(a,z).x-Braid._at_z(b,z).x
		if absf(difference)<=Braid.CROSS_EPSILON:
			if is_finite(zero_z) and z-zero_z>Braid.CROSS_EPSILON:
				return {}
			zero_z = z
			continue
		if difference*previous<0.0:
			if count>=expected.size():
				return {}
			var crossing: float = zero_z if is_finite(zero_z) else lerpf(previous_z,z,-previous/(difference-previous))
			var depth: float = Braid._at_z(a,crossing).y-Braid._at_z(b,crossing).y
			if (depth>0.0)!=(expected[count].over==first) or absf(depth)<radius*0.4 or absf((crossing-start_m)/pitch-(expected[count].phase+0.5))>0.2:
				return {}
			count += 1
			min_gap = minf(min_gap,absf(depth))
		elif is_finite(zero_z):
			return {}
		zero_z = NAN
		previous_z = z
		previous = difference
	if is_finite(zero_z) or count!=expected.size():
		return {}
	return {"count":count,"gap":min_gap}
