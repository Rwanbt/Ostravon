class_name BotNavigation
extends RefCounted

const STEP := 2.0
const MAX_SLOPE := 0.62
const MAX_CACHED_PATHS := 2048
const MAX_CACHED_SHORTCUTS := 4096
const MAX_PROFILE_SAMPLES := 16384
const MAX_CONNECTOR_DISTANCE := 4.0
const MAX_CONNECTOR_CANDIDATES := 12


class SolidBox:
	var inverse: Transform3D
	var half_size: Vector3
	var bounds: AABB

	func _init(box: CSGBox3D) -> void:
		inverse = box.global_transform.affine_inverse()
		half_size = box.size * 0.5
		bounds = box.global_transform * AABB(-half_size, box.size)

	func contains(point: Vector3) -> bool:
		if not bounds.has_point(point):
			return false
		var p := (inverse * point).abs()
		return p.x < half_size.x and p.y < half_size.y and p.z < half_size.z


var graph := AStar3D.new()
var points: PackedVector3Array = []
var _columns: Dictionary = {}
var _space: PhysicsDirectSpaceState3D
var _clearance := CapsuleShape3D.new()
var _exclude: Array[RID] = []
var _connected: PackedInt32Array = []
## ArenaLab has static world-layer CSG geometry and layer-zero actors.
## Do not enable this cache for moving or destructible world geometry.
var cache_enabled := true
var _static_geometry := false
var _paths: Dictionary = {}
var _shortcuts: Dictionary = {}
var _point_ids: Dictionary = {}
var _elevated: PackedInt32Array = []
var _solid_columns: Dictionary = {}
var _path_hits := 0
var _path_misses := 0
var _shortcut_hits := 0
var _shortcut_misses := 0
## Opt-in wall-clock instrumentation. Nested method totals are inclusive;
## query totals count each actual engine query only once.
var profiling_enabled := false
var _profile_samples: Dictionary = {}
var _profile_queries: Dictionary = {}
var _profile_counts: Dictionary = {}
var _profile_totals: Dictionary = {}
var _profile_maxima: Dictionary = {}
var _query_count := 0
var _profile_query_stack: Array[int] = []
var _profile_total_usec := 0
var _profile_tick_usec: Dictionary = {}
var _profile_tick_truncated := false


func reset_profile() -> void:
	_profile_samples.clear()
	_profile_queries.clear()
	_profile_counts.clear()
	_profile_totals.clear()
	_profile_maxima.clear()
	_profile_tick_usec.clear()
	_profile_tick_truncated = false
	_query_count = 0
	_profile_query_stack.clear()
	_profile_total_usec = 0
	_path_hits = 0
	_path_misses = 0
	_shortcut_hits = 0
	_shortcut_misses = 0


func _begin_profile() -> int:
	if not profiling_enabled:
		return -1
	_profile_query_stack.append(_query_count)
	return Time.get_ticks_usec()


func _end_profile(method: StringName, stamp: int) -> void:
	if stamp < 0:
		return
	var elapsed := Time.get_ticks_usec() - stamp
	var queries_before: int = _profile_query_stack.pop_back()
	if not _profile_samples.has(method):
		_profile_samples[method] = []
	if _profile_samples[method].size() < MAX_PROFILE_SAMPLES:
		_profile_samples[method].append(elapsed)
	_profile_counts[method] = int(_profile_counts.get(method, 0)) + 1
	_profile_totals[method] = int(_profile_totals.get(method, 0)) + elapsed
	_profile_maxima[method] = maxi(int(_profile_maxima.get(method, 0)), elapsed)
	_profile_queries[method] = int(_profile_queries.get(method, 0)) + _query_count - queries_before
	if _profile_query_stack.is_empty():
		_profile_total_usec += elapsed
		var tick := Engine.get_physics_frames()
		if _profile_tick_usec.has(tick) or _profile_tick_usec.size() < MAX_PROFILE_SAMPLES:
			_profile_tick_usec[tick] = int(_profile_tick_usec.get(tick, 0)) + elapsed
		else:
			_profile_tick_truncated = true


