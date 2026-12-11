extends RefCounted
## Rest-preview correction of generated children only, in body-local metres.
## Ownership is inherited from the expansion; no solver or collision claim.
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
const MIN_SEGMENT_M: float = 0.000001
const FIT_TOLERANCE_M: float = 0.000002
const MAX_RELATIVE_LENGTH_CHANGE: float = 0.30
const MAX_SEGMENT_STRETCH: float = 3.0
const MIN_SEGMENT_RATIO: float = 0.15
const MAX_TURN_RADIANS: float = PI*110.0/180.0
const MAX_DISPLACEMENT_RATIO: float = 0.65
const MAX_DISPLACEMENT_M: float = 0.18
const MAX_PIN_FRACTION_ERROR: float = 0.10

## Optional source weights from FollicleExpansion.blend_sources detect
## incompatible accessory partitions if the caller has not prepartitioned.
## Pin fractions refer to actual output arc lengths, not point indices.
static func correct(expanded: Dictionary, guides: Dictionary, parents: Dictionary, records: Dictionary, fit_status: Dictionary, sources: Dictionary = {}) -> Dictionary:
	var curves: Dictionary[int,PackedVector3Array] = {}
	var result: Dictionary = {"curves":curves,"pin_fractions":{},"corrected":0,"omitted":0,
		"omitted_reasons":{},"invalid_guides":{},"max_relative_length_change":0.0,
		"max_handle_error_m":0.0,"max_displacement_m":0.0,"max_segment_stretch":0.0,
		"max_turn_degrees":0.0,"max_pin_fraction_error":0.0}
	var membership: Dictionary = _membership(records)
	var prepared: Dictionary = _prepare_guides(guides,records,fit_status,membership,result)
	for id: int in expanded:
		if guides.has(id):
			_omit(result,id,"authored_id_in_expansion")
			continue
		var parent: int = parents.get(id,-1)
		if not guides.has(parent):
			_omit(result,id,"missing_parent")
			continue
		if not _compatible_sources(parent,sources.get(id,{}),membership):
			_omit(result,id,"cross_accessory_blend")
			continue
		if not membership.has(parent):
			curves[id] = expanded[id]
			continue
		if not prepared.has(parent):
			_omit(result,id,"attachment_unqualified")
			continue
		var candidate: Dictionary = _correct_child(expanded[id],prepared[parent])
		if not candidate.get("valid",false):
			_omit(result,id,candidate.get("reason","correction_invalid"))
			continue
		curves[id] = candidate.points
		var pins: Array[float] = [candidate.fraction]
		result.pin_fractions[id] = pins
		result.corrected += 1
		for metric: String in ["max_relative_length_change","max_handle_error_m","max_displacement_m","max_segment_stretch","max_turn_degrees","max_pin_fraction_error"]:
			result[metric] = maxf(result[metric],candidate[metric])
	return result

static func _membership(records: Dictionary) -> Dictionary:
	var membership: Dictionary = {}
	for id: int in records:
		for member: int in records[id].members:
			# Schema excludes overlaps, but a malformed runtime input cannot
			# arbitrarily choose one of two attachments.
			membership[member] = -1 if membership.has(member) else id
	return membership

static func _compatible_sources(parent: int, sources: Dictionary, membership: Dictionary) -> bool:
	var owner: int = membership.get(parent,-2)
	for source: int in sources:
		if sources[source]>0.0 and membership.get(source,-2)!=owner:
			return false
	return true

static func _omit(result: Dictionary, id: int, reason: String) -> void:
	result.omitted += 1
	result.omitted_reasons[id] = reason

static func _prepare_guides(guides: Dictionary, records: Dictionary, fit_status: Dictionary, membership: Dictionary, result: Dictionary) -> Dictionary:
	var prepared: Dictionary = {}
	for id: int in membership:
		var accessory: int = membership[id]
		if accessory<0 or not guides.has(id) or not fit_status.get(accessory,{}).get("valid",false):
			result.invalid_guides[id] = "attachment_unqualified"
			continue
		var entry: Dictionary = _prepare_parent(guides[id],records[accessory],fit_status[accessory])
		if entry.is_empty():
			result.invalid_guides[id] = "parent_handle_unqualified"
			continue
		prepared[id] = entry
		var pins: Array[float] = [entry.fraction]
		result.pin_fractions[id] = pins
	return prepared

static func _prepare_parent(points: PackedVector3Array, record: Dictionary, fit: Dictionary) -> Dictionary:
	var arc: PackedFloat64Array = _arc(points)
	if arc.is_empty():
		return {}
	var handle: int = Gather.handle_index(points,record.fraction)
	if handle<2 or handle>=points.size():
		return {}
	var center: Vector3 = fit.get("center",Vector3.INF)
	var axis: Vector3 = fit.get("axis",Vector3.ZERO)
	var radius: float = record.radius_m
	if not center.is_finite() or not axis.is_normalized() or not is_finite(radius) or radius<=0.0:
		return {}
	var delta: Vector3 = points[handle]-center
	var radial: Vector3 = delta.slide(axis)
	var half_thickness: float = maxf(0.0005,radius*(0.5 if record.kind==1 else 0.25))
	if radial.length()>radius+FIT_TOLERANCE_M or absf(delta.dot(axis))>half_thickness+FIT_TOLERANCE_M:
		return {}
	return {"points":points,"arc":arc,"handle":handle,"fraction":arc[handle]/arc[-1],
		"center":center,"axis":axis,"radius":radius}

