extends RefCounted
## Interior ribbons are a render-only replacement for a conservative subset
## of real expanded fibres. IDs outside consumed_ids retain their tube mesh.
const Frames = preload("res://systems/character/groom/curves/curve_frames.gd")
const Cards = preload("res://systems/character/groom/rendering/scalp_hair_cards.gd")
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const SHADER = preload("res://systems/character/groom/rendering/scalp_core.gdshader")
const PROTECTED_LABEL: int = 768
const MIN_GROUP: int = 8
const MAX_PER_CARD: int = 128
const MIN_WIDTH_SCALE: float = 0.70
const TILE_W: int = 32
const TILE_H: int = 48
const GUTTER: int = 2
const CELL_W: int = TILE_W+GUTTER*2
const CELL_H: int = TILE_H+GUTTER*2
const COLS: int = 16
const EPS: float = 0.000001
const MAX_ALPHA: float = 0.86
const ADAPTIVE_CARD_CAP: int = 1536
const ADAPTIVE_MAX_DEPTH: int = 2
const ADAPTIVE_MIN_CHILD: int = 4
const ADAPTIVE_MIN_SPREAD_M: float = 0.0005

## normals are posed body-local independent-root normals; labels are indexed
## by canonical parent. Pinned parents are retained in their entirety.
static func build(strands: Dictionary, normals: PackedVector3Array, labels: Dictionary, radius: float, options: Dictionary = {}) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var config: Dictionary = _config(radius,options)
	if config.is_empty():
		return {}
	var input: Dictionary = _validate(strands,normals,labels)
	if input.is_empty():
		return {}
	var cards: Array[Dictionary] = []
	var consumed := PackedInt32Array()
	var metrics: Dictionary = {"card_count":0,"vertices":0,"triangles":0,"consumed":0,"retained":strands.curves.size(),"rejected":0,"protected_parents":input.protected.size(),"max_width_m":0.0,"max_depth_m":0.0,"mean_alpha":0.0,"covered_texels":0}
	var rejected_groups: Array[Array] = []
	var parents: Array = input.groups.keys()
	parents.sort()
	for parent: int in parents:
		var ids: Array = input.groups[parent]
		if input.protected.has(parent) or ids.size()<MIN_GROUP:
			continue
		if (cards.size()+1)*config.samples*2>config.budget:
			break
		var selected: Array = _interior(ids,strands)
		if selected.size()<MIN_GROUP/2:
			continue
		var layers: Array = _depth_layers(selected,strands,normals) if config.coverage else [selected]
		for layer: int in layers.size():
			var group: Array = layers[layer]
			if (cards.size()+1)*config.samples*2>config.budget:
				break
			if config.coverage:
				for id: int in group:
					config.layers[id] = layer
			var card: Dictionary = _fit(group,strands,normals,config)
			if card.is_empty():
				metrics.rejected += 1
				if config.adaptive and group.size()>=2*ADAPTIVE_MIN_CHILD:
					rejected_groups.append(group)
				continue
			cards.append(card)
			for id: int in group:
				consumed.append(id)
			metrics.max_width_m = maxf(metrics.max_width_m,card.max_width)
			metrics.max_depth_m = maxf(metrics.max_depth_m,card.depth)
	if config.adaptive:
		_rescue(rejected_groups,strands,normals,config,cards,consumed,metrics)
	if config.coverage:
		metrics.merge({"coverage_rejected_fits":config.coverage_rejected,"inner_cards":0,"inner_sources":0,"middle_cards":0,"middle_sources":0})
		for card: Dictionary in cards:
			var prefix: String = "inner_" if config.layers[card.ids[0]]==0 else "middle_"
			metrics[prefix+"cards"] += 1
			metrics[prefix+"sources"] += card.ids.size()
	consumed.sort()
	metrics.card_count = cards.size()
	metrics.consumed = consumed.size()
	metrics.retained = strands.curves.size()-consumed.size()
	var mesh: ArrayMesh = null
	if not cards.is_empty():
		mesh = _assemble(cards,config,metrics)
		if mesh==null:
			return {}
	metrics["build_ms"] = (Time.get_ticks_usec()-started)/1000.0
	return {"mesh":mesh,"consumed_ids":consumed,"metrics":metrics}

