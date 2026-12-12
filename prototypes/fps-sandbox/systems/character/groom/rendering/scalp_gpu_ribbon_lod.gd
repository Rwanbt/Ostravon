extends RefCounted
## Experimental ribbon density/geometry LOD. It does not generate production
## cards or compensate for missing optical density with thicker fibres.
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const NEAR: int = 0
const MID: int = 1
const FAR: int = 2
const NEAR_PX: float = 220.0
const FAR_PX: float = 100.0
const HYSTERESIS: float = 0.15
const CELL_M: float = 0.012
const MAX_POINTS: int = 64
const MIN_EDGE_M: float = 0.000001
const MAX_COORD_M: float = 10.0
const MAX_LENGTH_M: float = 1.000002

## Input must be a conservative projected head diameter (including camera
## proximity/near-plane effects). Unknown/invalid size fails toward full detail.
static func choose_level(projected_diameter_px: float, previous: int = -1) -> int:
	if not is_finite(projected_diameter_px) or projected_diameter_px<0.0:
		return NEAR
	var near_threshold: float = NEAR_PX
	var far_threshold: float = FAR_PX
	if previous==NEAR:
		near_threshold *= 1.0-HYSTERESIS
	elif previous==MID or previous==FAR:
		near_threshold *= 1.0+HYSTERESIS
	if previous==FAR:
		far_threshold *= 1.0+HYSTERESIS
	elif previous==MID or previous==NEAR:
		far_threshold *= 1.0-HYSTERESIS
	if projected_diameter_px>=near_threshold:
		return NEAR
	return MID if projected_diameter_px>=far_threshold else FAR

## Conservative pixel diameter of the complete source bounds, in the camera's
## logical viewport. Unknown geometry or near-plane intersection stays near.
static func projected_diameter_px(bounds: AABB, local_to_world: Transform3D, camera: Camera3D) -> float:
	if not is_instance_valid(camera) or not camera.is_inside_tree() or not local_to_world.is_finite() or not bounds.position.is_finite() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<0.0:
		return INF
	var lo := Vector2(INF,INF)
	var hi := Vector2(-INF,-INF)
	var inverse: Transform3D = camera.get_camera_transform().affine_inverse()
	for i: int in 8:
		var corner: Vector3 = local_to_world*bounds.get_endpoint(i)
		if (inverse*corner).z>=-camera.near:
			return INF
		var pixel: Vector2 = camera.unproject_position(corner)
		if not pixel.is_finite():
			return INF
		lo = lo.min(pixel)
		hi = hi.max(pixel)
	return maxf(hi.x-lo.x,hi.y-lo.y)

## Density levels share one deterministic priority order. Mandatory pins and
## one representative per parent precede a proportional spatial interleave.
## Budgets are targets: protection can raise the actual count.
static func select(source: Dictionary, level: int) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	if level<NEAR or level>FAR or not _valid_source(source):
		return {}
	var curves: Dictionary = source.curves
	var widths: Dictionary = source.width_scales
	var pins: Dictionary = source.pin_fractions
	var parents: Dictionary = source.parents
	var ids: Array[int] = []
	ids.assign(curves.keys())
	ids.sort()
	var order: Array[int] = _spatial_order(ids,curves)
	var mandatory: Dictionary = _mandatory(order,parents,pins)
	var divisor: int = 1 if level==NEAR else (2 if level==MID else 4)
	var budget: int = ceili(float(ids.size())/divisor)
	var chosen: Dictionary = mandatory.duplicate()
	for id: int in order:
		if chosen.size()>=maxi(budget,mandatory.size()):
			break
		chosen[id] = true
	var result: Dictionary = {"curves":{},"width_scales":{},"pin_fractions":{},"parents":{},
		"ids":PackedInt32Array(),"level":level,"source_fibers":ids.size(),"fibers":chosen.size(),
		"budget":budget,"mandatory":mandatory.size(),"source_points":0,"selected_source_points":0,
		"points":0,"max_error_m":0.0,"max_relative_length_error":0.0,
		"coarsened_fibers":0,"unsafe_fibers":0,"pinned_fibers":0}
	for id: int in ids:
		var line: PackedVector3Array = curves[id]
		result.source_points += line.size()
		if not chosen.has(id):
			continue
		var pinned: bool = not pins.get(id,[]).is_empty()
		var reduced: Dictionary = _reduce(line,level,pinned)
		_store(result,id,reduced,line.size(),parents[id],widths,pins,pinned)
	result.density = float(result.fibers)/result.source_fibers
	result.select_ms = (Time.get_ticks_usec()-started)/1000.0
	return result

