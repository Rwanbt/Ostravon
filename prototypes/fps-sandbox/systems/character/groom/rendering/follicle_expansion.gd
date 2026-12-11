extends RefCounted
## Deterministic nearest-guide expansion on the canonical root table. Parent
## ownership is computed in neutral anatomy, never from a moving hairstyle.
## Default nearest transport is unchanged. Optional compatible-guide blending
## is a rest-preview operation, not a collision or dynamics solution.
const MAX_ROOTS: int = 768
const MIN_NORMAL_DOT: float = 0.25
const BLEND_NORMAL_DOT: float = 0.5
const BLEND_DIRECTION_DOT: float = 0.0
const MAX_LENGTH_RATIO: float = 1.5
const MAX_BLEND_RADIUS: float = 0.06
const BLEND_POINTS: int = 32
const MIN_SEGMENT: float = 0.000001
const ARC_LENGTH_REL_TOL: float = 0.001
const ARC_LENGTH_ABS_TOL: float = 0.000001
const MIN_RETAINED_LENGTH: float = 0.85
var _parents: PackedInt32Array
var _blend_count: int = 1
var _neutral_positions: PackedVector3Array
var _candidates: Array[PackedInt32Array] = []
var _last_sources: Dictionary[int,Dictionary] = {}

func configure(positions: PackedVector3Array, normals: PackedVector3Array, guide_ids: Array[int]) -> bool:
	return _configure(positions,normals,guide_ids,{}, {},1)


## Metadata values are integer labels keyed by canonical root ID. An
## explicitly labeled child can only inherit a matching guide. Unlabeled
## children inherit the nearest compatible guide's profile/group; unknown
## labels are never blended with known ones. Reconfigure on label edits.
func configure_blend(positions: PackedVector3Array, normals: PackedVector3Array, guide_ids: Array[int], profiles: Dictionary = {}, groups: Dictionary = {}, max_guides: int = 4) -> bool:
	if max_guides<2 or max_guides>8:
		return false
	for labels: Dictionary in [profiles,groups]:
		for id: Variant in labels:
			if not id is int or id<0 or id>=positions.size() or not labels[id] is int:
				return false
	return _configure(positions,normals,guide_ids,profiles,groups,max_guides)


func _configure(positions: PackedVector3Array, normals: PackedVector3Array, guide_ids: Array[int], profiles: Dictionary, groups: Dictionary, blend_count: int) -> bool:
	if positions.is_empty() or positions.size()>MAX_ROOTS or positions.size()!=normals.size() or guide_ids.is_empty():
		return false
	var ids: Array[int] = guide_ids.duplicate()
	ids.sort()
	for i: int in ids.size():
		if ids[i]<0 or ids[i]>=positions.size() or (i>0 and ids[i]==ids[i-1]):
			return false
	for i: int in positions.size():
		if not positions[i].is_finite() or not normals[i].is_finite() or absf(normals[i].length_squared()-1.0)>0.001:
			return false
	var candidate := PackedInt32Array()
	candidate.resize(positions.size())
	candidate.fill(-1)
	var neighbors: Array[PackedInt32Array] = []
	neighbors.resize(positions.size())
	for id: int in positions.size():
		if ids.has(id):
			candidate[id] = id
			continue
		var best: float = INF
		for parent: int in ids:
			if not _label_allows_child(id,parent,profiles) or not _label_allows_child(id,parent,groups):
				continue
			if normals[id].dot(normals[parent])<MIN_NORMAL_DOT:
				continue
			var distance: float = positions[id].distance_squared_to(positions[parent])
			if distance<best:
				best = distance
				candidate[id] = parent
		if blend_count<=1 or candidate[id]<0:
			continue
		var anchor: int = candidate[id]
		neighbors[id].append(anchor)
		var ranked: Array[int] = []
		for parent: int in ids:
			if parent==anchor or not _same_label(anchor,parent,profiles) or not _same_label(anchor,parent,groups):
				continue
			if normals[id].dot(normals[parent])<BLEND_NORMAL_DOT or normals[anchor].dot(normals[parent])<BLEND_NORMAL_DOT:
				continue
			if positions[id].distance_squared_to(positions[parent])>=MAX_BLEND_RADIUS*MAX_BLEND_RADIUS:
				continue
			ranked.append(parent)
		var root: Vector3 = positions[id]
		ranked.sort_custom(func(a: int,b: int) -> bool:
			var da: float = root.distance_squared_to(positions[a])
			var db: float = root.distance_squared_to(positions[b])
			return a<b if da==db else da<db)
		neighbors[id].append_array(PackedInt32Array(ranked))
	_parents = candidate
	_blend_count = blend_count
	_neutral_positions = positions.duplicate() if blend_count>1 else PackedVector3Array()
	_candidates = neighbors
	_last_sources.clear()
	return true


