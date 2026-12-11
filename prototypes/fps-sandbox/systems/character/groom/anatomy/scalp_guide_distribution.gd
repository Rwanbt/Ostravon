extends RefCounted
## Deterministic nested farthest-point sampling of immutable canonical IDs.
## Euclidean distance on the root cloud is a coverage proxy, not geodesic.
const MAX_ROOTS: int = 768

static func select(positions: PackedVector3Array, count: int) -> Array[int]:
	var ids: Array[int] = []
	if positions.is_empty() or positions.size()>MAX_ROOTS or count<1 or count>positions.size():
		return ids
	var top: int = 0
	for id: int in positions.size():
		if not positions[id].is_finite():
			return []
		if positions[id].y>positions[top].y:
			top = id
	var distance := PackedFloat64Array()
	distance.resize(positions.size())
	distance.fill(INF)
	var next: int = top
	for index: int in count:
		ids.append(next)
		var point: Vector3 = positions[next]
		distance[next] = -1.0
		var farthest: int = -1
		var maximum: float = -1.0
		for id: int in positions.size():
			if distance[id]<0.0:
				continue
			distance[id] = minf(distance[id],point.distance_squared_to(positions[id]))
			if distance[id]>maximum:
				maximum = distance[id]
				farthest = id
		next = farthest
		if index<count-1 and next<0:
			return []
	return ids
