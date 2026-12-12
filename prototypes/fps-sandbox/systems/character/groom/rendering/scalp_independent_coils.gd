extends RefCounted
## Experimental 4C preview generation. Preserve the source root, first edge,
## arc length per segment and source identity. The root tangent plane is a
## conservative local guard, not a full body collision solver.
const POINTS: int = 42
const MAX_SOURCES: int = 98304
const TILT: float = 0.32

static func _random01(id: int, salt: int) -> float:
	var x: int = (id*747796405+2891336453+salt*277803737)&0xffffffff
	x = ((x^(x>>16))*2246822519)&0xffffffff
	return float(x^(x>>13))/4294967296.0

static func _generate(line: PackedVector3Array, id: int) -> Dictionary:
	if line.size()!=POINTS:
		return {}
	var edges := PackedFloat64Array()
	var total: float = 0.0
	for i: int in range(1,POINTS):
		if not line[i-1].is_finite() or not line[i].is_finite():
			return {}
		var edge: float = line[i].distance_to(line[i-1])
		if edge<=0.000001:
			return {}
		edges.append(edge)
		total += edge
	if total>1.000002:
		return {}
	var root: Vector3 = line[0]
	var normal: Vector3 = (line[1]-root).normalized()
	var drift := Vector3.ZERO
	for i: int in range(12,36):
		drift += line[i]-root
	drift /= 24.0
	var lateral: Vector3 = drift.slide(normal)
	if lateral.length()<0.00001:
		lateral = normal.cross(Vector3.RIGHT if absf(normal.x)<=0.8 else Vector3.BACK)
	lateral = lateral.normalized()
	var side: Vector3 = normal.cross(lateral).normalized()
	var az: float = (_random01(id,1)-0.5)*1.5
	var flow: Vector3 = lateral*cos(az)+side*sin(az)
	var tilt: float = TILT*(0.6+0.8*_random01(id,2))
	var phase: float = TAU*_random01(id,3)
	var period: float = 0.018*(0.78+0.44*_random01(id,4))
	var deviation: float = deg_to_rad(77.0+8.0*_random01(id,5))
	var wobble: float = TAU*_random01(id,6)
	var result := PackedVector3Array([root,line[1]])
	var arc: float = edges[0]
	var basis: Vector3 = lateral
	var max_edge_error: float = 0.0
	var max_turn: float = 0.0
	var min_height: float = INF
	var max_height: float = (line[1]-root).dot(normal)
	var length: float = edges[0]
	var previous: Vector3 = normal
	for i: int in range(1,POINTS-1):
		var t: float = arc/total
		var bend: float = tilt*clampf(t*3.0,0.0,1.0)
		var axis: Vector3 = (normal+flow*bend+side*(0.12*sin(TAU*t+wobble)*t)).normalized()
		basis = basis.slide(axis).normalized()
		var other: Vector3 = axis.cross(basis).normalized()
		var theta: float = phase+TAU*arc/period+0.22*sin(TAU*t+wobble)
		var ramp: float = clampf((arc-edges[0])/(period*0.4),0.0,1.0)
		ramp = ramp*ramp*(3.0-2.0*ramp)
		var angle: float = deviation*ramp*(1.0-0.04*sin(TAU*t+wobble))
		var tangent: Vector3 = (axis*cos(angle)+(basis*cos(theta)+other*sin(theta))*sin(angle)).normalized()
		var height: float = (result[i]-root).dot(normal)
		var lower: float = clampf((0.0002-height)/edges[i],-1.0,1.0)
		if tangent.dot(normal)<lower:
			tangent = (tangent.slide(normal).normalized()*sqrt(maxf(0.0,1.0-lower*lower))+normal*lower).normalized()
		var point: Vector3 = result[i]+tangent*edges[i]
		if not point.is_finite():
			return {}
		var actual: Vector3 = point-result[i]
		var edge: float = actual.length()
		var turn: float = rad_to_deg(previous.angle_to(actual))
		height = (point-root).dot(normal)
		if absf(edge-edges[i])>0.0000005 or height< -0.000001 or turn>110.0:
			return {}
		max_edge_error = maxf(max_edge_error,absf(edge-edges[i]))
		max_turn = maxf(max_turn,turn)
		min_height = minf(min_height,height)
		max_height = maxf(max_height,height)
		length += edge
		previous = actual.normalized()
		result.append(point)
		arc += edges[i]
	if absf(length-total)>0.000002:
		return {}
	return {"line":result,"edge_error":max_edge_error,"length_error":absf(length-total),"max_turn":max_turn,"min_height":min_height,"max_height":max_height}

