extends RefCounted
## Experimental spatial interpolation from at most twelve simulated guides.
## Source knots stay in initial body-local coordinates. Move the ribbon node by
## rigid_transform(); the shader adds the residual in initial body-local meters.
## This does not solve collisions, stretch constraints or accessory attachments
## for the rendered children. Only the small guide delta texture changes per frame.
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const MAP_WIDTH: int = 1024
const SAMPLES: int = 32
const MAX_GUIDES: int = 12
const MAX_POINTS: int = 64
const MAX_DELTA_M: float = 0.35
const MAX_COORD_M: float = 10.0
const MAX_LENGTH_M: float = 1.000002
const MIN_EDGE_M: float = 0.000001
const RAMP_FRACTION: float = 0.12

var _map_texture: ImageTexture
var _delta_texture: ImageTexture
var _map_image: Image
var _delta_image: Image
var _rest_head: Transform3D = Transform3D.IDENTITY
var _current_head: Transform3D = Transform3D.IDENTITY
var _guide_ids: Array[int] = []
var _rest_guides: Dictionary = {}
var _guide_arcs: Dictionary = {}
var _metrics: Dictionary = {}

## Two texels per source ID (linear index 2*id): row indices XYZ, first
## edge arc W; normalized weights XYZ, ramp end W. Delta texels: column
## = normalized rest arc * 31, row = guide row, XYZ = initial-body residual.
## Failed prepare/update preserves the last published valid state.
static func _valid_head(head: Transform3D) -> bool:
	if not head.is_finite() or head.origin.abs()[head.origin.abs().max_axis_index()]>MAX_COORD_M:
		return false
	var basis: Basis = head.basis
	return absf(basis.determinant()-1.0)<0.0001 and basis.is_equal_approx(basis.orthonormalized())

func prepare(source: Dictionary, rest_guides: Dictionary, rest_head: Transform3D, pins: Dictionary = {}) -> bool:
	var start: int = Time.get_ticks_usec()
	if not _valid_head(rest_head) or source.is_empty() or source.size()>Limits.MAX_ROOTS or rest_guides.is_empty() or rest_guides.size()>MAX_GUIDES or not pins.is_empty():
		return false
	var guides: Dictionary = _prepare_guides(rest_guides)
	if guides.is_empty():
		return false
	var mapping: Dictionary = _build_map(source,guides.roots)
	if mapping.is_empty():
		return false
	var delta := Image.create_empty(SAMPLES,guides.ids.size(),false,Image.FORMAT_RGBAF)
	delta.fill(Color(0,0,0,0))
	var map_texture: ImageTexture = ImageTexture.create_from_image(mapping.image)
	var delta_texture: ImageTexture = ImageTexture.create_from_image(delta)
	if map_texture==null or delta_texture==null:
		return false
	_map_texture = map_texture
	_delta_texture = delta_texture
	_map_image = mapping.image
	_delta_image = delta
	_rest_head = rest_head
	_current_head = rest_head
	_guide_ids.assign(guides.ids)
	_rest_guides = guides.curves
	_guide_arcs = guides.arcs
	_metrics = {"source_strands":source.size(),"guide_count":_guide_ids.size(),"guide_ids":_guide_ids.duplicate(),
		"map_size":Vector2i(_map_image.get_width(),_map_image.get_height()),"map_bytes":_map_image.get_data_size(),
		"delta_bytes":SAMPLES*_guide_ids.size()*16,"samples_per_guide":SAMPLES,
		"max_nearest_root_distance_m":mapping.max_nearest_root_distance_m,
		"fully_anchored_sources":mapping.fully_anchored_sources,"max_residual_bound_m":MAX_DELTA_M,
		"max_residual_m":0.0,"max_guide_anchor_residual_m":0.0,"prepare_ms":(Time.get_ticks_usec()-start)/1000.0,
		"update_ms":0.0,"update_count":0}
	return true

func update(current_guides: Dictionary, current_head: Transform3D) -> bool:
	if _map_texture==null or not _valid_head(current_head) or current_guides.size()!=_guide_ids.size():
		return false
	var start: int = Time.get_ticks_usec()
	var result: Dictionary = _build_delta(current_guides,current_head)
	if result.is_empty():
		return false
	_delta_texture.update(result.image)
	_delta_image = result.image
	_current_head = current_head
	_metrics.max_residual_m = result.max_residual_m
	_metrics.max_guide_anchor_residual_m = result.max_guide_anchor_residual_m
	_metrics.update_ms = (Time.get_ticks_usec()-start)/1000.0
	_metrics.update_count += 1
	return true

func uniforms() -> Dictionary:
	return {"guide_motion_enabled":_map_texture!=null,"guide_motion_map":_map_texture,"guide_motion_delta":_delta_texture}

func rigid_transform() -> Transform3D:
	return _current_head*_rest_head.inverse()

func metrics() -> Dictionary:
	return _metrics.duplicate(true)

static func _prepare_guides(input: Dictionary) -> Dictionary:
	var ids: Array[int] = []
	var curves: Dictionary = {}
	var arcs: Dictionary = {}
	for id: Variant in input:
		if not id is int or id<0 or id>=Limits.MAX_ROOTS or not input[id] is PackedVector3Array:
			return {}
		var points: PackedVector3Array = input[id]
		var arc: PackedFloat64Array = _arc(points)
		if arc.is_empty():
			return {}
		ids.append(id)
		curves[id] = points.duplicate()
		arcs[id] = arc
	ids.sort()
	var roots := PackedVector3Array()
	for id: int in ids:
		roots.append(curves[id][0])
	return {"ids":ids,"curves":curves,"arcs":arcs,"roots":roots}