static func _range(value: Variant, lower: float, upper: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value>=lower and value<=upper

static func _config(radius: float, options: Dictionary) -> Dictionary:
	for key: Variant in options:
		if key not in ["max_samples","max_vertices","visual_scale","max_width_m","max_depth_m","correction","adaptive","coverage"]:
			return {}
	var samples: Variant = options.get("max_samples",12)
	var budget: Variant = options.get("max_vertices",36864)
	var scale: Variant = options.get("visual_scale",1.0)
	var width: Variant = options.get("max_width_m",0.012)
	var depth: Variant = options.get("max_depth_m",0.004)
	var correction: Variant = options.get("correction",2.0)
	var adaptive: Variant = options.get("adaptive",false)
	var coverage: Variant = options.get("coverage",false)
	if not adaptive is bool or not coverage is bool or (coverage and not adaptive):
		return {}
	if not samples is int or samples<4 or samples>24 or not budget is int or budget<0 or budget>Limits.MASTER_VERTICES:
		return {}
	if not _range(radius,0.00001,0.00015) or not _range(scale,1.0,4.0) or not _range(width,0.001,0.012) or not _range(depth,0.0005,0.004) or not _range(correction,1.0,3.0):
		return {}
	return {"samples":samples,"budget":budget,"radius":radius*float(scale),"max_width":float(width),"max_depth":float(depth),"correction":float(correction),"adaptive":adaptive,"coverage":coverage,"layers":{},"coverage_rejected":0}

static func _validate(strands: Dictionary, normals: PackedVector3Array, labels: Dictionary) -> Dictionary:
	for key: String in ["curves","parents","width_scales","pin_fractions"]:
		if not strands.get(key) is Dictionary:
			return {}
	var curves: Dictionary = strands.curves
	var parents: Dictionary = strands.parents
	var widths: Dictionary = strands.width_scales
	var pins: Dictionary = strands.pin_fractions
	if curves.size()>Limits.MAX_ROOTS or normals.size()>Limits.MAX_ROOTS or parents.size()!=curves.size() or labels.size()>PROTECTED_LABEL:
		return {}
	var protected: Dictionary = {}
	for parent: Variant in labels:
		if not parent is int or parent<0 or parent>=PROTECTED_LABEL or not labels[parent] is int:
			return {}
		if labels[parent]>=PROTECTED_LABEL:
			protected[parent] = true
	for id: Variant in widths:
		if not curves.has(id) or not _range(widths[id],0.25,1.0):
			return {}
	var ids: Array = curves.keys()
	for id: Variant in ids:
		if not id is int or id<0 or id>=normals.size() or not curves[id] is PackedVector3Array:
			return {}
		var parent: Variant = parents.get(id)
		if not parent is int or parent<0 or parent>=PROTECTED_LABEL:
			return {}
		if not normals[id].is_finite() or absf(normals[id].length_squared()-1.0)>0.001 or not _valid_curve(curves[id]):
			return {}
	for id: Variant in pins:
		if not curves.has(id) or not pins[id] is Array:
			return {}
		for fraction: Variant in pins[id]:
			if not _range(fraction,0.0,1.0):
				return {}
		if not pins[id].is_empty():
			protected[parents[id]] = true
	ids.sort()
	var groups: Dictionary = {}
	for id: int in ids:
		var parent: int = parents[id]
		if not groups.has(parent):
			groups[parent] = []
		groups[parent].append(id)
	return {"groups":groups,"protected":protected}

static func _valid_curve(points: PackedVector3Array) -> bool:
	if points.size()<4 or points.size()>64 or not points[0].is_finite() or points[0].length()>10.0:
		return false
	var length: float = 0.0
	for i: int in range(1,points.size()):
		var edge: float = points[i].distance_to(points[i-1])
		if not points[i].is_finite() or points[i].length()>10.0 or not is_finite(edge) or edge<EPS:
			return false
		length += edge
	return length>=0.001 and length<=2.0

## Keep the outer half by a deterministic root/mid/tip distance score.
## Thin hairline fibres are always retained; outlying mid/tip flyaways rank
## outside the core even when their roots lie near the centre.
static func _interior(ids: Array, strands: Dictionary) -> Array:
	var root := Vector3.ZERO
	var middle := Vector3.ZERO
	var tip := Vector3.ZERO
	for id: int in ids:
		var line: PackedVector3Array = strands.curves[id]
		root += line[0]
		middle += line[line.size()/2]
		tip += line[-1]
	root /= float(ids.size())
	middle /= float(ids.size())
	tip /= float(ids.size())
	var ranked: Array = []
	for id: int in ids:
		var width: float = float(strands.width_scales.get(id,1.0))
		if width<MIN_WIDTH_SCALE:
			continue
		var line: PackedVector3Array = strands.curves[id]
		var score: float = line[0].distance_to(root)+0.5*line[line.size()/2].distance_to(middle)+0.5*line[-1].distance_to(tip)
		ranked.append({"id":id,"score":score})
	ranked.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.score<b.score or (a.score==b.score and a.id<b.id))
	var result: Array = []
	# Never replace more than floor(N/2) or the fixed per-card budget.
	for i: int in mini(ranked.size(),mini(ids.size()/2,MAX_PER_CARD)):
		result.append(ranked[i].id)
	result.sort()
	return result