static func _valid_source(source: Dictionary) -> bool:
	for key: String in ["curves","parents","width_scales","pin_fractions"]:
		if not source.get(key) is Dictionary:
			return false
	var curves: Dictionary = source.curves
	if curves.is_empty() or curves.size()>Limits.MAX_ROOTS or source.parents.size()!=curves.size() or source.width_scales.size()>curves.size() or source.pin_fractions.size()>curves.size():
		return false
	for id: Variant in curves:
		if not id is int or id<0 or id>=Limits.MAX_ROOTS or not curves[id] is PackedVector3Array or not _valid_line(curves[id]):
			return false
		var parent: Variant = source.parents.get(id)
		if not parent is int or parent<0 or parent>=768:
			return false
	for id: Variant in source.width_scales:
		if not curves.has(id) or not _range(source.width_scales[id],0.25,1.0):
			return false
	for id: Variant in source.pin_fractions:
		if not curves.has(id) or not source.pin_fractions[id] is Array or source.pin_fractions[id].size()>8:
			return false
		for pin: Variant in source.pin_fractions[id]:
			if not _range(pin,0.0,1.0):
				return false
	return true

static func _valid_line(line: PackedVector3Array) -> bool:
	if line.size()<2 or line.size()>MAX_POINTS:
		return false
	var length: float = 0.0
	for i: int in line.size():
		var point: Vector3 = line[i]
		if not point.is_finite() or point.abs()[point.abs().max_axis_index()]>MAX_COORD_M:
			return false
		if i>0:
			var edge: float = point.distance_to(line[i-1])
			if edge<MIN_EDGE_M:
				return false
			length += edge
	return length<=MAX_LENGTH_M