static func _arc(points: PackedVector3Array) -> PackedFloat64Array:
	if points.size()<4 or points.size()>64 or not points[0].is_finite():
		return PackedFloat64Array()
	var arc := PackedFloat64Array([0.0])
	for i: int in range(1,points.size()):
		var length: float = points[i].distance_to(points[i-1])
		if not points[i].is_finite() or not is_finite(length) or length<MIN_SEGMENT_M:
			return PackedFloat64Array()
		arc.append(arc[-1]+length)
	if arc[-1]<0.001 or arc[-1]>1.000001:
		return PackedFloat64Array()
	return arc

static func _sample(points: PackedVector3Array, arc: PackedFloat64Array, distance: float) -> Vector3:
	if distance<=0.0:
		return points[0]
	if distance>=arc[-1]:
		return points[-1]
	var index: int = 1
	while arc[index]<distance:
		index += 1
	return points[index-1].lerp(points[index],(distance-arc[index-1])/(arc[index]-arc[index-1]))

static func _target_offset(child_handle: Vector3, parent: Dictionary) -> Vector3:
	var point: Vector3 = parent.points[parent.handle]
	var delta: Vector3 = point-parent.center
	var radial: Vector3 = delta.slide(parent.axis)
	var variation: Vector3 = (child_handle-point).slide(parent.axis).limit_length(parent.radius*0.10)
	# Inset the child into the clear opening instead of placing it directly
	# on the parent's boundary. Retain a small amount of its original spread.
	var target: Vector3 = parent.center+radial*0.80+variation
	return target-point

static func _correct_child(points: PackedVector3Array, parent: Dictionary) -> Dictionary:
	var arc: PackedFloat64Array = _arc(points)
	if arc.is_empty():
		return {"reason":"child_curve_invalid"}
	var index: int = 2
	var distance: float = INF
	for i: int in range(2,points.size()):
		var error: float = absf(arc[i]-arc[-1]*parent.fraction)
		if error<distance-Gather.HANDLE_TIE_EPSILON_M:
			index = i
			distance = error
	# The first two points stay pinned, and at least one tail edge survives.
	if index<2 or index>=points.size()-1:
		return {"reason":"child_handle_unavailable"}
	var offset: Vector3 = _target_offset(points[index],parent)
	var corrected: PackedVector3Array = points.duplicate()
	var parent_pin: float = parent.arc[1]
	var parent_handle: float = parent.arc[parent.handle]
	for i: int in range(2,points.size()):
		if i<=index:
			var progress: float = (arc[i]-arc[1])/(arc[index]-arc[1])
			var sample: Vector3 = _sample(parent.points,parent.arc,lerpf(parent_pin,parent_handle,progress))
			corrected[i] = points[i].lerp(sample+offset,smoothstep(0.0,1.0,progress))
		else:
			var progress: float = (arc[i]-arc[index])/(arc[-1]-arc[index])
			corrected[i] = _sample(parent.points,parent.arc,lerpf(parent_handle,parent.arc[-1],progress))+offset
	var measured: Dictionary = _measure(points,corrected,arc,index,parent)
	if measured.get("valid",false):
		measured["points"] = corrected
	return measured

static func _measure(source: PackedVector3Array, points: PackedVector3Array, source_arc: PackedFloat64Array, handle: int, parent: Dictionary) -> Dictionary:
	var arc: PackedFloat64Array = _arc(points)
	if arc.is_empty():
		return {"reason":"corrected_curve_invalid"}
	var relative_length: float = absf(arc[-1]/source_arc[-1]-1.0)
	if relative_length>MAX_RELATIVE_LENGTH_CHANGE:
		return {"reason":"length_change_excessive"}
	var fraction: float = arc[handle]/arc[-1]
	var fraction_error: float = absf(fraction-parent.fraction)
	if fraction_error>MAX_PIN_FRACTION_ERROR:
		return {"reason":"pin_fraction_drift"}
	var displacement: float = 0.0
	var stretch: float = 0.0
	var turn: float = 0.0
	for i: int in range(1,points.size()):
		displacement = maxf(displacement,points[i].distance_to(source[i]))
		var ratio: float = (arc[i]-arc[i-1])/(source_arc[i]-source_arc[i-1])
		if ratio<MIN_SEGMENT_RATIO or ratio>MAX_SEGMENT_STRETCH:
			return {"reason":"segment_distortion_excessive"}
		stretch = maxf(stretch,ratio)
		if i>1:
			turn = maxf(turn,(points[i-1]-points[i-2]).angle_to(points[i]-points[i-1]))
	if displacement>minf(MAX_DISPLACEMENT_M,source_arc[-1]*MAX_DISPLACEMENT_RATIO):
		return {"reason":"displacement_excessive"}
	if turn>MAX_TURN_RADIANS:
		return {"reason":"turn_excessive"}
	var delta: Vector3 = points[handle]-parent.center
	if delta.slide(parent.axis).length()>parent.radius+FIT_TOLERANCE_M or absf(delta.dot(parent.axis))>FIT_TOLERANCE_M:
		return {"reason":"handle_outside_opening"}
	return {"valid":true,"fraction":fraction,"max_pin_fraction_error":fraction_error,
		"max_relative_length_change":relative_length,"max_handle_error_m":points[handle].distance_to(parent.points[parent.handle]),
		"max_displacement_m":displacement,"max_segment_stretch":stretch,"max_turn_degrees":rad_to_deg(turn)}
