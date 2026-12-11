extends RefCounted
## Render-only micro-clumps. Neutral roots select a fixed, compatible local
## anchor; geometry is attracted only partially. No collision/physics claim.
const MAX_STRANDS: int = preload("res://systems/character/groom/data/scalp_preview_limits.gd").MAX_ROOTS
const MAX_POINTS: int = 64
const PROTECTED_LABEL: int = 768
const MAX_ANCHORS_PER_CELL: int = 8
const MIN_RADIUS_M: float = 0.001
const MAX_RADIUS_M: float = 0.020
const MAX_DISPLACEMENT_M: float = 0.003
const MAX_EDGE_ERROR_M: float = 0.000002
const EPS: float = 0.000001
const PROBES: Array[float] = [0.20,0.50,0.85]

## neutral_positions uses the independent sample IDs, not canonical IDs.
## labels uses canonical parent IDs; >=768 is a protected partition.
## Strength zero is an exact geometry no-op, including flyaway.
static func apply(strands: Dictionary, neutral_positions: PackedVector3Array, labels: Dictionary, strength: float, radius_m: float, flyaway: float = 0.0) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	if not _range(strength,0.0,1.0) or not _range(radius_m,MIN_RADIUS_M,MAX_RADIUS_M) or not _range(flyaway,0.0,1.0):
		return {}
	if not strands.get("curves") is Dictionary or not strands.get("parents") is Dictionary or not strands.get("pin_fractions") is Dictionary:
		return {}
	if neutral_positions.size()>MAX_STRANDS or strands.curves.size()>neutral_positions.size():
		return {}
	var metrics: Dictionary = {
		"clump_changed":0,"clump_anchors":0,"clump_skipped_pins":0,
		"clump_skipped_protected":0,"clump_rejected":0,"clump_flyaways":0,
		"clump_unassigned":0,"clump_candidate_checks":0,"clump_max_candidates":0,
		"clump_max_displacement_m":0.0,"clump_max_edge_error_m":0.0,
		"clump_max_relative_length_change":0.0,
		"clump_mean_separation_before_m":0.0,"clump_mean_separation_after_m":0.0,
		"clump_min_tip_ratio":1.0,"clump_strength":strength,
		"clump_radius_m":radius_m,"clump_flyaway_strength":flyaway
	}
	# Disabled mode needs no neighborhood or arc preparation.
	if strength==0.0:
		var disabled: Dictionary = strands.duplicate(true)
		metrics.clump_ms = (Time.get_ticks_usec()-started)/1000.0
		disabled.merge(metrics,true)
		return disabled
	var ids: Array[int] = []
	for key: Variant in strands.curves:
		if not key is int or key<0 or key>=neutral_positions.size() or not strands.curves[key] is PackedVector3Array:
			return {}
		var parent: Variant = strands.parents.get(key,-1)
		if not parent is int or parent<0 or parent>=PROTECTED_LABEL or not labels.get(parent) is int or not neutral_positions[key].is_finite():
			return {}
		ids.append(key)
	ids.sort()
	var result: Dictionary = strands.duplicate(true)
	var grid: Dictionary = {}
	var anchors: Dictionary = {}
	var separation_before: float = 0.0
	var separation_after: float = 0.0
	for id: int in ids:
		var label: int = labels[strands.parents[id]]
		if strands.pin_fractions.has(id):
			metrics.clump_skipped_pins += 1
			continue
		if label>=PROTECTED_LABEL:
			metrics.clump_skipped_protected += 1
			continue
		var source: Dictionary = _prepare(strands.curves[id])
		if source.is_empty():
			return {}
		var root: Vector3 = neutral_positions[id]
		var cell: Vector3i = _cell(root,radius_m)
		var selected: Dictionary = _find_anchor(root,cell,label,source,grid,anchors,radius_m,metrics)
		if selected.is_empty():
			var bucket: Array = grid.get(cell,[])
			if bucket.size()<MAX_ANCHORS_PER_CELL:
				source.neutral_root = root
				source.label = label
				anchors[id] = source
				bucket.append(id)
				grid[cell] = bucket
				metrics.clump_anchors += 1
			else:
				metrics.clump_unassigned += 1
			continue
		var anchor: Dictionary = anchors[selected.id]
		var factor: float = strength*selected.weight
		# Stable flyaways are sparse, relaxed members, not extra noise or
		# displacement. They do not affect anchor selection or other fibers.
		var is_flyaway: bool = _random01(id,173) < flyaway*0.18
		if is_flyaway:
			factor *= 1.0-0.85*flyaway
		var candidate: Dictionary = _deform(source,anchor,factor,selected.distance,radius_m)
		if candidate.is_empty():
			metrics.clump_rejected += 1
			continue
		result.curves[id] = candidate.points
		metrics.clump_changed += 1
		metrics.clump_flyaways += int(is_flyaway)
		metrics.clump_max_displacement_m = maxf(metrics.clump_max_displacement_m,candidate.displacement)
		metrics.clump_max_edge_error_m = maxf(metrics.clump_max_edge_error_m,candidate.edge_error)
		metrics.clump_max_relative_length_change = maxf(metrics.clump_max_relative_length_change,candidate.length_error)
		metrics.clump_min_tip_ratio = minf(metrics.clump_min_tip_ratio,candidate.tip_ratio)
		separation_before += candidate.before
		separation_after += candidate.after
	if metrics.clump_changed>0:
		metrics.clump_mean_separation_before_m = separation_before/metrics.clump_changed
		metrics.clump_mean_separation_after_m = separation_after/metrics.clump_changed
	metrics.clump_ms = (Time.get_ticks_usec()-started)/1000.0
	result.merge(metrics,true)
	return result