func _distribution(values: Array) -> Dictionary:
	if values.is_empty():
		return {"calls": 0, "total_us": 0, "p95_us": 0, "max_us": 0}
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0
	for value: int in sorted:
		total += value
	return {"calls": sorted.size(), "total_us": total,
		"p95_us": sorted[ceili(sorted.size() * 0.95) - 1], "max_us": sorted.back()}


func profile_snapshot() -> Dictionary:
	var methods := {}
	for method: StringName in _profile_samples:
		var summary := _distribution(_profile_samples[method])
		summary["sample_count"] = summary["calls"]
		summary["calls"] = _profile_counts[method]
		summary["total_us"] = _profile_totals[method]
		summary["max_us"] = _profile_maxima[method]
		summary["queries"] = _profile_queries[method]
		methods[method] = summary
	var ticks := _distribution(_profile_tick_usec.values())
	ticks["truncated"] = _profile_tick_truncated
	return {"methods": methods, "queries": _query_count,
		"total_us": _profile_total_usec, "active_ticks": ticks,
		"cache": {"enabled": _use_cache(), "path_hits": _path_hits, "path_misses": _path_misses,
			"shortcut_hits": _shortcut_hits, "shortcut_misses": _shortcut_misses,
			"path_entries": _paths.size(), "shortcut_entries": _shortcuts.size()}}


func _count_query() -> void:
	if profiling_enabled:
		_query_count += 1


func build(body: FpsController) -> void:
	var stamp := _begin_profile()
	_build(body)
	_end_profile(&"build", stamp)


func _build(body: FpsController) -> void:
	# Any topology change requires a fresh build, including cache invalidation.
	_paths.clear()
	_shortcuts.clear()
	_point_ids.clear()
	_elevated.clear()
	_static_geometry = body.get_parent() is ArenaLab and body.collision_layer == 0
	_build_solid_columns(body.get_parent())
	graph.clear()
	points.clear()
	_columns.clear()
	_connected.clear()
	_space = body.get_world_3d().direct_space_state
	_exclude = [body.get_rid()]
	_clearance.radius = 0.39
	_clearance.height = 1.78
	for x in range(-9, 10):
		for z in range(-6, 7):
			_add_column(Vector2i(x, z))
	for key: Vector2i in _columns:
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			for a: int in _columns[key]:
				for b: int in _columns.get(key + offset, []):
					if _walkable(points[a], points[b]):
						graph.connect_points(a, b)
	for index in points.size():
		if not graph.get_point_connections(index).is_empty():
			_connected.append(index)
			_point_ids[points[index]] = index
			if points[index].y >= 2.8:
				_elevated.append(index)


func _use_cache() -> bool:
	return cache_enabled and _static_geometry


## Concave CSG collision is a surface, not a solid-volume overlap query.
## A ray beginning inside a screen can reach the ground and a capsule query
## can incorrectly accept the enclosed graph point. Supplement engine
## collision with the authored, uncombined static boxes of this arena.
func _build_solid_columns(arena: Node) -> void:
	_solid_columns.clear()
	if not arena is ArenaLab:
		return
	for node: Node in arena.find_children("*", "CSGBox3D", true, false):
		var box := node as CSGBox3D
		if not box.use_collision or (box.collision_layer & 1) == 0 or not box.is_root_shape():
			continue
		if not box.find_children("*", "CSGShape3D", false, false).is_empty():
			continue
		var solid := SolidBox.new(box)
		var low := solid.bounds.position
		var high := solid.bounds.end
		for x in range(floori(low.x / STEP), floori(high.x / STEP) + 1):
			for z in range(floori(low.z / STEP), floori(high.z / STEP) + 1):
				var key := Vector2i(x, z)
				if not _solid_columns.has(key):
					_solid_columns[key] = []
				_solid_columns[key].append(solid)