## Compact alternative. Independently phased tangent coils follow a soft
## source-relative height envelope instead of accumulating a fixed axial
## advance. The first edge and every subsequent edge length are invariant.
## Normal.y is a continuous crown/side/nape proxy in the prepared body frame;
## it is not an authored anatomical region label or a collision solver.
static func _generate_compact(line: PackedVector3Array, id: int) -> Dictionary:
	if line.size()!=POINTS:
		return {}
	var edges := PackedFloat64Array()
	var total: float = 0.0
	for i: int in range(1,POINTS):
		if not line[i-1].is_finite() or not line[i].is_finite():
			return {}
		var edge: float = line[i].distance_to(line[i-1])
		if edge<=0.000001:
			return {}
		edges.append(edge)
		total += edge
	if total>1.000002:
		return {}
	var root: Vector3 = line[0]
	var normal: Vector3 = (line[1]-root).normalized()
	var source_height: float = edges[0]
	var drift := Vector3.ZERO
	for i: int in range(2,POINTS):
		source_height = maxf(source_height,(line[i]-root).dot(normal))
		if i>=12 and i<36:
			drift += (line[i]-root)/24.0
	var lateral: Vector3 = drift.slide(normal)
	var lateral_extent: float = lateral.length()
	if lateral_extent<0.00001:
		lateral = normal.cross(Vector3.RIGHT if absf(normal.x)<=0.8 else Vector3.BACK)
	lateral = lateral.normalized()
	var side: Vector3 = normal.cross(lateral).normalized()
	# Keep individual source height differences, with bounded independent
	# variation. Crown fibers are slightly fuller, side fibers more compact.
	var region: float = clampf(normal.y,0.0,1.0)
	var target: float = maxf(edges[0]+0.0005,source_height*(0.88+0.20*_random01(id,21)+0.06*region))
	var azimuth: float = (_random01(id,22)-0.5)*2.0
	var flow: Vector3 = lateral*cos(azimuth)+side*sin(azimuth)
	var tilt: float = clampf(0.10+2.0*lateral_extent/total+0.14*_random01(id,23)-0.05*region,0.08,0.38)
	var period: float = total/float(POINTS-1)*(5.7+1.6*_random01(id,24)+0.6*region+clampf(lateral_extent/total,0.0,0.3))
	var phase: float = TAU*_random01(id,25)
	var wobble: float = TAU*_random01(id,26)
	# Bounded second attempt changes frequency, not identity or phase.
	for attempt: int in 2:
		var result := PackedVector3Array([root,line[1]])
		var arc: float = edges[0]
		var previous: Vector3 = normal
		var max_edge_error: float = 0.0
		var max_turn: float = 0.0
		var min_height: float = edges[0]
		var max_height: float = edges[0]
		var length: float = edges[0]
		var valid: bool = true
		var wavelength: float = period*(1.0+0.18*attempt)
		for i: int in range(1,POINTS-1):
			var t: float = (arc-edges[0])/(total-edges[0])
			var ramp: float = smoothstep(0.0,0.12,t)
			var axis: Vector3 = (normal+flow*(tilt*ramp)+side*(0.08*sin(TAU*t+wobble)*ramp)).normalized()
			var basis: Vector3 = lateral.slide(axis).normalized()
			var other: Vector3 = axis.cross(basis).normalized()
			var theta: float = phase+TAU*(arc-edges[0])/wavelength+0.24*sin(TAU*t+wobble)
			var radial: Vector3 = basis*cos(theta)+other*sin(theta)
			# The coil plane still tilts independently, but the normal
			# component is softly steered towards its source-height budget.
			var height: float = (result[i]-root).dot(normal)
			var next_t: float = clampf((arc+edges[i]-edges[0])/(total-edges[0]),0.0,1.0)
			var desired: float = lerpf(edges[0],target,next_t)
			var advance: float = clampf((target-edges[0])/(total-edges[0]),0.0,0.28)
			var correction: float = clampf((desired-height)/maxf(wavelength,0.000001)*2.5,-0.36,0.36)
			var axial: float = advance+correction+radial.dot(normal)*0.65
			axial = lerpf(0.65,axial,smoothstep(0.0,0.07,t))
			var low: float = clampf((0.0002-height)/edges[i],-1.0,1.0)
			var high: float = clampf((target*1.12+0.0004-height)/edges[i],-1.0,1.0)
			axial = clampf(axial,maxf(-0.65,low),minf(0.8,high))
			var planar: Vector3 = radial.slide(normal)+flow*(0.10*ramp)
			if planar.length_squared()<0.000001:
				valid = false
				break
			var tangent: Vector3 = planar.normalized()*sqrt(maxf(0.0,1.0-axial*axial))+normal*axial
			var point: Vector3 = result[i]+tangent*edges[i]
			var actual: Vector3 = point-result[i]
			var measured: float = actual.length()
			var turn: float = rad_to_deg(previous.angle_to(actual))
			height = (point-root).dot(normal)
			if not point.is_finite() or absf(measured-edges[i])>0.0000005 or height< -0.000001 or turn>110.0:
				valid = false
				break
			max_edge_error = maxf(max_edge_error,absf(measured-edges[i]))
			max_turn = maxf(max_turn,turn)
			min_height = minf(min_height,height)
			max_height = maxf(max_height,height)
			length += measured
			previous = actual.normalized()
			result.append(point)
			arc += edges[i]
		if valid and result.size()==POINTS and absf(length-total)<=0.000002:
			return {"line":result,"edge_error":max_edge_error,"length_error":absf(length-total),"max_turn":max_turn,"min_height":min_height,"max_height":max_height}
	return {}

