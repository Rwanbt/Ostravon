extends RefCounted
## Label-local compact Shepard interpolation for independent scalp samples.
## All positions and normals are neutral, in body mesh-local space. Labels
## identify compatible authored flow (profile, group, attachment, etc.).
## Parent is the canonical nearest root, not a weighting bias. The same
## query inside a label has the same stencil whichever tied parent is used.
const MAX_ROOTS: int = 768
const MAX_NEIGHBORS: int = 6
const SUPPORT_M: float = 0.025
const SUPPORT_SQUARED: float = SUPPORT_M*SUPPORT_M
const CANDIDATE_RADIUS_M: float = 2.0*SUPPORT_M+0.000001
const EXACT_SQUARED: float = 0.000000000001
const NORMAL_FULL_DOT: float = 0.85

var _positions := PackedVector3Array()
var _normals := PackedVector3Array()
var _labels: Array[int] = []
var _candidates: Array[PackedInt32Array] = []


## Complete integer labels are required, one per root ID. Invalid
## configuration leaves the previous field intact. Small fixtures are
## accepted; production arrays contain all 768 canonical roots.
func configure(neutral_positions: PackedVector3Array, neutral_normals: PackedVector3Array, labels: Dictionary) -> bool:
	var count: int = neutral_positions.size()
	if count<1 or count>MAX_ROOTS or neutral_normals.size()!=count or labels.size()!=count:
		return false
	var normalized := PackedVector3Array()
	normalized.resize(count)
	var partition: Array[int] = []
	partition.resize(count)
	for key: Variant in labels:
		if not key is int or key<0 or key>=count or not labels[key] is int:
			return false
		partition[key] = labels[key]
	var grid: Dictionary = {}
	for id: int in count:
		var point: Vector3 = neutral_positions[id]
		var normal: Vector3 = neutral_normals[id]
		if not point.is_finite() or not _valid_normal(normal):
			return false
		normalized[id] = normal.normalized()
		var cell: Vector3i = _cell(point)
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(id)
	var candidates: Array[PackedInt32Array] = []
	candidates.resize(count)
	var radius_squared: float = CANDIDATE_RADIUS_M*CANDIDATE_RADIUS_M
	for id: int in count:
		var point: Vector3 = neutral_positions[id]
		var cell: Vector3i = _cell(point)
		var neighbors := PackedInt32Array()
		for x: int in range(-1,2):
			for y: int in range(-1,2):
				for z: int in range(-1,2):
					for other: int in grid.get(cell+Vector3i(x,y,z),[]):
						var distance: float = point.distance_squared_to(neutral_positions[other])
						if other!=id and distance<=EXACT_SQUARED:
							# Ambiguous guide identity at the same position.
							return false
						if partition[other]==partition[id] and distance<=radius_squared:
							neighbors.append(other)
		neighbors.sort()
		candidates[id] = neighbors
	_positions = neutral_positions.duplicate()
	_normals = normalized
	_labels = partition
	_candidates = candidates
	return true


static func _cell(point: Vector3) -> Vector3i:
	return Vector3i(floori(point.x/CANDIDATE_RADIUS_M),floori(point.y/CANDIDATE_RADIUS_M),floori(point.z/CANDIDATE_RADIUS_M))


static func _valid_normal(normal: Vector3) -> bool:
	var length_squared: float = normal.length_squared()
	return normal.is_finite() and is_finite(length_squared) and length_squared>0.000000000001


## Returns at most six normalized positive weights. Empty means the query
## is invalid or its claimed parent cannot participate. A parent within
## SUPPORT_M guarantees its precomputed 2R neighborhood contains every
## same-label candidate in the query's R-ball (triangle inequality).
func weights(root: Vector3, normal: Vector3, parent: int) -> Dictionary:
	if parent<0 or parent>=_positions.size() or not root.is_finite() or not _valid_normal(normal):
		return {}
	var parent_distance: float = root.distance_squared_to(_positions[parent])
	if parent_distance>=SUPPORT_SQUARED:
		return {}
	var direction: Vector3 = normal.normalized()
	if direction.dot(_normals[parent])<=0.0:
		return {}
	# Interpolatory rather than averaging away a guide at its exact root.
	if parent_distance==0.0:
		return {parent:1.0}
	var nearest := PackedInt32Array()
	var distances := PackedFloat64Array()
	nearest.resize(MAX_NEIGHBORS+1)
	distances.resize(MAX_NEIGHBORS+1)
	var count: int = 0
	var last: int = MAX_NEIGHBORS
	var ids: PackedInt32Array = _candidates[parent]
	for id: int in ids:
		var distance: float = root.distance_squared_to(_positions[id])
		if distance>=SUPPORT_SQUARED:
			continue
		if distance==0.0:
			# The caller supplied a different parent for an exact guide root.
			return {}
		if count==MAX_NEIGHBORS+1 and (distance>distances[last] or (distance==distances[last] and id>nearest[last])):
			continue
		var slot: int = mini(count,last)
		while slot>0 and (distance<distances[slot-1] or (distance==distances[slot-1] and id<nearest[slot-1])):
			nearest[slot] = nearest[slot-1]
			distances[slot] = distances[slot-1]
			slot -= 1
		nearest[slot] = id
		distances[slot] = distance
		count = mini(count+1,MAX_NEIGHBORS+1)
	if count==0:
		return {}
	# Ordinary top-K truncation jumps when the Kth and K+1th roots swap.
	# Use the (K+1)th distance as a continuous adaptive support radius:
	# both exchanging roots have zero influence at their equality surface.
	var cutoff: float = SUPPORT_SQUARED if count<=MAX_NEIGHBORS else distances[last]
	var minimum: float = distances[0]
	var result: Dictionary = {}
	var sum: float = 0.0
	for slot: int in mini(count,MAX_NEIGHBORS):
		var id: int = nearest[slot]
		var radial: float = maxf(0.0,1.0-distances[slot]/cutoff)
		var alignment: float = smoothstep(0.0,NORMAL_FULL_DOT,direction.dot(_normals[id]))
		var weight: float = radial*radial*(minimum/distances[slot])*alignment
		if weight>0.0:
			result[id] = weight
			sum += weight
	if sum<=0.0:
		# Degenerate >=7-way exact distance tie at the nearest radius.
		# A finite capped stencil cannot keep all tied roots; retain parent.
		return {parent:1.0}
	if not result.has(parent):
		# Non-nearest or incompatible parent outside the effective stencil.
		return {}
	for id: int in result:
		result[id] /= sum
	return result