func _inside_solid(point: Vector3) -> bool:
	var key := Vector2i(floori(point.x / STEP), floori(point.z / STEP))
	for solid: SolidBox in _solid_columns.get(key, []):
		if solid.contains(point + Vector3.UP * 0.1) \
				or solid.contains(point + Vector3.UP * 0.92) \
				or solid.contains(point + Vector3.UP * 1.65):
			return true
	return false


## Public spawn predicate for the arena session. Requires a built graph.
## Unlike nearest-point snapping, it verifies the live connector.
func spawn_reachable(point: Vector3) -> bool:
	var stamp := _begin_profile()
	var valid := _reachable_connected(point) >= 0
	_end_profile(&"spawn_reachable", stamp)
	return valid


func _add_column(key: Vector2i) -> void:
	var x := key.x * STEP
	var z := key.y * STEP
	var ids: Array[int] = []
	for high: float in [0.85, 4.0]:
		var low := -0.5 if high < 1.0 else 0.9
		var ground: Variant = _ground(x, z, high, low)
		if ground == null or not _clear(ground):
			continue
		var id := points.size()
		points.append(ground)
		graph.add_point(id, ground)
		ids.append(id)
	if not ids.is_empty():
		_columns[key] = ids


func _ground(x: float, z: float, high: float, low: float) -> Variant:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, high, z),
		Vector3(x, low, z), 1, _exclude)
	_count_query()
	var hit := _space.intersect_ray(query)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.8:
		return null
	return (hit.position as Vector3) + Vector3.UP * 0.04


func _clear(point: Vector3) -> bool:
	if _inside_solid(point):
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _clearance
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.92)
	query.collision_mask = 1
	query.exclude = _exclude
	_count_query()
	return _space.intersect_shape(query, 1).is_empty()


func _walkable(a: Vector3, b: Vector3) -> bool:
	var flat_distance := Vector2(a.x - b.x, a.z - b.z).length()
	if absf(a.y - b.y) > flat_distance * MAX_SLOPE:
		return false
	var samples := maxi(2, ceili(flat_distance / 0.45))
	for index in range(1, samples):
		var p := a.lerp(b, float(index) / samples)
		var ground: Variant = _ground(p.x, p.z, p.y + 0.65, p.y - 0.55)
		if ground == null or absf((ground as Vector3).y - p.y) > 0.5 or not _clear(ground):
			return false
	return true


func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var stamp := _begin_profile()
	var result := _path(from, to)
	_end_profile(&"path", stamp)
	return result


func _path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if points.is_empty():
		return PackedVector3Array()
	var start := _reachable_connected(from)
	var end := _reachable_connected(to)
	if start < 0 or end < 0:
		return PackedVector3Array()
	var key := Vector2i(start, end)
	if _use_cache():
		if _paths.has(key):
			_path_hits += int(profiling_enabled)
			return (_paths[key] as PackedVector3Array).duplicate()
		_path_misses += int(profiling_enabled)
	var route := graph.get_point_path(start, end, false)
	# Remove redundant corners only when the swept standing capsule and support
	# remain valid. Never smooth across a roof edge or through a wall.
	if route.size() < 3:
		_store_path(key, route)
		return route
	var result := PackedVector3Array([route[0]])
	var anchor := 0
	while anchor < route.size() - 1:
		var next := anchor + 1
		for candidate in range(mini(anchor + 3, route.size() - 1), anchor + 1, -1):
			if _static_shortcut(route[anchor], route[candidate]):
				next = candidate
				break
		result.append(route[next])
		anchor = next
	_store_path(key, result)
	return result


func _store_path(key: Vector2i, route: PackedVector3Array) -> void:
	if _use_cache() and _paths.size() < MAX_CACHED_PATHS:
		_paths[key] = route.duplicate()