## Relative outward depth within the original conservative interior subset.
## This is a local anatomical ordering heuristic, not a collision-free shell.
## The outer half of each parent is still excluded from ribbon conversion.
static func _depth_layers(ids: Array, strands: Dictionary, normals: PackedVector3Array) -> Array:
	if ids.size()<2*ADAPTIVE_MIN_CHILD:
		return [ids]
	var normal := Vector3.ZERO
	for id: int in ids:
		normal += normals[id]
	normal = normal.normalized()
	var ranked: Array = []
	for id: int in ids:
		var line: PackedVector3Array = strands.curves[id]
		ranked.append({"id":id,"depth":(line[line.size()/2]+line[-1]).dot(normal)*0.5})
	ranked.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.depth<b.depth or (a.depth==b.depth and a.id<b.id))
	var middle: int = ranked.size()/2
	# Coincident depth is not a meaningful physical partition.
	if absf(ranked[middle].depth-ranked[middle-1].depth)<EPS:
		return [ids]
	var lower: Array = []
	var upper: Array = []
	for i: int in ranked.size():
		if i<middle:
			lower.append(ranked[i].id)
		else:
			upper.append(ranked[i].id)
	lower.sort()
	upper.sort()
	return [lower,upper]

## Fit the original accepted cards first. Rescue cannot evict them even
## when the vertex or atlas budget is exhausted. Only the original interior
## candidate IDs can be subdivided; rejected leaves remain individual hairs.
static func _rescue(groups: Array[Array], strands: Dictionary, normals: PackedVector3Array, config: Dictionary, cards: Array[Dictionary], consumed: PackedInt32Array, metrics: Dictionary) -> void:
	var cap: int = mini(ADAPTIVE_CARD_CAP,config.budget/(config.samples*2))
	metrics.merge({"rescued_parents":0,"rescued_consumed":0,"rescued_cards":0,"split_attempts":0,"adaptive_fit_attempts":0,"max_split_depth":0,"atlas_card_cap":cap})
	var rescued: Dictionary = {}
	if config.coverage:
		metrics["rescued_groups"] = 0
	for ids: Array in groups:
		if cards.size()>=cap:
			break
		var features: Dictionary = {}
		for id: int in ids:
			var line: PackedVector3Array = Cards._resample(strands.curves[id],5)
			if line.size()!=5:
				features.clear()
				break
			features[id] = PackedVector3Array([line[0],line[2],line[4]])
		if features.is_empty():
			continue
		var children: Array[Dictionary] = _split_rejected(ids,features,strands,normals,config,metrics,0,cap-cards.size())
		if children.is_empty():
			continue
		if config.coverage:
			metrics.rescued_groups += 1
			var parent: int = strands.parents[ids[0]]
			if not rescued.has(parent):
				rescued[parent] = true
				metrics.rescued_parents += 1
		else:
			metrics.rescued_parents += 1
		for card: Dictionary in children:
			cards.append(card)
			metrics.rescued_cards += 1
			metrics.rescued_consumed += card.ids.size()
			for id: int in card.ids:
				consumed.append(id)
			metrics.max_width_m = maxf(metrics.max_width_m,card.max_width)
			metrics.max_depth_m = maxf(metrics.max_depth_m,card.depth)

