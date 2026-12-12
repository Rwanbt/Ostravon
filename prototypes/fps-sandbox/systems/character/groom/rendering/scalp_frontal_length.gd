extends RefCounted
## Experimental length-only recovery inside the frontal transition.
## Never increases fibre caliber, changes roots or modifies authored guides.
## This is a bounded preview deformation, not a scalp collision solver.
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const MAX_RECOVERY: float = 0.10
const MAX_DISPLACEMENT_M: float = 0.005

static func apply(strands: Dictionary, samples: Dictionary, guide_curves: Dictionary, labels: Dictionary, regional_taper: float) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	if not is_finite(regional_taper) or regional_taper<0.0 or regional_taper>1.0:
		return {}
	for key: String in ["curves","parents","pin_fractions","width_scales"]:
		if not strands.get(key) is Dictionary:
			return {}
	var margins: Variant = samples.get("margins")
	var weights: Variant = samples.get("hairline_weights")
	if not margins is PackedFloat32Array or not weights is PackedFloat32Array or margins.size()!=weights.size() or margins.size()>Limits.MAX_ROOTS or strands.curves.size()>margins.size():
		return {}
	var result: Dictionary = strands.duplicate()
	result.curves = strands.curves.duplicate()
	var metrics: Dictionary = {"frontal_length_changed":0,"frontal_length_candidates":0,"frontal_length_protected":0,"frontal_length_max_displacement_m":0.0,"frontal_length_max_relative_recovery":0.0,"frontal_length_added_m":0.0}
	var protected: Dictionary = {}
	for id: Variant in strands.pin_fractions:
		if not strands.parents.has(id) or not strands.pin_fractions[id] is Array:
			return {}
		if not strands.pin_fractions[id].is_empty():
			protected[strands.parents[id]] = true
	var parent_lengths: Dictionary = {}
	var ids: Array = strands.curves.keys()
	ids.sort()
	for id: Variant in ids:
		if not id is int or id<0 or id>=margins.size() or not strands.curves[id] is PackedVector3Array:
			return {}
		var parent: Variant = strands.parents.get(id)
		if not parent is int or not guide_curves.get(parent) is PackedVector3Array or not labels.get(parent,0) is int:
			return {}
		var margin: float = margins[id]
		var weight: float = weights[id]
		if not is_finite(margin) or margin<0.0 or not is_finite(weight) or weight<0.0 or weight>1.0:
			return {}
		var line: PackedVector3Array = strands.curves[id]
		if line.size()<4 or line.size()>64:
			return {}
		# Preserve the outermost 2 mm. Recover only part of the existing
		# shortening, and fade to zero when the baseline reaches full length.
		var transition: float = lerpf(0.018,0.007,regional_taper*weight)
		var variation: float = float((id*1103515245+12345)&1023)/1023.0
		var minimum: float = lerpf(0.55,0.75,variation)
		var baseline: float = lerpf(minimum,1.0,smoothstep(0.0,transition,margin))
		var desired: float = minf(MAX_RECOVERY,1.0-baseline)*smoothstep(0.002,0.004,margin)*weight*regional_taper
		if desired<=0.000001:
			continue
		if protected.has(parent) or labels.get(parent,0)>=768:
			metrics.frontal_length_protected += 1
			continue
		metrics.frontal_length_candidates += 1
		if not parent_lengths.has(parent):
			parent_lengths[parent] = _length(guide_curves[parent])
		var length: float = _length(line)
		var nominal: float = parent_lengths[parent]
		if length<=0.0 or nominal<=0.0:
			return {}
		var max_radius: float = 0.0
		for point: Vector3 in line:
			max_radius = maxf(max_radius,point.distance_to(line[0]))
		var added_ratio: float = minf(nominal*desired/length,minf(maxf(0.0,nominal/length-1.0),MAX_DISPLACEMENT_M/maxf(max_radius,0.000001)))
		if added_ratio<=0.000001:
			continue
		var candidate: PackedVector3Array = line.duplicate()
		var displacement: float = 0.0
		for i: int in range(1,line.size()):
			candidate[i] = line[0]+(line[i]-line[0])*(1.0+added_ratio)
			displacement = maxf(displacement,candidate[i].distance_to(line[i]))
		if displacement>MAX_DISPLACEMENT_M+0.000001:
			continue
		result.curves[id] = candidate
		metrics.frontal_length_changed += 1
		metrics.frontal_length_added_m += _length(candidate)-length
		metrics.frontal_length_max_displacement_m = maxf(metrics.frontal_length_max_displacement_m,displacement)
		metrics.frontal_length_max_relative_recovery = maxf(metrics.frontal_length_max_relative_recovery,added_ratio*length/nominal)
	metrics.frontal_length_ms = (Time.get_ticks_usec()-started)/1000.0
	result.merge(metrics,true)
	return result

static func _length(line: PackedVector3Array) -> float:
	if line.size()<4 or line.size()>64 or not line[0].is_finite():
		return -1.0
	var total: float = 0.0
	for i: int in range(1,line.size()):
		var edge: float = line[i].distance_to(line[i-1])
		if not line[i].is_finite() or not is_finite(edge) or edge<0.000001:
			return -1.0
		total += edge
	return total