static func _label_allows_child(child: int, parent: int, labels: Dictionary) -> bool:
	return not labels.has(child) or (labels.has(parent) and labels[child]==labels[parent])


static func _same_label(a: int, b: int, labels: Dictionary) -> bool:
	return labels.has(a)==labels.has(b) and labels.get(a)==labels.get(b)


func parent_of(id: int) -> int:
	return _parents[id] if id>=0 and id<_parents.size() else -1

## Actual normalized source weights of the most recent successful expansion.
## Empty for omitted children and authored guides. Returned copy is mutable.
func blend_sources(id: int) -> Dictionary:
	return _last_sources.get(id,{}).duplicate()


func expand(positions: PackedVector3Array, normals: PackedVector3Array, guides: Dictionary[int,PackedVector3Array]) -> Dictionary[int,PackedVector3Array]:
	var result: Dictionary[int,PackedVector3Array] = {}
	_last_sources.clear()
	if positions.size()!=_parents.size() or normals.size()!=positions.size():
		return result
	if _blend_count>1:
		return _expand_blended(positions,normals,guides)
	for id: int in positions.size():
		var parent: int = _parents[id]
		if parent<0 or id==parent or not guides.has(parent):
			continue
		var points: PackedVector3Array = guides[parent]
		if points.size()<4 or not positions[id].is_finite() or not normals[id].is_finite() or not normals[parent].is_finite() or normals[id].dot(normals[parent])<MIN_NORMAL_DOT:
			continue
		var rotation := Quaternion(normals[parent],normals[id])
		var child := PackedVector3Array()
		child.resize(points.size())
		for index: int in points.size():
			child[index] = positions[id]+rotation*(points[index]-points[0])
		result[id] = child
		_last_sources[id] = {parent:1.0}
	return result


func _expand_blended(positions: PackedVector3Array, normals: PackedVector3Array, guides: Dictionary[int,PackedVector3Array]) -> Dictionary[int,PackedVector3Array]:
	var result: Dictionary[int,PackedVector3Array] = {}
	var sampled: Dictionary[int,Dictionary] = {}
	for id: int in guides:
		if id<0 or id>=positions.size() or not _valid_normal(normals[id]):
			continue
		var sample: Dictionary = _sample_guide(guides[id],normals[id])
		if not sample.is_empty():
			sampled[id] = sample
	for id: int in positions.size():
		var anchor: int = _parents[id]
		if anchor<0 or id==anchor or guides.has(id) or not sampled.has(anchor) or not positions[id].is_finite() or not _valid_normal(normals[id]):
			continue
		if normals[id].dot(normals[anchor])<MIN_NORMAL_DOT:
			continue
		var sources: Array[int] = [anchor]
		var shapes: Array[PackedVector3Array] = [_transport(sampled[anchor].points,normals[anchor],normals[id],Vector3.ZERO)]
		var distance: float = _neutral_positions[id].distance_to(_neutral_positions[anchor])
		var cutoff: float = MAX_BLEND_RADIUS
		# Never blend distant fallback ownership. At most K compatible
		# contributors; the next eligible distance tapers the last weight.
		if distance<MAX_BLEND_RADIUS and normals[id].dot(normals[anchor])>=BLEND_NORMAL_DOT:
			for parent: int in _candidates[id]:
				if parent==anchor or not sampled.has(parent) or normals[id].dot(normals[parent])<BLEND_NORMAL_DOT or normals[anchor].dot(normals[parent])<BLEND_NORMAL_DOT:
					continue
				var shape: PackedVector3Array = _transport(sampled[parent].points,normals[parent],normals[id],Vector3.ZERO)
				var compatible: bool = true
				for index: int in sources.size():
					var a: float = sampled[sources[index]].length
					var b: float = sampled[parent].length
					if normals[sources[index]].dot(normals[parent])<BLEND_NORMAL_DOT or maxf(a,b)>minf(a,b)*MAX_LENGTH_RATIO or not _compatible_directions(shapes[index],shape):
						compatible = false
						break
				if not compatible:
					continue
				if sources.size()>=_blend_count:
					cutoff = minf(cutoff,_neutral_positions[id].distance_to(_neutral_positions[parent]))
					break
				sources.append(parent)
				shapes.append(shape)
		var child: PackedVector3Array
		if sources.size()>1:
			child = _blend_child(id,positions[id],normals[id],sources,shapes,sampled,cutoff)
		if child.is_empty():
			# A rejected or degenerate mixture uses the exact anchor shape.
			# Never replace a missing/invalid anchor with another partition.
			child = _transport(guides[anchor],normals[anchor],normals[id],positions[id])
			if not _valid_child(child,positions[id],normals[id],sampled[anchor].length):
				continue
			_last_sources[id] = {anchor:1.0}
		result[id] = child
	return result


static func _valid_normal(normal: Vector3) -> bool:
	return normal.is_finite() and absf(normal.length_squared()-1.0)<=0.001