static func _curve_stats(points: PackedVector3Array) -> Vector2:
	if points.size()<2 or points.size()>MAX_POINTS:
		return Vector2.ZERO
	var length: float = 0.0
	var first_edge: float = 0.0
	for index: int in points.size():
		var point: Vector3 = points[index]
		if not point.is_finite() or point.abs()[point.abs().max_axis_index()]>MAX_COORD_M:
			return Vector2.ZERO
		if index>0:
			var edge: float = point.distance_to(points[index-1])
			if edge<MIN_EDGE_M or not is_finite(edge):
				return Vector2.ZERO
			if index==1:
				first_edge = edge
			length += edge
	if length>MAX_LENGTH_M:
		return Vector2.ZERO
	return Vector2(first_edge,length)

static func _arc(points: PackedVector3Array) -> PackedFloat64Array:
	if _curve_stats(points).y<=0.0:
		return PackedFloat64Array()
	var arc := PackedFloat64Array([0.0])
	for index: int in range(1,points.size()):
		arc.append(arc[-1]+points[index].distance_to(points[index-1]))
	return arc

static func _build_map(source: Dictionary, roots: PackedVector3Array) -> Dictionary:
	var max_id: int = -1
	for id: Variant in source:
		if not id is int or id<0 or id>=Limits.MAX_ROOTS or not source[id] is PackedVector3Array:
			return {}
		max_id = maxi(max_id,id)
	var height: int = ceili(float((max_id+1)*2)/MAP_WIDTH)
	var data := PackedFloat32Array()
	if data.resize(MAP_WIDTH*height*4)!=OK:
		return {}
	var max_distance: float = 0.0
	var anchored: int = 0
	for id: int in source:
		var points: PackedVector3Array = source[id]
		var stats: Vector2 = _curve_stats(points)
		if stats.y<=0.0:
			return {}
		var influence: Dictionary = _nearest(points[0],roots)
		var offset: int = id*8
		var first: float = clampf(stats.x/stats.y,0.0,1.0)
		var end: float = minf(first+RAMP_FRACTION,1.0)
		for index: int in 3:
			data[offset+index] = influence.rows[index]
			data[offset+4+index] = influence.weights[index]
		data[offset+3] = first
		data[offset+7] = end
		max_distance = maxf(max_distance,influence.distance_m)
		anchored += int(first>=1.0)
	var image: Image = Image.create_from_data(MAP_WIDTH,height,false,Image.FORMAT_RGBAF,data.to_byte_array())
	if image==null or image.is_empty():
		return {}
	return {"image":image,"max_nearest_root_distance_m":max_distance,"fully_anchored_sources":anchored}

## Sorted guide rows break equal-distance ties deterministically. Exact
## coincidence selects a single row; all other weights are inverse-square.
static func _nearest(root: Vector3, roots: PackedVector3Array) -> Dictionary:
	var rows := Vector3i.ZERO
	var distances := Vector3(INF,INF,INF)
	for row: int in roots.size():
		var distance: float = root.distance_squared_to(roots[row])
		for rank: int in 3:
			if distance<distances[rank]:
				for shift: int in range(2,rank,-1):
					rows[shift] = rows[shift-1]
					distances[shift] = distances[shift-1]
				rows[rank] = row
				distances[rank] = distance
				break
	var weights := Vector3.ZERO
	if distances.x<=1e-12:
		weights.x = 1.0
	else:
		for rank: int in mini(roots.size(),3):
			weights[rank] = 1.0/distances[rank]
		weights /= weights.x+weights.y+weights.z
	return {"rows":rows,"weights":weights,"distance_m":sqrt(distances.x)}

func _build_delta(current: Dictionary, head: Transform3D) -> Dictionary:
	var image := Image.create_empty(SAMPLES,_guide_ids.size(),false,Image.FORMAT_RGBAF)
	# Relative inverse pose maps current body coordinates back to initial
	# body coordinates. This is equivalent to subtracting in rigid head-local
	# space and rotating the residual by the initial head basis.
	var current_to_initial: Transform3D = _rest_head*head.inverse()
	var max_delta: float = 0.0
	var max_anchor: float = 0.0
	for row: int in _guide_ids.size():
		var id: int = _guide_ids[row]
		var points: Variant = current.get(id)
		var rest: PackedVector3Array = _rest_guides[id]
		if not points is PackedVector3Array or points.size()!=rest.size() or _curve_stats(points).y<=0.0:
			return {}
		var deltas := PackedVector3Array()
		for index: int in rest.size():
			var delta: Vector3 = current_to_initial*points[index]-rest[index]
			var length: float = delta.length()
			if not delta.is_finite() or length>MAX_DELTA_M:
				return {}
			if index<2:
				max_anchor = maxf(max_anchor,length)
				delta = Vector3.ZERO
			deltas.append(delta)
			max_delta = maxf(max_delta,delta.length())
		_sample_row(image,row,_guide_arcs[id],deltas)
	return {"image":image,"max_residual_m":max_delta,"max_guide_anchor_residual_m":max_anchor}

## Sample against rest arc, using corresponding simulated knots. Resampling
## current arc independently would turn stretch into apparent tangential drift.
static func _sample_row(image: Image,row: int,arc: PackedFloat64Array,deltas: PackedVector3Array) -> void:
	var segment: int = 1
	for column: int in SAMPLES:
		var distance: float = arc[-1]*float(column)/float(SAMPLES-1)
		while segment<arc.size()-1 and arc[segment]<distance:
			segment += 1
		var fraction: float = clampf((distance-arc[segment-1])/(arc[segment]-arc[segment-1]),0.0,1.0)
		var delta: Vector3 = deltas[segment-1].lerp(deltas[segment],fraction)
		image.set_pixel(column,row,Color(delta.x,delta.y,delta.z,0.0))