static func _split_rejected(ids: Array, features: Dictionary, strands: Dictionary, normals: PackedVector3Array, config: Dictionary, metrics: Dictionary, depth: int, slots: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if depth>=ADAPTIVE_MAX_DEPTH or ids.size()<2*ADAPTIVE_MIN_CHILD or slots<=0:
		return result
	metrics.split_attempts += 1
	var groups: Array[Array] = _shape_partition(ids,features)
	for child: Array in groups:
		if result.size()>=slots:
			break
		metrics.adaptive_fit_attempts += 1
		metrics.max_split_depth = maxi(metrics.max_split_depth,depth+1)
		var card: Dictionary = _fit(child,strands,normals,config)
		if not card.is_empty():
			result.append(card)
		else:
			result.append_array(_split_rejected(child,features,strands,normals,config,metrics,depth+1,slots-result.size()))
	return result

## Two farthest-point sweeps approximate a principal direction in the
## nine-dimensional root/mid/tip space, in metres. A balanced median
## split bounds work and avoids tiny leaves; IDs break exact ties only.
static func _shape_partition(ids: Array, features: Dictionary) -> Array[Array]:
	var first: int = _farthest(ids,features,ids[0])
	var last: int = _farthest(ids,features,first)
	var origin: PackedVector3Array = features[first]
	var end: PackedVector3Array = features[last]
	var axis := PackedVector3Array()
	var length_squared: float = 0.0
	for i: int in 3:
		axis.append(end[i]-origin[i])
		length_squared += axis[i].length_squared()
	if length_squared<3.0*ADAPTIVE_MIN_SPREAD_M*ADAPTIVE_MIN_SPREAD_M:
		return []
	var projected: Array[Dictionary] = []
	for id: int in ids:
		var points: PackedVector3Array = features[id]
		var projection: float = 0.0
		for i: int in 3:
			projection += (points[i]-origin[i]).dot(axis[i])
		projected.append({"id":id,"position":projection})
	projected.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.position<b.position or (a.position==b.position and a.id<b.id))
	var mid: int = projected.size()/2
	if projected[mid-1].position==projected[mid].position:
		# Do not separate coincident feature vectors by arbitrary ID.
		return []
	var left: Array = []
	var right: Array = []
	for i: int in projected.size():
		if i<mid:
			left.append(projected[i].id)
		else:
			right.append(projected[i].id)
	left.sort()
	right.sort()
	return [left,right]

static func _farthest(ids: Array, features: Dictionary, origin_id: int) -> int:
	var origin: PackedVector3Array = features[origin_id]
	var best: int = origin_id
	var maximum: float = -1.0
	for id: int in ids:
		var points: PackedVector3Array = features[id]
		var distance: float = 0.0
		for i: int in 3:
			distance += points[i].distance_squared_to(origin[i])
		if distance>maximum:
			best = id
			maximum = distance
	return best

static func _fit(ids: Array, strands: Dictionary, normals: PackedVector3Array, config: Dictionary) -> Dictionary:
	var samples: int = config.samples
	var lines: Array[PackedVector3Array] = []
	var centers := PackedVector3Array()
	centers.resize(samples)
	var root_normal := Vector3.ZERO
	var radii := PackedFloat32Array()
	for id: int in ids:
		var line: PackedVector3Array = Cards._resample(strands.curves[id],samples)
		if line.size()!=samples:
			return {}
		lines.append(line)
		root_normal += normals[id]
		radii.append(config.radius*float(strands.width_scales.get(id,1.0)))
		for row: int in samples:
			centers[row] += line[row]/float(ids.size())
	root_normal = root_normal.normalized()
	var axis: Vector3 = (centers[1]-centers[0]).normalized()
	if root_normal.length_squared()<0.99 or axis.length_squared()<0.99:
		return {}
	for id: int in ids:
		if normals[id].dot(root_normal)<0.80:
			return {}
	var side: Vector3 = root_normal.cross(axis)
	if side.length_squared()<0.04:
		side = _spread_axis(lines,centers[0],axis)
	if side.length_squared()<EPS:
		return {}
	var frames: Array[Basis] = Frames.transport(centers,side)
	if frames.size()!=samples:
		return {}
	var fit: Dictionary = _bounds(lines,centers,frames,radii,config)
	if fit.is_empty():
		return {}
	if config.coverage and not _projection_ok(centers,frames,fit.half_widths,radii,config):
		config.coverage_rejected += 1
		return {}
	fit.merge({"ids":ids,"lines":lines,"centers":centers,"frames":frames,"radii":radii})
	return fit