## Preserve the authored first segment; sample the remaining curve by arc
## length, not control point index. Different guide point counts are legal.
static func _sample_guide(points: PackedVector3Array, normal: Vector3) -> Dictionary:
	if points.size()<4 or points.size()>64 or not points[0].is_finite() or (points[1]-points[0]).dot(normal)<=0.0:
		return {}
	var cumulative := PackedFloat64Array([0.0])
	var total: float = 0.0
	for index: int in range(1,points.size()):
		if not points[index].is_finite():
			return {}
		var length: float = points[index].distance_to(points[index-1])
		if not is_finite(length) or length<MIN_SEGMENT:
			return {}
		total += length
		cumulative.append(total)
	if total<0.001 or total>1.000001:
		return {}
	var shape := PackedVector3Array([Vector3.ZERO,points[1]-points[0]])
	var pin: float = cumulative[1]
	var segment: int = 2
	for i: int in range(2,BLEND_POINTS):
		var distance: float = lerpf(pin,total,float(i-1)/float(BLEND_POINTS-2))
		while segment<points.size()-1 and cumulative[segment]<distance:
			segment += 1
		var fraction: float = (distance-cumulative[segment-1])/(cumulative[segment]-cumulative[segment-1])
		shape.append(points[segment-1].lerp(points[segment],fraction)-points[0])
	return {"points":shape,"length":total}


static func _transport(points: PackedVector3Array, source_normal: Vector3, target_normal: Vector3, root: Vector3) -> PackedVector3Array:
	var rotation := Quaternion(source_normal.normalized(),target_normal.normalized())
	var child := PackedVector3Array()
	child.resize(points.size())
	child[0] = root
	for i: int in range(1,points.size()):
		child[i] = root+rotation*(points[i]-points[0])
	return child


static func _compatible_directions(a: PackedVector3Array,b: PackedVector3Array) -> bool:
	for index: int in range(1,a.size()):
		var da: Vector3 = a[index]-a[index-1]
		var db: Vector3 = b[index]-b[index-1]
		if da.length_squared()<MIN_SEGMENT*MIN_SEGMENT or db.length_squared()<MIN_SEGMENT*MIN_SEGMENT or da.normalized().dot(db.normalized())<BLEND_DIRECTION_DOT:
			return false
	return true


func _blend_child(id: int, root: Vector3, normal: Vector3, sources: Array[int], shapes: Array[PackedVector3Array], sampled: Dictionary[int,Dictionary], cutoff: float) -> PackedVector3Array:
	var weights: Dictionary[int,float] = {}
	var sum: float = 0.0
	for parent: int in sources:
		var distance: float = _neutral_positions[id].distance_to(_neutral_positions[parent])
		# Compact support reduces the change when a ranked neighbor enters
		# or leaves the K-nearest set. Distances stay in neutral anatomy.
		var weight: float = maxf(0.0,1.0-distance/maxf(cutoff,MIN_SEGMENT))
		weight = weight*weight/(distance*distance+0.000001)
		if weight>0.0:
			weights[parent] = weight
			sum += weight
	if weights.size()<2 or sum<=0.0:
		return PackedVector3Array()
	var child := PackedVector3Array()
	child.resize(BLEND_POINTS)
	var target_length: float = 0.0
	for index: int in sources.size():
		var parent: int = sources[index]
		if not weights.has(parent):
			continue
		var weight: float = weights[parent]/sum
		weights[parent] = weight
		target_length += sampled[parent].length*weight
		for i: int in range(1,child.size()):
			child[i] += shapes[index][i]*weight
	var length: float = _arc_length(child)
	# Don't stretch a heavily cancelled or undersampled shape into a new
	# hairstyle. Fall back to the single authored guide instead.
	if not is_finite(length) or length<target_length*MIN_RETAINED_LENGTH:
		return PackedVector3Array()
	var scale: float = target_length/length
	for i: int in range(1,child.size()):
		child[i] = root+child[i]*scale
	child[0] = root
	if not _valid_child(child,root,normal,target_length):
		return PackedVector3Array()
	_last_sources[id] = weights
	return child


static func _arc_length(points: PackedVector3Array) -> float:
	var length: float = 0.0
	for i: int in range(1,points.size()):
		length += points[i].distance_to(points[i-1])
	return length


static func _valid_child(points: PackedVector3Array, root: Vector3, normal: Vector3, target_length: float) -> bool:
	if points.size()<4 or points[0]!=root or (points[1]-root).dot(normal)<=0.0:
		return false
	for i: int in range(1,points.size()):
		if not points[i].is_finite() or points[i].distance_to(points[i-1])<MIN_SEGMENT:
			return false
	return absf(_arc_length(points)-target_length)<=maxf(ARC_LENGTH_ABS_TOL,target_length*ARC_LENGTH_REL_TOL)
