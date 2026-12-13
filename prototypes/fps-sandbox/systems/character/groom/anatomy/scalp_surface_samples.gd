extends RefCounted
## Dense rest-surface samples for preview only. Neutral barycentrics and
## parent IDs stay stable under morphs; no new authoring follicle IDs.
## Positions, normals and frames are in body mesh-local space. No skinning
## or scalp/fibre collision qualification is implied.
const Hairline = preload("res://systems/character/groom/anatomy/scalp_hairline_region.gd")
const Mask = preload("res://systems/character/groom/anatomy/scalp_mask.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const MAX_SAMPLES: int = Limits.MAX_ROOTS
const SEED: int = 731927
const TRANSITION_M: float = 0.006
const FIRST_STAGE: int = 256
const SPACING_FACTOR: float = 0.72
const ATTEMPTS_PER_STAGE_SAMPLE: int = 80
const MIN_TRIANGLE_AREA: float = 0.000000000001
var triangles := PackedInt32Array()
var weights := PackedVector3Array()
var parents := PackedInt32Array()
var margins := PackedFloat32Array()
var _hairline_weights := PackedFloat32Array()
var _density_bias: float = 0.0
var _front_volume: float = 0.0
var _front_band_bias: float = 0.0
var _hairline_irregularity: float = 0.0
var _front_band_count: int = 0
var _front_dense_count: int = 0
var _bound_mesh: ArrayMesh
var _spacing_m: float = 0.0
var _vertex_ids := PackedInt32Array()
var _base_vertices := PackedVector3Array()
var _faces: Array[Vector3i] = []
var _sample_faces := PackedInt32Array()
var _shape_deltas: Array[PackedVector3Array] = []
var _bound_triangles := PackedInt32Array()
var part_resample_stats: Dictionary = {}


func configure(mesh: ArrayMesh, canonical_positions: PackedVector3Array, count: int, density_bias: float = 0.0, front_volume: float = 0.0, front_band_bias: float = 0.0, hairline_irregularity: float = 0.0, part_density: float = 0.0) -> bool:
	if not is_finite(part_density) or part_density<0.0 or part_density>1.0:
		return false
	if not is_finite(density_bias) or density_bias<0.0 or density_bias>1.0 or not is_finite(front_volume) or front_volume<0.0 or front_volume>1.0 or not is_finite(front_band_bias) or front_band_bias<0.0 or front_band_bias>1.0 or not is_finite(hairline_irregularity) or hairline_irregularity<0.0 or hairline_irregularity>1.0:
		return false
	if mesh==null or mesh.get_surface_count()!=1 or count<1 or count>MAX_SAMPLES or canonical_positions.size()!=Roots.CANONICAL_COUNT:
		return false
	if Roots.fingerprint(mesh)!=Set.MESH_SHA256:
		return false
	for point: Vector3 in canonical_positions:
		if not point.is_finite() or Mask.signed_margin(point)<0.0:
			return false
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var candidates: Dictionary = _candidates(vertices,indices,density_bias,front_volume,front_band_bias,hairline_irregularity)
	if candidates.is_empty():
		return false
	var generated: Dictionary = _generate(vertices,indices,candidates,count,density_bias,front_volume,front_band_bias,hairline_irregularity)
	if generated.is_empty():
		return false
	var resample_stats: Dictionary = {}
	if part_density>0.0:
		resample_stats = _redistribute_part(vertices,indices,generated,canonical_positions,part_density)
	var tree: Dictionary = _parent_tree(canonical_positions)
	var assigned := PackedInt32Array()
	assigned.resize(count)
	for i: int in count:
		assigned[i] = _nearest(generated.positions[i],canonical_positions,tree,tree.root,-1)
		if assigned[i]<0:
			return false
	var binding: Dictionary = _compact_binding(vertices,generated.triangles)
	triangles = generated.triangles
	weights = generated.weights
	parents = assigned
	margins = generated.margins
	_hairline_weights = generated.hairline_weights
	_density_bias = density_bias
	_front_volume = front_volume
	_front_band_bias = front_band_bias
	_hairline_irregularity = hairline_irregularity
	_front_band_count = generated.front_band_count
	_front_dense_count = generated.front_dense_count
	_spacing_m = generated.spacing
	_vertex_ids = binding.ids
	_base_vertices = binding.vertices
	_faces = binding.faces
	_sample_faces = binding.sample_faces
	_bound_triangles = triangles.duplicate()
	_shape_deltas.clear()
	_bound_mesh = mesh
	part_resample_stats = resample_stats
	return true


## Opt-in neutral-only redistribution. Every accepted replacement occupies
## its donor ID, keeps the donor's side/depth bucket, and lies on a real
## scalp triangle. All untouched sample barycentrics remain exact.
static func _redistribute_part(vertices: PackedVector3Array,indices: PackedInt32Array,generated: Dictionary,canonical: PackedVector3Array,strength: float) -> Dictionary:
	var bounds := AABB(canonical[0],Vector3.ZERO)
	for root: Vector3 in canonical:
		bounds = bounds.expand(root)
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var positions: PackedVector3Array = generated.positions
	var faces: PackedInt32Array = generated.triangles
	var barys: PackedVector3Array = generated.weights
	var margins_out: PackedFloat32Array = generated.margins
	var hairline_out: PackedFloat32Array = generated.hairline_weights
	var spacing: float = float(generated.spacing)*0.82
	var grid: Dictionary = {}
	var donors: Dictionary = {}
	for id: int in positions.size():
		var point: Vector3 = positions[id]
		_insert(grid,_cell(point,spacing),id)
		var x: float = absf(point.x-center.x)
		if x<0.008 or x>=0.020 or not _part_crown(point,center,half):
			continue
		var a: Vector3 = vertices[faces[id*3]]
		var b: Vector3 = vertices[faces[id*3+1]]
		var c: Vector3 = vertices[faces[id*3+2]]
		if (c-a).cross(b-a).normalized().y<0.35:
			continue
		_insert(donors,_part_bucket(point,center),id)
	var budgets: Dictionary = {}
	var total_budget: int = 0
	for bucket: Vector3i in donors:
		var ids: Array = donors[bucket]
		# Keep at least 70% of local donor roots. Stable index ordering
		# selects from the finest progressive sampling stages first.
		var budget: int = floori(ids.size()*0.30*strength)
		budgets[bucket] = budget
		total_budget += budget
	var eligible: PackedInt32Array = PackedInt32Array()
	var cumulative := PackedFloat64Array()
	var total_area: float = 0.0
	for offset: int in range(0,indices.size(),3):
		var a: Vector3 = vertices[indices[offset]]
		var b: Vector3 = vertices[indices[offset+1]]
		var c: Vector3 = vertices[indices[offset+2]]
		if minf(a.x,minf(b.x,c.x))>center.x+0.008 or maxf(a.x,maxf(b.x,c.x))<center.x-0.008:
			continue
		if maxf(a.y,maxf(b.y,c.y))<center.y or minf(a.z,minf(b.z,c.z))>center.z+0.80*half.z or maxf(a.z,maxf(b.z,c.z))<center.z-0.55*half.z:
			continue
		var cross: Vector3 = (c-a).cross(b-a)
		var area: float = cross.length()*0.5
		if area<MIN_TRIANGLE_AREA or cross.normalized().y<0.35:
			continue
		total_area += area
		eligible.append(offset)
		cumulative.append(total_area)
	var moved: PackedInt32Array = PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED+1601
	if total_area>0.0 and total_budget>0:
		for attempt: int in total_budget*180:
			if moved.size()>=total_budget:
				break
			var selected: int = mini(cumulative.bsearch(rng.randf()*total_area),eligible.size()-1)
			var offset: int = eligible[selected]
			var ia: int = indices[offset]
			var ib: int = indices[offset+1]
			var ic: int = indices[offset+2]
			var bary: Vector3 = _random_bary(rng)
			var point: Vector3 = vertices[ia]*bary.x+vertices[ib]*bary.y+vertices[ic]*bary.z
			var x: float = absf(point.x-center.x)
			if x<0.002 or x>=0.008 or not _part_crown(point,center,half):
				continue
			var margin: float = Mask.signed_margin(point)
			if margin<=0.0:
				continue
			var bucket: Vector3i = _part_bucket(point,center)
			if budgets.get(bucket,0)<=0:
				continue
			var cell: Vector3i = _cell(point,spacing)
			if not _spaced(point,cell,spacing,positions,grid):
				continue
			var donor_ids: Array = donors[bucket]
			var id: int = donor_ids.pop_back()
			grid[_cell(positions[id],spacing)].erase(id)
			positions[id] = point
			faces[id*3] = ia
			faces[id*3+1] = ib
			faces[id*3+2] = ic
			barys[id] = bary
			margins_out[id] = margin
			hairline_out[id] = Hairline.weight(point,margin)
			_insert(grid,cell,id)
			budgets[bucket] -= 1
			moved.append(id)
	generated.positions = positions
	generated.triangles = faces
	generated.weights = barys
	generated.margins = margins_out
	generated.hairline_weights = hairline_out
	var front_dense_count: int = 0
	var front_band_count: int = 0
	for id: int in positions.size():
		var point: Vector3 = positions[id]
		var margin: float = margins_out[id]
		front_dense_count += int(Hairline.front_weight(point,margin)>=0.5)
		front_band_count += int(margin>=0.007 and margin<0.018 and rad_to_deg(atan2(absf(point.x),point.z-Mask.CENTER_Z))<65.0)
	generated.front_dense_count = front_dense_count
	generated.front_band_count = front_band_count
	if not moved.is_empty():
		generated.spacing = spacing
	return {"moved":moved,"budget":total_budget,"spacing_floor_m":spacing}


static func _part_crown(point: Vector3,center: Vector3,half: Vector3) -> bool:
	var q: Vector3 = (point-center)/half
	return q.y>=0.0 and q.z>=-0.55 and q.z<=0.80


static func _part_bucket(point: Vector3,center: Vector3) -> Vector3i:
	return Vector3i(int(point.x>=center.x),0,floori((point.z-center.z)/0.006))


## The mask can cross triangle interiors. Only a conservative bounding-box
## test rejects a face here; the actual barycentric sample is mask-tested.
static func _candidates(vertices: PackedVector3Array, indices: PackedInt32Array, density_bias: float = 0.0, front_volume: float = 0.0, front_band_bias: float = 0.0, hairline_irregularity: float = 0.0) -> Dictionary:
	var offsets := PackedInt32Array()
	var cumulative := PackedFloat64Array()
	var total: float = 0.0
	var weighted_area: float = 0.0
	var reference_area: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED+1
	for offset: int in range(0,indices.size(),3):
		var a: Vector3 = vertices[indices[offset]]
		var b: Vector3 = vertices[indices[offset+1]]
		var c: Vector3 = vertices[indices[offset+2]]
		# Lower bound from Mask.HEIGHTS, lateral bound from signed_margin.
		if maxf(a.y,maxf(b.y,c.y))<1.510 or minf(a.x,minf(b.x,c.x))>0.075 or maxf(a.x,maxf(b.x,c.x))< -0.075:
			continue
		var area: float = (b-a).cross(c-a).length()*0.5
		if not is_finite(area) or area<MIN_TRIANGLE_AREA:
			continue
		total += area
		offsets.append(offset)
		cumulative.append(total)
		# Only estimates density-scaled area for progressive spacing, never
		# decides whether this face may be sampled.
		var probability: float = 0.0
		var reference: float = 0.0
		for probe: int in 8:
			var bary: Vector3 = _random_bary(rng)
			var point: Vector3 = a*bary.x+b*bary.y+c*bary.z
			var margin: float = Mask.signed_margin(point)
			probability += _regional_density(point,margin,density_bias,front_volume,front_band_bias,hairline_irregularity)
			if hairline_irregularity!=0.0:
				reference += _regional_density(point,margin,density_bias,front_volume,front_band_bias)
		weighted_area += area*probability/8.0
		reference_area += area*reference/8.0
	if total<=0.0 or weighted_area<=0.0:
		return {}
	# Undo only the global rejection normalization for spacing estimation;
	# otherwise uniformly scaling probabilities would shrink the floor.
	weighted_area *= 1.0+1.25*front_band_bias
	if hairline_irregularity!=0.0:
		weighted_area *= 1.0+Hairline.IRREGULARITY_AMPLITUDE*hairline_irregularity
		# Protect the unmodulated spacing floor even if the sampled signed
		# field has a small negative mean on this particular scalp.
		weighted_area = maxf(weighted_area,reference_area*(1.0+1.25*front_band_bias))
	return {"offsets":offsets,"cumulative":cumulative,"total":total,"weighted_area":weighted_area}


static func _random_bary(rng: RandomNumberGenerator) -> Vector3:
	var root: float = sqrt(rng.randf())
	var split: float = rng.randf()
	return Vector3(1.0-root,root*(1.0-split),root*split)


static func _density(margin: float) -> float:
	return smoothstep(0.0,TRANSITION_M,margin)


## Fixed stages independent of requested count yield stable prefixes.
## Rebuild the spatial hash at each smaller spacing; every new point is
## checked only against neighboring cells, never all earlier samples.
static func _regional_density(point: Vector3, margin: float, bias: float, front_volume: float = 0.0, front_band_bias: float = 0.0, hairline_irregularity: float = 0.0) -> float:
	return _density(margin) if bias==0.0 and front_volume==0.0 and front_band_bias==0.0 and hairline_irregularity==0.0 else Hairline.density(point,margin,bias,TRANSITION_M,front_volume,front_band_bias,hairline_irregularity)


static func _generate(vertices: PackedVector3Array, indices: PackedInt32Array, candidates: Dictionary, count: int, density_bias: float = 0.0, front_volume: float = 0.0, front_band_bias: float = 0.0, hairline_irregularity: float = 0.0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var positions := PackedVector3Array()
	var new_triangles := PackedInt32Array()
	var new_weights := PackedVector3Array()
	var new_margins := PackedFloat32Array()
	var new_hairline_weights := PackedFloat32Array()
	var front_dense_count: int = 0
	var front_band_count: int = 0
	var stage: int = FIRST_STAGE
	var spacing: float = 0.0
	var offsets: PackedInt32Array = candidates.offsets
	var cumulative: PackedFloat64Array = candidates.cumulative
	while positions.size()<count:
		spacing = SPACING_FACTOR*sqrt(candidates.weighted_area/float(stage))
		var grid: Dictionary = {}
		for i: int in positions.size():
			_insert(grid,_cell(positions[i],spacing),i)
		var goal: int = mini(stage,count)
		for attempt: int in stage*ATTEMPTS_PER_STAGE_SAMPLE:
			var selected: int = mini(cumulative.bsearch(rng.randf()*candidates.total),offsets.size()-1)
			var offset: int = offsets[selected]
			var ia: int = indices[offset]
			var ib: int = indices[offset+1]
			var ic: int = indices[offset+2]
			var bary: Vector3 = _random_bary(rng)
			var point: Vector3 = vertices[ia]*bary.x+vertices[ib]*bary.y+vertices[ic]*bary.z
			var margin: float = Mask.signed_margin(point)
			if margin<=0.0 or rng.randf()>=_regional_density(point,margin,density_bias,front_volume,front_band_bias,hairline_irregularity):
				continue
			var cell: Vector3i = _cell(point,spacing)
			if not _spaced(point,cell,spacing,positions,grid):
				continue
			_insert(grid,cell,positions.size())
			positions.append(point)
			new_triangles.append(ia)
			new_triangles.append(ib)
			new_triangles.append(ic)
			new_weights.append(bary)
			new_margins.append(margin)
			new_hairline_weights.append(Hairline.weight(point,margin))
			if Hairline.front_weight(point,margin)>=0.5:
				front_dense_count += 1
			if margin>=0.007 and margin<0.018 and rad_to_deg(atan2(absf(point.x),point.z-Mask.CENTER_Z))<65.0:
				front_band_count += 1
			if positions.size()==goal:
				break
		if positions.size()!=goal:
			return {}
		# Preserve the previous final spacing stage and exact old prefixes.
		stage = Limits.LEGACY_ROOTS if stage==16384 else mini(stage*2,MAX_SAMPLES)
	return {"positions":positions,"triangles":new_triangles,"weights":new_weights,"margins":new_margins,"hairline_weights":new_hairline_weights,"front_dense_count":front_dense_count,"front_band_count":front_band_count,"spacing":spacing}


static func _cell(point: Vector3, spacing: float) -> Vector3i:
	return Vector3i(floori(point.x/spacing),floori(point.y/spacing),floori(point.z/spacing))


static func _insert(grid: Dictionary, cell: Vector3i, index: int) -> void:
	if not grid.has(cell):
		grid[cell] = []
	grid[cell].append(index)


static func _spaced(point: Vector3, cell: Vector3i, spacing: float, positions: PackedVector3Array, grid: Dictionary) -> bool:
	var minimum: float = spacing*spacing
	for x: int in range(-1,2):
		for y: int in range(-1,2):
			for z: int in range(-1,2):
				var key: Vector3i = cell+Vector3i(x,y,z)
				if not grid.has(key):
					continue
				for index: int in grid[key]:
					if point.distance_squared_to(positions[index])<minimum:
						return false
	return true


## Balanced KD-tree, with exact branch-and-bound nearest search. Ties use
## smaller canonical root ID; no distance-based identity reassignment on morph.
static func _parent_tree(points: PackedVector3Array) -> Dictionary:
	var ids: Array[int] = []
	for id: int in points.size():
		ids.append(id)
	var tree: Dictionary = {"ids":[],"axes":[],"left":[],"right":[]}
	tree.root = _build_node(points,ids,0,tree)
	return tree


static func _build_node(points: PackedVector3Array, ids: Array[int], depth: int, tree: Dictionary) -> int:
	if ids.is_empty():
		return -1
	var axis: int = depth%3
	ids.sort_custom(func(a: int,b: int) -> bool: return points[a][axis]<points[b][axis] if points[a][axis]!=points[b][axis] else a<b)
	var mid: int = ids.size()/2
	var node: int = tree.ids.size()
	tree.ids.append(ids[mid])
	tree.axes.append(axis)
	tree.left.append(-1)
	tree.right.append(-1)
	var left: Array[int] = ids.slice(0,mid)
	var right: Array[int] = ids.slice(mid+1)
	tree.left[node] = _build_node(points,left,depth+1,tree)
	tree.right[node] = _build_node(points,right,depth+1,tree)
	return node


static func _nearest(point: Vector3, points: PackedVector3Array, tree: Dictionary, node: int, best: int) -> int:
	if node<0:
		return best
	var id: int = tree.ids[node]
	var distance: float = point.distance_squared_to(points[id])
	var best_distance: float = INF if best<0 else point.distance_squared_to(points[best])
	if distance<best_distance or (distance==best_distance and id<best):
		best = id
	var axis: int = tree.axes[node]
	var difference: float = point[axis]-points[id][axis]
	var near: int = tree.left[node] if difference<0.0 else tree.right[node]
	var far: int = tree.right[node] if difference<0.0 else tree.left[node]
	best = _nearest(point,points,tree,near,best)
	if difference*difference<=point.distance_squared_to(points[best])+0.000000000001:
		best = _nearest(point,points,tree,far,best)
	return best


## Deduplicate the referenced topology once. The dense root evaluation
## needs only a small subset of the full body's blend-shape vertices.
static func _compact_binding(vertices: PackedVector3Array, indices: PackedInt32Array) -> Dictionary:
	var remap: Dictionary[int,int] = {}
	var face_map: Dictionary[Vector3i,int] = {}
	var ids := PackedInt32Array()
	var base := PackedVector3Array()
	var faces: Array[Vector3i] = []
	var sample_faces := PackedInt32Array()
	for offset: int in range(0,indices.size(),3):
		var compact := Vector3i.ZERO
		for corner: int in 3:
			var original: int = indices[offset+corner]
			if not remap.has(original):
				remap[original] = ids.size()
				ids.append(original)
				base.append(vertices[original])
			compact[corner] = remap[original]
		if not face_map.has(compact):
			face_map[compact] = faces.size()
			faces.append(compact)
		sample_faces.append(face_map[compact])
	return {"ids":ids,"vertices":base,"faces":faces,"sample_faces":sample_faces}


## Cache only referenced scalp vertex deltas, not full blend-shape arrays.
## Lazy initialization avoids decoding every body shape for neutral preview.
func _cache_shapes() -> bool:
	var count: int = _bound_mesh.get_blend_shape_count()
	if _shape_deltas.size()==count:
		return true
	var shapes: Array = _bound_mesh.surface_get_blend_shape_arrays(0)
	if shapes.size()!=count:
		return false
	var normalized: bool = _bound_mesh.get_blend_shape_mode()==Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var cache: Array[PackedVector3Array] = []
	for shape: int in count:
		var target: PackedVector3Array = shapes[shape][Mesh.ARRAY_VERTEX]
		var delta := PackedVector3Array()
		delta.resize(_vertex_ids.size())
		for i: int in _vertex_ids.size():
			var original: int = _vertex_ids[i]
			if original>=target.size():
				return false
			delta[i] = target[original]-_base_vertices[i] if normalized else target[original]
		cache.append(delta)
	_shape_deltas = cache
	return true


## Experimental center-part binding. Use neutral barycentrics and normals,
## never the current morph: root identity and the sampler's original nearest
## parent IDs remain untouched. Only wrong-side roots near the crown qualify.
func part_parent_ids(neutral: Dictionary) -> Dictionary:
	var canonical: Variant = neutral.get("positions")
	var normals: Variant = neutral.get("normals")
	if not canonical is PackedVector3Array or not normals is PackedVector3Array or canonical.size()!=Roots.CANONICAL_COUNT or normals.size()!=canonical.size() or weights.is_empty() or parents.size()!=weights.size() or weights.size()!=_sample_faces.size():
		return {}
	var bounds := AABB(canonical[0],Vector3.ZERO)
	for id: int in canonical.size():
		if not canonical[id].is_finite() or not normals[id].is_finite() or absf(normals[id].length_squared()-1.0)>0.001:
			return {}
		bounds = bounds.expand(canonical[id])
	if not bounds.has_volume():
		return {}
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var output: PackedInt32Array = parents.duplicate()
	var changed: int = 0
	var refused: int = 0
	for id: int in weights.size():
		var face: Vector3i = _faces[_sample_faces[id]]
		var a: Vector3 = _base_vertices[face.x]
		var b: Vector3 = _base_vertices[face.y]
		var c: Vector3 = _base_vertices[face.z]
		var bary: Vector3 = weights[id]
		var p: Vector3 = a*bary.x+b*bary.y+c*bary.z
		var q: Vector3 = (p-center)/half
		if absf(q.x)>0.35 or q.z< -0.55 or q.z>0.80:
			continue
		var normal: Vector3 = (c-a).cross(b-a).normalized()
		if normal.y<0.35:
			continue
		var side: float = 1.0 if q.x>=0.0 else -1.0
		var parent: int = parents[id]
		if parent<0 or parent>=canonical.size():
			return {}
		if (canonical[parent].x-center.x)*side>=0.0:
			continue
		var maximum: float = minf(0.012,p.distance_to(canonical[parent])+0.004)
		var best_distance: float = maximum
		var best: int = -1
		for candidate: int in canonical.size():
			if (canonical[candidate].x-center.x)*side<0.0 or normals[candidate].dot(normal)<0.85:
				continue
			var distance: float = p.distance_to(canonical[candidate])
			if distance<best_distance or (distance==best_distance and (best<0 or candidate<best)):
				best_distance = distance
				best = candidate
		if best>=0:
			output[id] = best
			changed += 1
		else:
			refused += 1
	return {"parents":output,"changed":changed,"refused":refused}


## Evaluate the same stored body triangles after actual blend-shape morphs.
## Neutral margins/parents do not change with the current appearance.
func evaluate(body: MeshInstance3D) -> Dictionary:
	if not is_instance_valid(body) or body.mesh!=_bound_mesh or weights.is_empty() or weights.size()!=_sample_faces.size() or triangles!=_bound_triangles or parents.size()!=weights.size() or margins.size()!=weights.size() or _hairline_weights.size()!=weights.size():
		return {}
	var fitted: PackedVector3Array = _base_vertices.duplicate()
	for shape: int in _bound_mesh.get_blend_shape_count():
		var value: float = body.get_blend_shape_value(shape)
		if not is_finite(value):
			return {}
		if value==0.0:
			continue
		if not _cache_shapes():
			return {}
		var delta: PackedVector3Array = _shape_deltas[shape]
		for i: int in fitted.size():
			fitted[i] += delta[i]*value
	var face_frames: Array[Basis] = []
	face_frames.resize(_faces.size())
	for i: int in _faces.size():
		var face: Vector3i = _faces[i]
		var a: Vector3 = fitted[face.x]
		var b: Vector3 = fitted[face.y]
		var c: Vector3 = fitted[face.z]
		var normal: Vector3 = (c-a).cross(b-a).normalized()
		var side: Vector3 = (b-a).normalized()
		if not normal.is_finite() or normal.length_squared()<0.5 or side.length_squared()<0.5:
			return {}
		face_frames[i] = Basis(side,normal,side.cross(normal).normalized())
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var frames: Array[Basis] = []
	positions.resize(weights.size())
	normals.resize(weights.size())
	frames.resize(weights.size())
	for i: int in weights.size():
		var face_id: int = _sample_faces[i]
		var face: Vector3i = _faces[face_id]
		var bary: Vector3 = weights[i]
		if not bary.is_finite() or minf(bary.x,minf(bary.y,bary.z))<0.0 or absf(bary.x+bary.y+bary.z-1.0)>0.00001:
			return {}
		var point: Vector3 = fitted[face.x]*bary.x+fitted[face.y]*bary.y+fitted[face.z]*bary.z
		if not point.is_finite():
			return {}
		var frame: Basis = face_frames[face_id]
		positions[i] = point
		normals[i] = frame.y
		frames[i] = frame
	return {"positions":positions,"normals":normals,"frames":frames,"parents":parents.duplicate(),"margins":margins.duplicate(),"hairline_weights":_hairline_weights.duplicate(),"density_bias":_density_bias,"front_volume":_front_volume,"front_band_bias":_front_band_bias,"hairline_irregularity":_hairline_irregularity,"front_band_count":_front_band_count,"front_dense_count":_front_dense_count,"min_spacing_m":_spacing_m,"referenced_vertices":_vertex_ids.size(),"referenced_triangles":_faces.size()}