static func _height_metrics(line: PackedVector3Array) -> Vector2:
	if line.size()<2:
		return Vector2.ZERO
	var root: Vector3 = line[0]
	var normal: Vector3 = (line[1]-root).normalized()
	var result := Vector2.ZERO
	for point: Vector3 in line:
		var offset: Vector3 = point-root
		result.x = maxf(result.x,offset.dot(normal))
		result.y = maxf(result.y,offset.y)
	return result

## Only explicitly eligible parent IDs are modified. Pins, other profiles,
## protected groups and unsupported knot counts remain byte-identical.
static func apply(source: Dictionary, eligible_parents: Dictionary, compact: bool = false) -> Dictionary:
	if not source.get("curves") is Dictionary or not source.get("parents") is Dictionary or not source.get("pin_fractions") is Dictionary or eligible_parents.is_empty() or source.curves.size()>MAX_SOURCES or source.parents.size()!=source.curves.size():
		return {}
	var started: int = Time.get_ticks_usec()
	var result: Dictionary = source.duplicate(false)
	var curves: Dictionary = source.curves.duplicate(false)
	var accepted: int = 0
	var rejected: int = 0
	var protected: int = 0
	var max_edge_error: float = 0.0
	var max_length_error: float = 0.0
	var max_turn: float = 0.0
	var source_heights := Vector2.ZERO
	var output_heights := Vector2.ZERO
	for id: Variant in curves:
		if not id is int or id<0 or id>=MAX_SOURCES or not curves[id] is PackedVector3Array or not source.parents.has(id):
			return {}
		if not eligible_parents.has(source.parents[id]) or not source.pin_fractions.get(id,[]).is_empty():
			protected += 1
			continue
		var generated: Dictionary = _generate_compact(curves[id],id) if compact else _generate(curves[id],id)
		if compact:
			source_heights += _height_metrics(curves[id])
		if generated.is_empty():
			rejected += 1
			if compact:
				output_heights += _height_metrics(curves[id])
			continue
		curves[id] = generated.line
		if compact:
			output_heights += _height_metrics(curves[id])
		accepted += 1
		max_edge_error = maxf(max_edge_error,generated.edge_error)
		max_length_error = maxf(max_length_error,generated.length_error)
		max_turn = maxf(max_turn,generated.max_turn)
	result.curves = curves
	result.coil_accepted = accepted
	result.coil_rejected = rejected
	result.coil_protected = protected
	result.coil_max_edge_error_m = max_edge_error
	result.coil_max_length_error_m = max_length_error
	result.coil_max_turn_deg = max_turn
	result.coil_ms = (Time.get_ticks_usec()-started)/1000.0
	if compact:
		var count: int = maxi(1,accepted+rejected)
		result.coil_compact = true
		result.coil_source_mean_height_m = source_heights.x/count
		result.coil_output_mean_height_m = output_heights.x/count
		result.coil_source_mean_world_y_m = source_heights.y/count
		result.coil_output_mean_world_y_m = output_heights.y/count
	return result
