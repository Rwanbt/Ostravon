extends RefCounted
## Compact helical coil on a qualified finite-radius tie. All distances are
## metres in the common body frame. Positive axis points out of the tie;
## clockwise is viewed looking toward the tie from the positive axis.
## No collision, scalp clearance, self-contact or physical tie guarantee.
const Tied = preload("res://systems/character/groom/editing/guide_tied_style.gd")
const Braid = preload("res://systems/character/groom/editing/guide_braid.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const MIN_BUN_RADIUS: float = 0.008
const MAX_BUN_RADIUS: float = 0.06
const MIN_TURNS: float = 0.5
const MAX_TURNS: float = 2.0
const TRANSITION_TURNS: float = 0.25
const TRANSITION_SAMPLES: int = 96
const SAMPLES_PER_TURN: int = 192
const TURN_TOLERANCE: float = 0.015
const MIN_COIL_SAMPLES_PER_TURN: float = 10.0
const MIN_PITCH_RATIO: float = 0.15
const MAX_PITCH_RATIO: float = 1.5


## turns is the requested winding after the radial expansion (one quarter
## turn). Radius is the coil cylinder radius, not the attachment ring radius.
## Each source edge retains its chord length. Empty result is atomic rejection.
static func style(data: Dictionary, target: Vector3, axis: Vector3, fraction: float, tie_radius: float, bun_radius: float, turns: float = 1.0, clockwise: bool = true) -> Dictionary:
	if not is_finite(bun_radius) or bun_radius<MIN_BUN_RADIUS or bun_radius>MAX_BUN_RADIUS or not is_finite(tie_radius) or tie_radius>bun_radius*0.5:
		return {}
	if not is_finite(turns) or turns<MIN_TURNS or turns>MAX_TURNS:
		return {}
	var tied: Dictionary = Tied.style(data,target,axis,fraction,tie_radius)
	if tied.is_empty():
		return {}
	var layout: Dictionary = {"center":target,"axis":tied.axis,"tie_radius":tie_radius,
		"radius":bun_radius,"turns":turns,"sign":-1.0 if clockwise else 1.0}
	var changes: Dictionary = {}
	var starts: Dictionary = {}
	var winding_min: float = INF
	var winding_max: float = 0.0
	var max_segment: float = 0.0
	var max_height: float = 0.0
	for id: int in tied.changes:
		var result: Dictionary = _coil(data.sources[id],data.frames[id],tied.changes[id],tied.handles[id],layout,id)
		if result.is_empty():
			return {}
		changes[id] = result.points
		starts[id] = result.coil_start
		winding_min = minf(winding_min,result.winding)
		winding_max = maxf(winding_max,result.winding)
		max_segment = maxf(max_segment,result.segment_error)
		max_height = maxf(max_height,result.height)
	tied["changes"] = changes
	tied["max_segment_error_m"] = max_segment
	tied["bun_radius_m"] = bun_radius
	tied["requested_turns"] = turns
	tied["clockwise"] = clockwise
	tied["winding_turns_min"] = winding_min
	tied["winding_turns_max"] = winding_max
	tied["max_height_m"] = max_height
	tied["coil_start_indices"] = starts
	return tied


static func _coil(source: PackedVector3Array, frame: Transform3D, tied: PackedVector3Array, handle: int, layout: Dictionary, id: int) -> Dictionary:
	var lengths := PackedFloat32Array([source[handle].distance_to(source[handle-1])])
	for index: int in range(handle+1,source.size()):
		lengths.append(source[index].distance_to(source[index-1]))
		if lengths[-1]>TAU*layout.radius/MIN_COIL_SAMPLES_PER_TURN:
			return {}
	if lengths.size()-1<ceili((layout.turns+TRANSITION_TURNS)*MIN_COIL_SAMPLES_PER_TURN):
		return {}
	var attachment: Vector3 = frame*tied[handle]
	var radial: Vector3 = (attachment-layout.center).slide(layout.axis).normalized()
	if radial.length_squared()<0.5:
		return {}
	var sampled: PackedVector3Array = _fit(lengths,attachment,radial,layout)
	if sampled.size()!=lengths.size()+1:
		return {}
	var points: PackedVector3Array = tied.duplicate()
	var inverse: Transform3D = frame.affine_inverse()
	for index: int in range(handle+1,points.size()):
		points[index] = inverse*sampled[index-handle+1]
	if not Set.valid_curve(id,points):
		return {}
	return _measure(source,frame,points,handle,layout)


## Pitch can absorb only a bounded surplus of authored length. Solving this
## parameter never rescales the edges or silently shrinks the coil radius.
static func _fit(lengths: PackedFloat32Array, attachment: Vector3, radial: Vector3, layout: Dictionary) -> PackedVector3Array:
	var lower: float = layout.radius*MIN_PITCH_RATIO
	var upper: float = layout.radius*MAX_PITCH_RATIO
	var target: float = layout.turns+TRANSITION_TURNS
	var low: PackedVector3Array = _sample(lengths,attachment,radial,layout,lower)
	var high: PackedVector3Array = _sample(lengths,attachment,radial,layout,upper)
	var low_turns: float = _winding(low,layout)
	var high_turns: float = _winding(high,layout)
	# If the low-pitch reference is exhausted, more pitch may still fit.
	if high.is_empty() or high_turns>target+TURN_TOLERANCE or (not low.is_empty() and low_turns<target-TURN_TOLERANCE):
		return PackedVector3Array()
	var best: PackedVector3Array = high
	var best_error: float = absf(high_turns-target)
	for iteration: int in 24:
		var pitch: float = (lower+upper)*0.5
		var candidate: PackedVector3Array = _sample(lengths,attachment,radial,layout,pitch)
		if candidate.is_empty():
			lower = pitch
			continue
		var winding: float = _winding(candidate,layout)
		var error: float = absf(winding-target)
		if error<best_error:
			best_error = error
			best = candidate
		if winding>target:
			lower = pitch
		else:
			upper = pitch
		if best_error<0.00005:
			break
	return best if best_error<=TURN_TOLERANCE else PackedVector3Array()


static func _sample(lengths: PackedFloat32Array, attachment: Vector3, radial: Vector3, layout: Dictionary, pitch: float) -> PackedVector3Array:
	var path := PackedVector3Array([attachment])
	var side: Vector3 = layout.axis.cross(radial)*layout.sign
	for index: int in range(1,TRANSITION_SAMPLES+1):
		var t: float = float(index)/TRANSITION_SAMPLES
		var angle: float = TAU*TRANSITION_TURNS*t*t
		var radius: float = lerpf(layout.tie_radius,layout.radius,smoothstep(0.0,1.0,t))
		var height: float = layout.radius*0.65*(2.0*t-t*t)+pitch*angle/TAU
		path.append(layout.center+(radial*cos(angle)+side*sin(angle))*radius+layout.axis*height)
	# The reference deliberately extends a little past the requested winding;
	# the edge walker reports exhaustion if the selected pitch cannot fit.
	var samples: int = ceili((layout.turns+0.25)*SAMPLES_PER_TURN)
	for index: int in range(1,samples+1):
		var angle: float = TAU*(TRANSITION_TURNS+float(index)/SAMPLES_PER_TURN)
		var height: float = layout.radius*0.65+pitch*angle/TAU
		path.append(layout.center+(radial*cos(angle)+side*sin(angle))*layout.radius+layout.axis*height)
	return Braid._walk(path,lengths)


static func _winding(sampled: PackedVector3Array, layout: Dictionary) -> float:
	if sampled.size()<3:
		return -INF
	var winding: float = 0.0
	var previous: Vector3 = (sampled[1]-layout.center).slide(layout.axis)
	for index: int in range(2,sampled.size()):
		var radial: Vector3 = (sampled[index]-layout.center).slide(layout.axis)
		winding += previous.signed_angle_to(radial,layout.axis)*layout.sign
		previous = radial
	return winding/TAU


static func _measure(source: PackedVector3Array, frame: Transform3D, points: PackedVector3Array, handle: int, layout: Dictionary) -> Dictionary:
	var max_error: float = 0.0
	var previous: Vector3 = (points[1]-points[0]).normalized()
	var sampled := PackedVector3Array([Vector3.ZERO])
	for index: int in range(1,points.size()):
		var edge: Vector3 = points[index]-points[index-1]
		max_error = maxf(max_error,absf(edge.length()-source[index].distance_to(source[index-1])))
		if previous.angle_to(edge.normalized())>Tied.MAX_TURN:
			return {}
		previous = edge.normalized()
		if index>=handle:
			sampled.append(frame*points[index])
	if max_error>Tied.TOLERANCE_M or points[0]!=source[0] or points[1]!=source[1]:
		return {}
	var geometry: Dictionary = _qualify(sampled,layout)
	if geometry.is_empty():
		return {}
	geometry["points"] = points
	geometry["segment_error"] = max_error
	geometry["coil_start"] += handle-1
	return geometry


static func _qualify(sampled: PackedVector3Array, layout: Dictionary) -> Dictionary:
	var previous: Vector3 = (sampled[1]-layout.center).slide(layout.axis)
	var winding: float = 0.0
	var height: float = 0.0
	var start: int = -1
	for index: int in range(2,sampled.size()):
		var delta: Vector3 = sampled[index]-layout.center
		var radial: Vector3 = delta.slide(layout.axis)
		var angle: float = previous.signed_angle_to(radial,layout.axis)*layout.sign
		if angle< -0.0001 or angle>TAU/MIN_COIL_SAMPLES_PER_TURN*1.1 or radial.length()<layout.tie_radius*0.9:
			return {}
		winding += angle/TAU
		var current_height: float = delta.dot(layout.axis)
		if current_height<height-Tied.TOLERANCE_M:
			return {}
		height = current_height
		if winding>=TRANSITION_TURNS:
			if start<0:
				start = index
			if absf(radial.length()-layout.radius)>Tied.TOLERANCE_M*4.0:
				return {}
		previous = radial
	winding -= TRANSITION_TURNS
	if start<0 or sampled.size()-start<floori(layout.turns*MIN_COIL_SAMPLES_PER_TURN):
		return {}
	if absf(winding-layout.turns)>TURN_TOLERANCE or height>layout.radius*(0.65+MAX_PITCH_RATIO*(layout.turns+TRANSITION_TURNS+TURN_TOLERANCE))+Tied.TOLERANCE_M:
		return {}
	return {"winding":winding,"coil_start":start,"height":height}
