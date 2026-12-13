extends RefCounted
## Independent anatomical strand preview. One sample owns exactly one parent;
## no blending, collision or physical length guarantee.
const MAX_STRANDS: int = preload("res://systems/character/groom/data/scalp_preview_limits.gd").MAX_ROOTS
const DrapeTransport = preload("res://systems/character/groom/rendering/scalp_drape_transport.gd")
const LockTransport = preload("res://systems/character/groom/rendering/scalp_lock_transport.gd")
const MAX_SAMPLES: int = 64
const MAX_PINS: int = 8
const EPS: float = 0.000001
const ROOT_TOLERANCE_M: float = 0.000002
const MIN_NORMAL_DOT: float = 0.25
const MAX_LENGTH_CHANGE: float = 0.30
const MAX_PIN_FRACTION_ERROR: float = 0.10
const MAX_TURN: float = PI*110.0/180.0
const MAX_SEGMENT_STRETCH: float = 3.0
const MIN_SEGMENT_RATIO: float = 0.15
const MAX_TAIL_OFFSET_M: float = 0.001
const PIN_WINDOW: float = 0.12

## Input sample arrays share a stable index. Output dictionaries use that index,
## not the canonical parent ID. Invalid batches return {}; invalid individual
## strands are counted in omitted_reasons, with no detached fallback.
static func expand(samples: Dictionary, canonical_positions: PackedVector3Array, canonical_normals: PackedVector3Array, curves: Dictionary[int,PackedVector3Array], pins: Dictionary, options: Dictionary = {}) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var config: Dictionary = _config(samples,canonical_positions,canonical_normals,options)
	if config.is_empty():
		return {}
	var result: Dictionary = {"curves":{},"pin_fractions":{},"parents":{},"width_scales":{},
		"omitted":0,"attached":0,"omitted_reasons":{},"max_pin_error_m":0.0,
		"max_relative_length_change":0.0,"max_attached_length_change":0.0,"max_pin_fraction_error":0.0,"hairline_shortened":0}
	var output: Dictionary[int,PackedVector3Array] = {}
	var prepared: Dictionary = {}
	for id: int in config.positions.size():
		var parent: int = config.parents[id]
		if not prepared.has(parent):
			prepared[parent] = _prepare_parent(parent,canonical_positions,canonical_normals,curves,pins)
		var source: Dictionary = prepared[parent]
		if source.is_empty():
			_omit(result,"missing_or_invalid_parent")
			continue
		var candidate: Dictionary = _strand(id,config,source)
		if not candidate.get("valid",false):
			_omit(result,candidate.get("reason","strand_invalid"))
			continue
		output[id] = candidate.points
		result.parents[id] = parent
		result.width_scales[id] = candidate.width
		if not candidate.pins.is_empty():
			result.pin_fractions[id] = candidate.pins
			result.attached += 1
			result.max_attached_length_change = maxf(result.max_attached_length_change,candidate.max_relative_length_change)
		if candidate.shortened:
			result.hairline_shortened += 1
		for metric: String in ["max_pin_error_m","max_relative_length_change","max_pin_fraction_error"]:
			result[metric] = maxf(result[metric],candidate[metric])
	result.curves = output
	result["build_ms"] = (Time.get_ticks_usec()-started)/1000.0
	return result

static func _config(samples: Dictionary, positions: PackedVector3Array, normals: PackedVector3Array, options: Dictionary) -> Dictionary:
	if positions.is_empty() or positions.size()!=normals.size() or positions.size()>768:
		return {}
	var roots: Variant = samples.get("positions")
	var directions: Variant = samples.get("normals")
	var parents: Variant = samples.get("parents")
	var margins: Variant = samples.get("margins")
	if not roots is PackedVector3Array or not directions is PackedVector3Array or not parents is PackedInt32Array:
		return {}
	if not (margins is PackedFloat32Array or margins is PackedFloat64Array):
		return {}
	if roots.size()>MAX_STRANDS or directions.size()!=roots.size() or parents.size()!=roots.size() or margins.size()!=roots.size():
		return {}
	var regional: Variant = options.get("regional_taper",0.0)
	var drape_transport: Variant = options.get("drape_transport",0.0)
	var lock_transport: Variant = options.get("lock_transport",0.0)
	var lock_spread: Variant = options.get("lock_spread",0.0)
	var regional_weights: Variant = samples.get("hairline_weights",PackedFloat32Array())
	if not _range(regional,0.0,1.0) or not _range(drape_transport,0.0,1.0) or not _range(lock_transport,0.0,1.0) or (drape_transport>0.0 and lock_transport>0.0) or not _range(lock_spread,0.0,1.0) or (lock_spread>0.0 and lock_transport<=0.0):
		return {}
	if regional>0.0:
		if not regional_weights is PackedFloat32Array or regional_weights.size()!=roots.size():
			return {}
		for value: float in regional_weights:
			if not _range(value,0.0,1.0):
				return {}
	for key: Variant in options:
		if key not in ["hairline_width_m","hairline_min_length_scale","hairline_min_width_scale","regional_taper","drape_transport","lock_transport","lock_spread"]:
			return {}
	var width: Variant = options.get("hairline_width_m",0.018)
	var length_scale: Variant = options.get("hairline_min_length_scale",1.0 if lock_transport>0.0 else 0.55)
	var width_scale: Variant = options.get("hairline_min_width_scale",0.45)
	if not _range(width,0.001,0.05) or not _range(length_scale,0.25,1.0) or not _range(width_scale,0.25,1.0):
		return {}
	return {"positions":roots,"normals":directions,"parents":parents,"margins":margins,
		"hairline_width":float(width),"min_length":float(length_scale),"min_width":float(width_scale),"regional_taper":float(regional),"regional_weights":regional_weights,"drape_transport":float(drape_transport),"lock_transport":float(lock_transport),"lock_spread":float(lock_spread)}