func _static_shortcut(a: Vector3, b: Vector3) -> bool:
	if not _use_cache():
		return _walkable(a, b)
	# Keep direction: sampling and floating-point rounding can differ on a
	# reversed edge. Cache both failed and successful collision validations.
	var key := Vector2i(_point_ids[a], _point_ids[b])
	if _shortcuts.has(key):
		_shortcut_hits += int(profiling_enabled)
		return _shortcuts[key]
	_shortcut_misses += int(profiling_enabled)
	var valid := _walkable(a, b)
	if _shortcuts.size() < MAX_CACHED_SHORTCUTS:
		_shortcuts[key] = valid
	return valid


func _nearest_connected(point: Vector3) -> int:
	var best := -1
	var distance := INF
	for index: int in _connected:
		var p := points[index]
		var score := Vector2(p.x - point.x, p.z - point.z).length_squared() + 6.0 * pow(p.y - point.y, 2)
		if score < distance:
			distance = score
			best = index
	return best


## Graph endpoints are validated when built; arbitrary actor/target positions
## are not. Prefer the original nearest node when the real connector is
## walkable. Only search bounded nearby alternatives if it is blocked.
func _reachable_connected(point: Vector3) -> int:
	if not point.is_finite() or _inside_solid(point):
		return -1
	var nearest := _nearest_connected(point)
	if nearest < 0:
		return -1
	if _valid_connector(point, points[nearest]):
		return nearest
	var candidates: Array[Vector2] = []
	for index: int in _connected:
		if index == nearest:
			continue
		var p := points[index]
		var flat := Vector2(p.x - point.x, p.z - point.z).length_squared()
		if flat > MAX_CONNECTOR_DISTANCE * MAX_CONNECTOR_DISTANCE or absf(p.y - point.y) > 1.2:
			continue
		candidates.append(Vector2(float(index), flat + 6.0 * pow(p.y - point.y, 2)))
	candidates.sort_custom(func(a: Vector2, b: Vector2): return a.y < b.y or (a.y == b.y and a.x < b.x))
	for i in mini(MAX_CONNECTOR_CANDIDATES, candidates.size()):
		var index := int(candidates[i].x)
		if _valid_connector(point, points[index]):
			return index
	return -1


func _valid_connector(point: Vector3, node: Vector3) -> bool:
	var flat := Vector2(node.x - point.x, node.z - point.z).length()
	if flat < 0.08 and absf(point.y - node.y) < 0.1:
		return true
	if flat > MAX_CONNECTOR_DISTANCE or absf(point.y - node.y) > 1.2:
		return false
	return _walkable(point, node)


func patrol(random: RandomNumberGenerator) -> Vector3:
	if _connected.is_empty():
		return Vector3.ZERO
	return points[_connected[random.randi_range(0, _connected.size() - 1)]]


func tactical_point(body: FpsController, threat: Vector3, flank: int,
		cover: bool, random: RandomNumberGenerator) -> Vector3:
	var stamp := _begin_profile()
	var result := _tactical_point(body, threat, flank, cover, random)
	_end_profile(&"tactical_point", stamp)
	return result


func _tactical_point(body: FpsController, threat: Vector3, flank: int,
		cover: bool, random: RandomNumberGenerator) -> Vector3:
	var candidates: Array[Dictionary] = []
	for i in 24:
		var point := patrol(random)
		var travel := body.global_position.distance_to(point)
		if travel < 2.0 or travel > 14.0:
			continue
		_count_query()
		var exposed := BotPerception.clear_line(body, point + Vector3.UP * 1.25, threat)
		if cover and exposed:
			continue
		var distance := point.distance_to(threat)
		var side := (point - threat).normalized().cross((body.global_position - threat).normalized()).y
		var value := -travel * 0.4 - absf(distance - 7.0) * 0.5
		if cover:
			value += 5.0
		else:
			value += float(flank) * side * 4.0
			value += 1.2 if exposed else 0.0
		candidates.append({"point": point, "score": value})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary): return a.score > b.score)
	for i in mini(5, candidates.size()):
		var point: Vector3 = candidates[i].point
		if not path(body.global_position, point).is_empty():
			return point
	return body.global_position