## Optimistic local screen-area proxy, not a rigorous bound on rendered coverage.
## The body-local front, side and top view axes are evaluated independently.
## Reject a fit when its optimistic alpha-weighted projected width
## cannot reach the required fraction of the summed source diameters.
static func _projection_ok(centers: PackedVector3Array, frames: Array[Basis], widths: PackedFloat32Array, radii: PackedFloat32Array, config: Dictionary) -> bool:
	var diameter: float = 0.0
	for radius: float in radii:
		diameter += radius*2.0
	for view: Vector3 in [Vector3.BACK,Vector3.RIGHT,Vector3.UP]:
		var source_area: float = 0.0
		var upper_area: float = 0.0
		for row: int in range(1,centers.size()):
			var f: float = (float(row)-0.5)/(centers.size()-1)
			var thickness: float = _physical_taper(f)
			var segment: float = centers[row].distance_to(centers[row-1])
			var frame: Basis = frames[row]
			var tangent_projection: float = sqrt(maxf(0.0,1.0-pow(frame.y.dot(view),2.0)))
			var normal_projection: float = absf(frame.z.dot(view))
			source_area += diameter*thickness*segment*tangent_projection
			var area_width: float = minf(widths[row]*2.0,diameter*thickness*config.correction)
			upper_area += MAX_ALPHA*area_width*segment*normal_projection
		var limit: float = 0.50 if view==Vector3.BACK else 0.25
		if source_area>diameter*0.001 and upper_area<source_area*limit:
			return false
	return true

static func _physical_taper(fraction: float) -> float:
	return lerpf(0.8,1.0,smoothstep(0.0,0.08,fraction))*lerpf(1.0,0.12,smoothstep(0.7,1.0,fraction))

static func _spread_axis(lines: Array[PackedVector3Array], center: Vector3, axis: Vector3) -> Vector3:
	var side := Vector3.ZERO
	for line: PackedVector3Array in lines:
		var delta: Vector3 = line[0]-center
		delta -= axis*axis.dot(delta)
		if delta.length_squared()>side.length_squared():
			side = delta
	return side.normalized()

## Bounds are measured on every resampled row, including tangent agreement
## and longitudinal error. Reject large lateral order inversions; a narrow
## projected overlap is acceptable at fibre scale, a crossing hull is not.
static func _bounds(lines: Array[PackedVector3Array], centers: PackedVector3Array, frames: Array[Basis], radii: PackedFloat32Array, config: Dictionary) -> Dictionary:
	var half_widths := PackedFloat32Array()
	var depth: float = 0.0
	var max_width: float = 0.0
	var order: Array[int] = []
	for i: int in lines.size():
		order.append(i)
	order.sort_custom(func(a: int,b: int) -> bool: return (lines[a][0]-centers[0]).dot(frames[0].x)<(lines[b][0]-centers[0]).dot(frames[0].x))
	for row: int in centers.size():
		var frame: Basis = frames[row]
		var half_width: float = 0.0
		var previous: float = -INF
		if row>0 and frames[row-1].y.dot(frame.y)<0.35:
			return {}
		for i: int in order:
			var delta: Vector3 = lines[i][row]-centers[row]
			var along: Vector3 = (lines[i][mini(row+1,centers.size()-1)]-lines[i][maxi(row-1,0)]).normalized()
			if along.dot(frame.y)<0.75 or absf(delta.dot(frame.y))>config.max_depth:
				return {}
			var across: float = delta.dot(frame.x)
			if across<previous-maxf(0.001,4.0*config.radius):
				return {}
			previous = maxf(previous,across)
			half_width = maxf(half_width,absf(across)+radii[i]*config.correction)
			depth = maxf(depth,absf(delta.dot(frame.z)))
		half_width *= float(TILE_W)/float(TILE_W-4)
		if depth>config.max_depth or half_width*2.0>config.max_width or half_width<EPS:
			return {}
		half_widths.append(half_width)
		max_width = maxf(max_width,half_width*2.0)
	return {"half_widths":half_widths,"depth":depth,"max_width":max_width}

