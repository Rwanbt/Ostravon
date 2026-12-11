extends RefCounted
## Opt-in interpolation of independent rest-preview strands. The stencil
## provider owns label compatibility. Pinned strands are never re-authored.
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const MAX_SOURCES: int = 8
const DIRECTION_SAMPLES: int = 24
const MIN_DIRECTION_DOT: float = 0.15
const FULL_DIRECTION_DOT: float = 0.80
const MAX_LENGTH_RATIO: float = 1.5
const MAX_LENGTH_CHANGE: float = 0.30
const MIN_RETAINED_LENGTH: float = 0.85
const EPS: float = 0.000001

## Stencils: sample ID -> {canonical parent ID: normalized weight}.
## Any unused/incompatible contribution returns smoothly to the anchor.
## Optional labels dictionary (canonical ID -> label) independently guards
## partitions when available; the stencil must already be label-compatible.
static func expand(samples: Dictionary, canonical_positions: PackedVector3Array, canonical_normals: PackedVector3Array, curves: Dictionary[int,PackedVector3Array], pins: Dictionary, weights_by_sample: Dictionary, options: Dictionary = {}) -> Dictionary:
	var strength: Variant = options.get("strength",1.0)
	var labels: Variant = options.get("labels",{})
	if not _range(strength,0.0,1.0) or not labels is Dictionary or weights_by_sample.size()>Strands.MAX_STRANDS:
		return {}
	var base_options: Dictionary = options.duplicate()
	base_options.erase("strength")
	base_options.erase("labels")
	var result: Dictionary = Strands.expand(samples,canonical_positions,canonical_normals,curves,pins,base_options)
	if result.is_empty():
		return {}
	var started: int = Time.get_ticks_usec()
	result["blended"] = 0
	result["blend_rejected"] = 0
	result["blend_skipped_pins"] = 0
	result["blend_reasons"] = {}
	result["max_blend_length_error"] = 0.0
	result["max_blend_relative_change"] = 0.0
	result["flow_ms"] = 0.0
	if strength==0.0:
		return result
	var prepared: Dictionary = {}
	var pairs: Dictionary = {}
	for id: int in result.curves:
		if not weights_by_sample.has(id):
			continue
		var anchor: int = result.parents[id]
		var weights: Variant = weights_by_sample[id]
		if result.pin_fractions.has(id) or _pinned(anchor,pins):
			result.blend_skipped_pins += 1
			continue
		if not _valid_stencil(weights,anchor,canonical_positions.size()):
			_reject(result,"invalid_stencil")
			continue
		var pinned: bool = false
		for source: int in weights:
			if weights[source]>0.0 and _pinned(source,pins):
				pinned = true
				break
		if pinned:
			result.blend_skipped_pins += 1
			continue
		if weights.size()<2:
			continue
		var parent: Dictionary = _cached_parent(anchor,canonical_positions,canonical_normals,curves,prepared)
		if parent.is_empty():
			_reject(result,"invalid_anchor")
			continue
		var child: PackedVector3Array = result.curves[id]
		var candidate: Dictionary = _blend(anchor,child,samples.normals[id],weights,float(strength),labels,parent,canonical_positions,canonical_normals,curves,prepared,pairs)
		if not candidate.get("valid",false):
			_reject(result,candidate.get("reason","blend_invalid"))
			continue
		result.curves[id] = candidate.points
		result.blended += 1
		result.max_blend_length_error = maxf(result.max_blend_length_error,candidate.error)
		result.max_blend_relative_change = maxf(result.max_blend_relative_change,candidate.relative_change)
		result.max_relative_length_change = maxf(result.max_relative_length_change,candidate.parent_change)
	result.flow_ms = (Time.get_ticks_usec()-started)/1000.0
	return result