static func _range(value: Variant, lo: float, hi: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=lo and value<=hi

## Quantize root position, then interleave each cell by normalized rank.
## A dense cell contributes proportionally more than an isolated one, while
## each prefix still spreads over the full head. A seeded ID hash breaks ties
## within cells; input insertion order cannot affect the result.
static func _spatial_order(ids: Array[int], curves: Dictionary) -> Array[int]:
	var cells: Dictionary = {}
	for id: int in ids:
		var root: Vector3 = curves[id][0]
		var cell := Vector3i((root/CELL_M).floor())
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(id)
	var ranked: Array[Vector3i] = []
	for cell: Vector3i in cells:
		var members: Array = cells[cell]
		members.sort_custom(func(a: int,b: int) -> bool: return _hash(a)<_hash(b) or (_hash(a)==_hash(b) and a<b))
		for i: int in members.size():
			# Fixed-point quantile (1e-8 resolution) avoids float tie ambiguity.
			var rank: int = floori((float(i)+0.5)*100000000.0/members.size())
			var id: int = members[i]
			ranked.append(Vector3i(rank,_hash(id),id))
	ranked.sort_custom(func(a: Vector3i,b: Vector3i) -> bool:
		if a.x!=b.x:
			return a.x<b.x
		if a.y!=b.y:
			return a.y<b.y
		return a.z<b.z)
	var result: Array[int] = []
	for item: Vector3i in ranked:
		result.append(item.z)
	return result

static func _hash(id: int) -> int:
	var value: int = (id*1103515245+12345)&0x7fffffff
	return ((value^(value>>16))*1103515245)&0x7fffffff

static func _mandatory(order: Array[int], parents: Dictionary, pins: Dictionary) -> Dictionary:
	var chosen: Dictionary = {}
	var represented: Dictionary = {}
	for id: int in order:
		if not pins.get(id,[]).is_empty():
			chosen[id] = true
			represented[parents[id]] = true
	for id: int in order:
		var parent: int = parents[id]
		if not represented.has(parent):
			chosen[id] = true
			represented[parent] = true
	return chosen

static func _store(result: Dictionary, id: int, reduced: Dictionary, original_count: int, parent: int, widths: Dictionary, pins: Dictionary, pinned: bool) -> void:
	result.ids.append(id)
	result.curves[id] = reduced.line
	result.parents[id] = parent
	if widths.has(id):
		result.width_scales[id] = widths[id]
	if pins.has(id):
		result.pin_fractions[id] = pins[id].duplicate()
	result.selected_source_points += original_count
	result.points += reduced.line.size()
	result.max_error_m = maxf(result.max_error_m,reduced.error)
	result.max_relative_length_error = maxf(result.max_relative_length_error,reduced.length_error)
	result.coarsened_fibers += int(reduced.line.size()<original_count)
	result.unsafe_fibers += int(reduced.unsafe)
	result.pinned_fibers += int(pinned)

## Retain exact source knots, including endpoint tangents. The bounded target
## is advisory: sharp turns, chord error and lost arc length can require every
## original knot. Pinned curves never enter the simplifier.
static func _reduce(line: PackedVector3Array, level: int, pinned: bool) -> Dictionary:
	var unchanged: Dictionary = {"line":line,"error":0.0,"length_error":0.0,"unsafe":false}
	var cap: int = MAX_POINTS if level==NEAR else (24 if level==MID else 12)
	if pinned or line.size()<=cap:
		return unchanged
	var tolerance: float = 0.00035 if level==MID else 0.0007
	var max_length_error: float = 0.01 if level==MID else 0.02
	var knots: Array[int] = [0,1]
	for i: int in range(2,line.size()-2):
		if (line[i]-line[i-1]).normalized().dot((line[i+1]-line[i]).normalized())<0.5:
			knots.append(i)
	knots.append(line.size()-2)
	knots.append(line.size()-1)
	var keep: Dictionary = {}
	for index: int in knots:
		keep[index] = true
	for i: int in range(1,knots.size()):
		_split(line,knots[i-1],knots[i],tolerance,keep)
	var indices: Array = keep.keys()
	indices.sort()
	var candidate := PackedVector3Array()
	var max_error: float = 0.0
	for index: int in indices:
		candidate.append(line[index])
	for i: int in range(1,indices.size()):
		max_error = maxf(max_error,_farthest(line,indices[i-1],indices[i]).error)
	var original_length: float = _length(line)
	var length_error: float = maxf(0.0,1.0-_length(candidate)/original_length)
	if candidate.size()>cap or length_error>max_length_error or max_error>tolerance or not _valid_line(candidate):
		unchanged.unsafe = true
		return unchanged
	return {"line":candidate,"error":max_error,"length_error":length_error,"unsafe":false}

static func _split(line: PackedVector3Array, first: int, last: int, tolerance: float, keep: Dictionary) -> void:
	if last-first<=1:
		return
	var split: Dictionary = _farthest(line,first,last)
	if split.error<=tolerance:
		return
	var index: int = split.index
	keep[index] = true
	_split(line,first,index,tolerance,keep)
	_split(line,index,last,tolerance,keep)

static func _farthest(line: PackedVector3Array, first: int, last: int) -> Dictionary:
	var maximum: float = 0.0
	var selected: int = first
	var edge: Vector3 = line[last]-line[first]
	var squared: float = edge.length_squared()
	for i: int in range(first+1,last):
		var offset: Vector3 = line[i]-line[first]
		var t: float = clampf(offset.dot(edge)/squared,0.0,1.0) if squared>0.0 else 0.0
		var error: float = (offset-edge*t).length()
		if error>maximum:
			maximum = error
			selected = i
	return {"error":maximum,"index":selected}

static func _length(line: PackedVector3Array) -> float:
	var result: float = 0.0
	for i: int in range(1,line.size()):
		result += line[i].distance_to(line[i-1])
	return result