static func _assemble(cards: Array[Dictionary], config: Dictionary, metrics: Dictionary) -> ArrayMesh:
	var atlas_w: int = mini(COLS,cards.size())*CELL_W
	var atlas_h: int = ceili(float(cards.size())/COLS)*CELL_H
	var bytes := PackedByteArray()
	bytes.resize(atlas_w*atlas_h*4)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var arcs := PackedVector2Array()
	var indices := PackedInt32Array()
	for tile: int in cards.size():
		var card: Dictionary = cards[tile]
		var x0: int = (tile%COLS)*CELL_W+GUTTER
		var y0: int = (tile/COLS)*CELL_H+GUTTER
		_raster(card,config,atlas_w,x0,y0,bytes,metrics)
		var base: int = vertices.size()
		for row: int in card.centers.size():
			var frame: Basis = card.frames[row]
			for sign: float in [-1.0,1.0]:
				vertices.append(card.centers[row]+frame.x*card.half_widths[row]*sign)
				normals.append(frame.z)
				tangents.append_array(PackedFloat32Array([frame.y.x,frame.y.y,frame.y.z,1.0]))
				if config.coverage:
					arcs.append(Vector2(float(row)/(card.centers.size()-1),0.0))
				uvs.append(Vector2((x0+0.5+(TILE_W-1)*(sign+1.0)*0.5)/atlas_w,(y0+0.5+float(row)/(card.centers.size()-1)*(TILE_H-1))/atlas_h))
			if row>0:
				var a: int = base+(row-1)*2
				indices.append_array(PackedInt32Array([a,a+2,a+1,a+1,a+2,a+3]))
	var atlas: Image = Image.create_from_data(atlas_w,atlas_h,false,Image.FORMAT_RGBA8,bytes)
	var texture: ImageTexture = ImageTexture.create_from_image(atlas)
	if texture==null:
		return null
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("strand_atlas",texture)
	material.set_shader_parameter("debug_coverage",false)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if config.coverage:
		arrays[Mesh.ARRAY_TEX_UV2] = arcs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,material)
	metrics.vertices = vertices.size()
	metrics.triangles = indices.size()/3
	metrics.mean_alpha /= float(cards.size()*TILE_W*TILE_H)
	metrics["atlas_width"] = atlas_w
	metrics["atlas_height"] = atlas_h
	return mesh

## Pixel-integrated projected fibre diameter, with a bounded artistic
## widening of each individual footprint (not a uniform strip opacity).
## The exponential transfer has a hard sub-opaque ceiling; root/tip and
## transverse fades prevent a solid card edge or visible scalp attachment.
static func _raster(card: Dictionary, config: Dictionary, atlas_w: int, x0: int, y0: int, bytes: PackedByteArray, metrics: Dictionary) -> void:
	var samples: int = card.centers.size()
	var lines: Array[PackedVector3Array] = card.lines
	for y: int in TILE_H:
		var fraction: float = float(y)/(TILE_H-1)
		var f: float = fraction*(samples-1)
		var lo: int = mini(floori(f),samples-2)
		var t: float = f-lo
		var center: Vector3 = card.centers[lo].lerp(card.centers[lo+1],t)
		var edge: Vector3 = (card.frames[lo].x*card.half_widths[lo]).lerp(card.frames[lo+1].x*card.half_widths[lo+1],t)
		var half_width: float = maxf(edge.length(),EPS)
		var side: Vector3 = edge/half_width
		var mass := PackedFloat32Array()
		var tone := PackedFloat32Array()
		mass.resize(TILE_W)
		tone.resize(TILE_W)
		for i: int in lines.size():
			var delta: Vector3 = lines[i][lo].lerp(lines[i][lo+1],t)-center
			var x: float = (0.5+delta.dot(side)/(2.0*half_width))*(TILE_W-1)+0.5
			var r: float = card.radii[i]*config.correction*(_physical_taper(fraction) if config.coverage else lerpf(1.0,0.72,fraction))/(2.0*half_width)*(TILE_W-1)
			var pigment: float = 0.65+0.35*float((int(card.ids[i])*173+37)%101)/100.0
			for pixel: int in range(maxi(0,floori(x-r)),mini(TILE_W,ceili(x+r))):
				var weight: float = maxf(0.0,minf(float(pixel+1),x+r)-maxf(float(pixel),x-r))
				mass[pixel] += weight
				tone[pixel] += weight*pigment
		var fade: float = smoothstep(0.0,0.12,fraction)*(1.0-smoothstep(0.78,1.0,fraction))
		if config.coverage:
			# Preserve the actual shaft taper instead of fading 34% of its arc.
			var border: float = 1.0/(TILE_H-1)
			fade = smoothstep(0.0,border,fraction)*(1.0-smoothstep(1.0-border,1.0,fraction))
		for x: int in TILE_W:
			var index: int = ((y0+y)*atlas_w+x0+x)*4
			var edge_fade: float = smoothstep(0.0,2.0,float(mini(x,TILE_W-1-x)))
			var alpha: float = MAX_ALPHA*(1.0-exp(-mass[x]))*fade*edge_fade
			bytes[index] = roundi(255.0*tone[x]/mass[x]) if mass[x]>EPS else 255
			bytes[index+1] = 128
			bytes[index+2] = 128
			bytes[index+3] = roundi(255.0*alpha)
			metrics.mean_alpha += alpha
			metrics.covered_texels += int(alpha>=0.12)