static func _range(value: float, low: float, high: float) -> bool:
	return is_finite(value) and value>=low and value<=high

static func _cell(point: Vector3, radius: float) -> Vector3i:
	return Vector3i((point/radius).floor())

static func _random01(id: int, salt: int) -> float:
	var value: int = (id*1103515245+salt*12345)&0x7fffffff
	value = ((value^(value>>16))*1103515245)&0x7fffffff
	return float(value)/2147483648.0

static func _prepare(points: PackedVector3Array) -> Dictionary:
	if points.size()<4 or points.size()>MAX_POINTS or not points[0].is_finite():
		return {}
	var arc := PackedFloat64Array([0.0])
	for i: int in range(1,points.size()):
		var edge: float = points[i].distance_to(points[i-1])
		if not points[i].is_finite() or not is_finite(edge) or edge<EPS:
			return {}
		arc.append(arc[-1]+edge)
	if arc[-1]<0.001 or arc[-1]>1.000002:
		return {}
	var directions: Array[Vector3] = []
	for fraction: float in PROBES:
		var a: Vector3 = _sample(points,arc,maxf(0.0,fraction-0.08)*arc[-1])
		var b: Vector3 = _sample(points,arc,minf(1.0,fraction+0.08)*arc[-1])
		directions.append((b-a).normalized())
	return {"points":points,"arc":arc,"length":arc[-1],
		"root_direction":(points[1]-points[0]).normalized(),"directions":directions,
		"overall":(points[-1]-points[0]).normalized()}

static func _sample(points: PackedVector3Array, arc: PackedFloat64Array, distance: float) -> Vector3:
	var index: int = clampi(arc.bsearch(distance),1,arc.size()-1)
	return points[index-1].lerp(points[index],clampf((distance-arc[index-1])/(arc[index]-arc[index-1]),0.0,1.0))