static func _range(value: Variant, lower: float, upper: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value>=lower and value<=upper

static func _pinned(id: int, pins: Dictionary) -> bool:
	return pins.has(id) and (not pins[id] is Array or not pins[id].is_empty())

static func _valid_stencil(weights: Variant, anchor: int, count: int) -> bool:
	if not weights is Dictionary or weights.is_empty() or weights.size()>MAX_SOURCES or not weights.has(anchor):
		return false
	var total: float = 0.0
	for id: Variant in weights:
		if not id is int or id<0 or id>=count or not _range(weights[id],0.0,1.0):
			return false
		total += weights[id]
	return absf(total-1.0)<=0.001

static func _reject(result: Dictionary, reason: String) -> void:
	result.blend_rejected += 1
	result.blend_reasons[reason] = result.blend_reasons.get(reason,0)+1

static func _arc(points: PackedVector3Array) -> PackedFloat64Array:
	var arc := PackedFloat64Array([0.0])
	if points.size()<4 or points.size()>Strands.MAX_SAMPLES or not points[0].is_finite():
		return PackedFloat64Array()
	for i: int in range(1,points.size()):
		var edge: float = points[i].distance_to(points[i-1])
		if not points[i].is_finite() or not is_finite(edge) or edge<EPS:
			return PackedFloat64Array()
		arc.append(arc[-1]+edge)
	return arc

## Precompute parent normalized arc fractions and direction probes once.
static func _cached_parent(id: int, positions: PackedVector3Array, normals: PackedVector3Array, curves: Dictionary[int,PackedVector3Array], cache: Dictionary) -> Dictionary:
	if cache.has(id):
		return cache[id]
	cache[id] = {}
	if not curves.has(id) or not positions[id].is_finite() or not normals[id].is_finite() or absf(normals[id].length_squared()-1.0)>0.001:
		return {}
	var points: PackedVector3Array = curves[id]
	var arc: PackedFloat64Array = _arc(points)
	if arc.is_empty() or arc[-1]<0.001 or arc[-1]>1.000002 or points[0].distance_to(positions[id])>Strands.ROOT_TOLERANCE_M or (points[1]-points[0]).dot(normals[id])<=0.0:
		return {}
	var fractions := PackedFloat64Array()
	var probes := PackedFloat64Array()
	for distance: float in arc:
		fractions.append(distance/arc[-1])
	for i: int in DIRECTION_SAMPLES:
		probes.append(float(i)/(DIRECTION_SAMPLES-1))
	var relative := PackedVector3Array()
	for point: Vector3 in points:
		relative.append(point-points[0])
	var entry: Dictionary = {"points":relative,"arc":arc,"fractions":fractions,"length":arc[-1],"normal":normals[id]}
	entry["probes"] = _sample(entry,probes)
	cache[id] = entry
	return entry

## Linear traversal of the polyline, cached per directed parent pair.
static func _sample(source: Dictionary, fractions: PackedFloat64Array) -> PackedVector3Array:
	var points: PackedVector3Array = source.points
	var arc: PackedFloat64Array = source.arc
	var output := PackedVector3Array()
	var segment: int = 1
	for fraction: float in fractions:
		var distance: float = fraction*source.length
		while segment<arc.size()-1 and arc[segment]<distance:
			segment += 1
		output.append(points[segment-1].lerp(points[segment],(distance-arc[segment-1])/(arc[segment]-arc[segment-1])))
	return output

static func _pair(anchor_id: int, neighbor_id: int, anchor: Dictionary, neighbor: Dictionary, cache: Dictionary) -> Dictionary:
	var key := Vector2i(anchor_id,neighbor_id)
	if cache.has(key):
		return cache[key]
	var ratio: float = maxf(anchor.length,neighbor.length)/minf(anchor.length,neighbor.length)
	var factor: float = 1.0-smoothstep(1.15,MAX_LENGTH_RATIO,ratio)
	factor *= smoothstep(0.35,0.85,anchor.normal.dot(neighbor.normal))
	if factor<=0.0:
		cache[key] = {}
		return {}
	var rotation := Quaternion(neighbor.normal,anchor.normal)
	var a: PackedVector3Array = anchor.probes
	var b: PackedVector3Array = neighbor.probes
	var direction_dot: float = 1.0
	for i: int in range(1,a.size()):
		var da: Vector3 = a[i]-a[i-1]
		var db: Vector3 = rotation*(b[i]-b[i-1])
		if da.length_squared()<EPS*EPS or db.length_squared()<EPS*EPS:
			direction_dot = -1.0
			break
		direction_dot = minf(direction_dot,da.normalized().dot(db.normalized()))
	var original_a: PackedVector3Array = anchor.points
	var original_b: PackedVector3Array = neighbor.points
	# Explicit endpoint gates catch sharp root/tip differences hidden by probes.
	direction_dot = minf(direction_dot,original_a[1].normalized().dot(rotation*original_b[1].normalized()))
	direction_dot = minf(direction_dot,(original_a[-1]-original_a[-2]).normalized().dot(rotation*(original_b[-1]-original_b[-2]).normalized()))
	factor *= smoothstep(MIN_DIRECTION_DOT,FULL_DIRECTION_DOT,direction_dot)
	if factor<=0.0:
		cache[key] = {}
		return {}
	var sampled: PackedVector3Array = _sample(neighbor,anchor.fractions)
	var entry: Dictionary = {"factor":factor,"points":sampled,"normal":neighbor.normal,"length":neighbor.length}
	cache[key] = entry
	return entry

static func _blend(anchor_id: int, child: PackedVector3Array, normal: Vector3, weights: Dictionary, strength: float, labels: Dictionary, anchor: Dictionary, positions: PackedVector3Array, normals: PackedVector3Array, curves: Dictionary[int,PackedVector3Array], prepared: Dictionary, pairs: Dictionary) -> Dictionary:
	if child.size()!=anchor.points.size():
		return {"reason":"anchor_sampling_mismatch"}
	var shapes: Array[PackedVector3Array] = []
	var rotations: Array[Basis] = []
	var factors := PackedFloat64Array()
	var ids: Array[int] = []
	ids.assign(weights.keys())
	ids.sort()
	var total: float = 0.0
	var weighted_length: float = 0.0
	for id: int in ids:
		if id==anchor_id or weights[id]<=0.0:
			continue
		if labels.has(id)!=labels.has(anchor_id) or labels.get(id)!=labels.get(anchor_id):
			continue
		var neighbor: Dictionary = _cached_parent(id,positions,normals,curves,prepared)
		if neighbor.is_empty():
			continue
		var pair: Dictionary = _pair(anchor_id,id,anchor,neighbor,pairs)
		if pair.is_empty():
			continue
		var weight: float = float(weights[id])*strength*pair.factor*smoothstep(0.25,0.75,normal.dot(pair.normal))
		if weight<=0.0:
			continue
		shapes.append(pair.points)
		rotations.append(Basis(Quaternion(pair.normal,normal)))
		factors.append(weight)
		weighted_length += pair.length*weight
		total += weight
	if total<=0.000001:
		return {"reason":"no_compatible_contribution"}
	var root: Vector3 = child[0]
	var base_arc: PackedFloat64Array = _arc(child)
	if base_arc.is_empty():
		return {"reason":"base_curve_invalid"}
	var hairline: float = base_arc[-1]/anchor.length
	var anchor_weight: float = maxf(0.0,1.0-total)
	var desired: float = base_arc[-1]*anchor_weight+weighted_length*hairline
	var output := PackedVector3Array()
	output.resize(child.size())
	for i: int in range(1,child.size()):
		output[i] = (child[i]-root)*anchor_weight
	for source: int in shapes.size():
		var shape: PackedVector3Array = shapes[source]
		var rotation: Basis = rotations[source]
		var factor: float = hairline*factors[source]
		for i: int in range(1,child.size()):
			output[i] += rotation*shape[i]*factor
	for i: int in range(1,child.size()):
		output[i] += root
	output[0] = root
	var arc: PackedFloat64Array = _arc(output)
	if arc.is_empty() or arc[-1]<desired*MIN_RETAINED_LENGTH or desired>1.000002:
		return {"reason":"shape_cancellation"}
	var relative_change: float = absf(desired/base_arc[-1]-1.0)
	if relative_change>MAX_LENGTH_CHANGE:
		return {"reason":"length_change"}
	var scale: float = desired/arc[-1]
	for i: int in range(1,output.size()):
		output[i] = root+(output[i]-root)*scale
	if (output[1]-root).dot(normal)<=0.0:
		return {"reason":"inward_root"}
	# Keep local direction changes bounded relative to the original anchor.
	for i: int in range(1,output.size()):
		var a: Vector3 = child[i]-child[i-1]
		var b: Vector3 = output[i]-output[i-1]
		if b.length_squared()<EPS*EPS or a.normalized().dot(b.normalized())<MIN_DIRECTION_DOT:
			return {"reason":"local_direction_change"}
	var measured: PackedFloat64Array = _arc(output)
	if measured.is_empty() or absf(measured[-1]-desired)>maxf(EPS,desired*0.001):
		return {"reason":"length_error"}
	return {"valid":true,"points":output,"error":absf(measured[-1]-desired)/desired,
		"relative_change":relative_change,"parent_change":absf(measured[-1]/anchor.length-1.0)}