static func _range(value: Variant, lower: float, upper: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value>=lower and value<=upper

static func _omit(result: Dictionary, reason: String) -> void:
	result.omitted += 1
	result.omitted_reasons[reason] = result.omitted_reasons.get(reason,0)+1

static func _prepare_parent(id: int, positions: PackedVector3Array, normals: PackedVector3Array, curves: Dictionary[int,PackedVector3Array], pins: Dictionary) -> Dictionary:
	if id<0 or id>=positions.size() or not curves.has(id) or not positions[id].is_finite() or not _unit(normals[id]):
		return {}
	var points: PackedVector3Array = curves[id]
	var arc: PackedFloat64Array = _arc(points)
	if arc.is_empty() or points[0].distance_to(positions[id])>ROOT_TOLERANCE_M or (points[1]-points[0]).dot(normals[id])<=0.0:
		return {}
	var values: Variant = pins.get(id,[])
	if not values is Array or values.size()>MAX_PINS:
		return {}
	var fractions: Array[float] = []
	for value: Variant in values:
		if not _range(value,0.0,1.0) or float(value)*arc[-1]<=arc[1]+EPS:
			return {}
		if not fractions.has(float(value)):
			fractions.append(float(value))
	fractions.sort()
	var prepared: Dictionary = _insert_pins(points,arc,fractions)
	if prepared.is_empty():
		return {}
	prepared["root"] = positions[id]
	prepared["normal"] = normals[id]
	prepared["length"] = arc[-1]
	return prepared

static func _unit(normal: Vector3) -> bool:
	return normal.is_finite() and absf(normal.length_squared()-1.0)<=0.001

static func _arc(points: PackedVector3Array) -> PackedFloat64Array:
	if points.size()<4 or points.size()>MAX_SAMPLES or not points[0].is_finite():
		return PackedFloat64Array()
	var arc := PackedFloat64Array([0.0])
	for i: int in range(1,points.size()):
		var edge: float = points[i].distance_to(points[i-1])
		if not points[i].is_finite() or not is_finite(edge) or edge<EPS:
			return PackedFloat64Array()
		arc.append(arc[-1]+edge)
	if arc[-1]<0.001 or arc[-1]>1.000002:
		return PackedFloat64Array()
	return arc

## Preserve the original polyline and insert exact arc samples at every pin.
## If a 64-point parent needs insertion, remove nearest nonmandatory samples.
static func _insert_pins(points: PackedVector3Array, arc: PackedFloat64Array, pins: Array[float]) -> Dictionary:
	var samples: Array[float] = []
	for distance: float in arc:
		samples.append(distance)
	var required: Array[float] = [0.0,arc[1],arc[-1]]
	for fraction: float in pins:
		var target: float = fraction*arc[-1]
		var nearest: int = samples.bsearch(target)
		if nearest>0 and absf(samples[nearest-1]-target)<EPS:
			nearest -= 1
		if nearest<samples.size() and absf(samples[nearest]-target)<EPS:
			if not required.has(samples[nearest]):
				samples[nearest] = target
		else:
			samples.insert(nearest,target)
		if not required.has(target):
			required.append(target)
	while samples.size()>MAX_SAMPLES:
		var best: int = -1
		var distance: float = INF
		for i: int in range(2,samples.size()-1):
			if required.has(samples[i]):
				continue
			var spacing: float = minf(samples[i]-samples[i-1],samples[i+1]-samples[i])
			if spacing<distance:
				best = i
				distance = spacing
		if best<0:
			return {}
		samples.remove_at(best)
	var resampled := PackedVector3Array()
	var indices: Array[int] = []
	var segment: int = 1
	for distance: float in samples:
		while segment<arc.size()-1 and arc[segment]<distance:
			segment += 1
		resampled.append(points[segment-1].lerp(points[segment],(distance-arc[segment-1])/(arc[segment]-arc[segment-1])))
	for fraction: float in pins:
		var index: int = samples.find(fraction*arc[-1])
		if index<2:
			return {}
		indices.append(index)
	var resampled_arc: PackedFloat64Array = _arc(resampled)
	if resampled_arc.is_empty():
		return {}
	var weights := PackedFloat32Array()
	for distance: float in samples:
		weights.append(_offset_weight(distance,arc[-1],arc[1],pins))
	return {"points":resampled,"arc":resampled_arc,"indices":indices,"fractions":pins,"weights":weights}

static func _offset_weight(distance: float, length: float, first_edge: float, pins: Array[float]) -> float:
	if pins.is_empty() or distance<=first_edge:
		return 1.0
	var fraction: float = distance/length
	var first: float = pins[0]
	if fraction<=first:
		return 1.0-smoothstep(first_edge/length,first,fraction)
	var factor: float = 1.0
	for pin: float in pins:
		factor = minf(factor,smoothstep(0.0,PIN_WINDOW,absf(pin-fraction)))
	return -factor

static func _strand(id: int, config: Dictionary, parent: Dictionary) -> Dictionary:
	var root: Vector3 = config.positions[id]
	var normal: Vector3 = config.normals[id]
	var margin: float = config.margins[id]
	if not root.is_finite() or not _unit(normal) or not is_finite(margin) or margin<0.0 or normal.dot(parent.normal)<MIN_NORMAL_DOT:
		return {"reason":"sample_invalid"}
	var rotation := Quaternion(parent.normal,normal)
	var points: PackedVector3Array = parent.points
	var attached: bool = not parent.indices.is_empty()
	var transition: float = config.hairline_width
	# Keep attached strands byte-identical for the same sample binding.
	if not attached and config.regional_taper>0.0:
		transition = lerpf(transition,minf(transition,0.007),config.regional_taper*config.regional_weights[id])
	var width: float = smoothstep(0.0,transition,margin)
	var variation: float = float((id*1103515245+12345)&1023)/1023.0
	var length_scale: float = 1.0 if attached else lerpf(lerpf(config.min_length,minf(1.0,config.min_length+0.20),variation),1.0,width)
	var width_scale: float = lerpf(lerpf(config.min_width,minf(1.0,config.min_width+0.20),variation),1.0,width)
	var generated := PackedVector3Array()
	if not attached and config.lock_transport>0.0:
		generated = LockTransport.transport(points,parent.normal,root,normal,length_scale,config.lock_transport,config.lock_spread)
		if generated.size()!=points.size():
			return {"reason":"lock_transport_invalid"}
	elif not attached and config.drape_transport>0.0:
		generated = DrapeTransport.transport(points,parent.normal,root,normal,length_scale,config.drape_transport)
		if generated.size()!=points.size():
			return {"reason":"drape_transport_invalid"}
	else:
		generated.resize(points.size())
		generated[0] = root
		for i: int in range(1,points.size()):
			var transported: Vector3 = root+rotation*(points[i]-points[0])*length_scale
			if not attached or i==1:
				generated[i] = transported
				continue
			var weight: float = parent.weights[i]
			var offset: Vector3 = transported-points[i]
			generated[i] = points[i]+(offset*weight if weight>=0.0 else offset.limit_length(MAX_TAIL_OFFSET_M)*(-weight))
	for index: int in parent.indices:
		generated[index] = points[index]
	if (generated[1]-root).dot(normal)<=0.0:
		return {"reason":"root_tangent_invalid"}
	var result: Dictionary = _measure(generated,parent,attached,length_scale)
	if result.get("valid",false):
		result["points"] = generated
		result["width"] = width_scale
		result["shortened"] = length_scale<0.999999
	return result

static func _measure(points: PackedVector3Array, parent: Dictionary, attached: bool, length_scale: float) -> Dictionary:
	var arc: PackedFloat64Array = _arc(points)
	if arc.is_empty():
		return {"reason":"strand_curve_invalid"}
	var relative_length: float = absf(arc[-1]/parent.length-1.0)
	if attached and relative_length>MAX_LENGTH_CHANGE:
		return {"reason":"attached_length_change"}
	var output_pins: Array[float] = []
	var max_error: float = 0.0
	var max_fraction_error: float = 0.0
	if attached:
		for i: int in range(1,points.size()):
			var ratio: float = (arc[i]-arc[i-1])/(parent.arc[i]-parent.arc[i-1])
			if ratio<MIN_SEGMENT_RATIO or ratio>MAX_SEGMENT_STRETCH:
				return {"reason":"attached_segment_distortion"}
			if i>1 and (points[i-1]-points[i-2]).angle_to(points[i]-points[i-1])>MAX_TURN:
				return {"reason":"attached_turn"}
		for i: int in parent.indices.size():
			var index: int = parent.indices[i]
			var fraction: float = arc[index]/arc[-1]
			max_error = maxf(max_error,points[index].distance_to(parent.points[index]))
			max_fraction_error = maxf(max_fraction_error,absf(fraction-parent.fractions[i]))
			output_pins.append(fraction)
		if max_error>ROOT_TOLERANCE_M or max_fraction_error>MAX_PIN_FRACTION_ERROR:
			return {"reason":"attachment_residual"}
	elif absf(arc[-1]-parent.length*length_scale)>maxf(ROOT_TOLERANCE_M,parent.length*0.001):
		return {"reason":"transport_length_error"}
	return {"valid":true,"pins":output_pins,"max_pin_error_m":max_error,
		"max_relative_length_change":relative_length,"max_pin_fraction_error":max_fraction_error}