## Smooth weights suppress incompatible flow, including near-root and distal
## direction disagreement. A label-compatible but opposing strand is never
## selected. Grid work is bounded by 27*8 anchor inspections per strand.
static func _find_anchor(root: Vector3, cell: Vector3i, label: int, source: Dictionary, grid: Dictionary, anchors: Dictionary, radius: float, metrics: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = 0.0
	var checks: int = 0
	for x: int in range(-1,2):
		for y: int in range(-1,2):
			for z: int in range(-1,2):
				for id: int in grid.get(cell+Vector3i(x,y,z),[]):
					checks += 1
					var anchor: Dictionary = anchors[id]
					if anchor.label!=label:
						continue
					var distance: float = root.distance_to(anchor.neutral_root)
					if distance<EPS or distance>=radius:
						continue
					var ratio: float = minf(source.length,anchor.length)/maxf(source.length,anchor.length)
					if ratio<0.72:
						continue
					var dot: float = minf(source.root_direction.dot(anchor.root_direction),source.overall.dot(anchor.overall))
					for i: int in PROBES.size():
						dot = minf(dot,source.directions[i].dot(anchor.directions[i]))
					if dot<0.35:
						continue
					var weight: float = (1.0-smoothstep(radius*0.25,radius,distance))*smoothstep(0.35,0.85,dot)*smoothstep(0.72,0.92,ratio)
					# Deterministic highest smooth influence, lower ID on ties.
					if weight>best_score or (weight==best_score and not best.is_empty() and id<best.id):
						best_score = weight
						best = {"id":id,"weight":weight,"distance":distance}
	metrics.clump_candidate_checks += checks
	metrics.clump_max_candidates = maxi(metrics.clump_max_candidates,checks)
	return best if best_score>0.015 else {}

## Length-preserving reconstruction of a smooth pointwise attraction.
## The fixed anchor is never moved, so the accepted tip-distance floor is
## meaningful for that pair. Back off deterministically if a bound fails.
static func _deform(source: Dictionary, anchor: Dictionary, factor: float, root_distance: float, radius: float) -> Dictionary:
	var points: PackedVector3Array = source.points
	var arc: PackedFloat64Array = source.arc
	var target: PackedVector3Array = anchor.points
	var target_arc: PackedFloat64Array = anchor.arc
	var limit: float = minf(MAX_DISPLACEMENT_M,minf(radius*0.45,root_distance*0.45))
	var targets := PackedVector3Array()
	var offsets := PackedVector3Array()
	targets.resize(points.size())
	offsets.resize(points.size())
	var before: float = 0.0
	for i: int in range(2,points.size()):
		var fraction: float = arc[i]/source.length
		targets[i] = _sample(target,target_arc,fraction*anchor.length)
		var direction: Vector3 = (points[i]-points[i-1]).normalized()
		if i<points.size()-1:
			direction = (points[i+1]-points[i-1]).normalized()
		var separation: Vector3 = targets[i]-points[i]
		var envelope: float = smoothstep(0.0,0.45,(arc[i]-arc[1])/(source.length-arc[1]))
		offsets[i] = (separation.slide(direction)*0.55*envelope).limit_length(limit)
		before += separation.length()
	var tip_before: float = points[-1].distance_to(target[-1])
	if tip_before<0.0001 or factor<0.001:
		return {}
	for attenuation: float in [1.0,0.5,0.25]:
		var candidate := PackedVector3Array([points[0],points[1]])
		var max_displacement: float = 0.0
		var edge_error: float = 0.0
		var total_length: float = arc[1]
		var after: float = 0.0
		var valid: bool = true
		for i: int in range(2,points.size()):
			var edge: Vector3 = points[i]-points[i-1]
			var length: float = edge.length()
			var desired: Vector3 = edge+(offsets[i]-offsets[i-1])*factor*attenuation
			if desired.length_squared()<EPS*EPS or desired.normalized().dot(edge.normalized())<0.90:
				valid = false
				break
			var next_point: Vector3 = candidate[-1]+desired.normalized()*length
			var displacement: float = next_point.distance_to(points[i])
			if displacement>limit+0.000002:
				valid = false
				break
			var actual: float = next_point.distance_to(candidate[-1])
			edge_error = maxf(edge_error,absf(actual-length))
			max_displacement = maxf(max_displacement,displacement)
			total_length += actual
			after += next_point.distance_to(targets[i])
			candidate.append(next_point)
		if not valid or edge_error>MAX_EDGE_ERROR_M or max_displacement<EPS:
			continue
		var relative_error: float = absf(total_length/source.length-1.0)
		var tip_ratio: float = candidate[-1].distance_to(target[-1])/tip_before
		if relative_error>0.03 or tip_ratio<0.55 or after>=before:
			continue
		return {"points":candidate,"displacement":max_displacement,"edge_error":edge_error,
			"length_error":relative_error,"before":before/(points.size()-2),
			"after":after/(points.size()-2),"tip_ratio":tip_ratio}
	return {}