func safe_direction(body: FpsController, desired: Vector3) -> Vector3:
	var stamp := _begin_profile()
	var result := _safe_direction(body, desired)
	_end_profile(&"safe_direction", stamp)
	return result


func _safe_direction(body: FpsController, desired: Vector3) -> Vector3:
	if desired.length() < 0.01 or not body.is_on_floor():
		return desired
	# Local steering is deliberately conservative: the actual controller owns
	# collision, gravity, parkour and stamina. Keep feet supported when strafing.
	var direction := desired.normalized()
	var start := body.global_position
	for angle: float in [0.0, 35.0, -35.0, 70.0, -70.0]:
		var candidate := direction.rotated(Vector3.UP, deg_to_rad(angle))
		var end := start + candidate * 0.85
		var ground: Variant = _ground(end.x, end.z, start.y + 0.55, start.y - 0.55)
		if ground == null or absf((ground as Vector3).y - start.y) > 0.5:
			continue
		if _walkable(start, ground) and _clear(ground):
			return candidate * desired.length()
	return Vector3.ZERO


## Choose a supported rooftop firing position based only on the last known
## observation, not the live location of a hidden opponent.
func elevated_point(body: FpsController, threat: Vector3, random: RandomNumberGenerator) -> Variant:
	var stamp := _begin_profile()
	var result: Variant = _elevated_point(body, threat, random)
	_end_profile(&"elevated_point", stamp)
	return result


func _elevated_point(body: FpsController, threat: Vector3, random: RandomNumberGenerator) -> Variant:
	var candidates: Array[Dictionary] = []
	var eligible := _elevated if _use_cache() else _connected
	for index: int in eligible:
		var point := points[index]
		if point.y < 2.8 or point.y <= body.global_position.y + 1.0:
			continue
		var distance := point.distance_to(threat)
		if distance < 5.0 or distance > 25.0:
			continue
		_count_query()
		if not BotPerception.clear_line(body, point + Vector3.UP * 1.45, threat):
			continue
		var score := 5.0 - absf(distance - 13.0) * 0.25
		score -= point.distance_to(body.global_position) * 0.12
		score += random.randf_range(0.0, 0.8)
		candidates.append({"point": point, "score": score})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary): return a.score > b.score)
	for i in mini(4, candidates.size()):
		var point: Vector3 = candidates[i].point
		if not path(body.global_position, point).is_empty():
			return point
	return null


## Conservative corridor test before an irreversible dodge or slide jump.
## Supports and standing clearance are checked at each step. The controller
## still owns the collision response and the real airborne trajectory.
func safe_corridor(body: FpsController, direction: Vector3, distance: float) -> bool:
	var stamp := _begin_profile()
	var result := _safe_corridor(body, direction, distance)
	_end_profile(&"safe_corridor", stamp)
	return result


func _safe_corridor(body: FpsController, direction: Vector3, distance: float) -> bool:
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	if flat.is_zero_approx() or distance <= 0.0:
		return false
	var start := body.global_position
	var floor_point: Variant = _ground(start.x, start.z, start.y + 0.25, start.y - 2.2)
	if floor_point == null:
		return false
	var previous: Vector3 = floor_point
	var count := maxi(1, ceili(distance / 0.4))
	for i in range(1, count + 1):
		var point := start + flat * (distance * float(i) / count)
		floor_point = _ground(point.x, point.z, previous.y + 0.35, previous.y - 0.45)
		if floor_point == null:
			return false
		var ground: Vector3 = floor_point
		if absf(ground.y - previous.y) > 0.35 or not _clear(ground):
			return false
		previous = ground
	return true
