class_name ArenaRespawnManager
extends RefCounted

const ARENA_HALF_EXTENT := Vector2(18.5, 13.5)
const ATTEMPTS := 46
const MIN_DISTANCE := 2.5
const PREFERRED_DISTANCE := 8.0
const HISTORY_LIMIT := 3
const VIEW_HALF_ANGLE := 55.0
const SPAWN_CLEARANCE := 0.05
const ROOF_HEIGHT := 3.2

var random := RandomNumberGenerator.new()
var _history: Dictionary[int, Array] = {}


func _init() -> void:
	random.randomize()


func choose_spawn(state: ArenaDuelState, enemies: Array[ArenaDuelState],
		safe_random_spawn: bool = true, allies: Array[ArenaDuelState] = [],
		candidate_filter: Callable = Callable()) -> Variant:
	var body := state.get_body()
	var space := body.get_world_3d().direct_space_state
	var history: Array = _history.get(state.get_instance_id(), [])
	var ground_exclusions: Array[RID] = [body.get_rid()]
	var alive: Array[ArenaDuelState] = []
	var occupied: Array[ArenaDuelState] = []
	for actor: ArenaDuelState in enemies + allies:
		if not is_instance_valid(actor) or actor == state:
			continue
		ground_exclusions.append(actor.get_body().get_rid())
		if actor.health > 0.0 and not occupied.has(actor):
			occupied.append(actor)
			if enemies.has(actor):
				alive.append(actor)
	var pads := body.get_tree().get_nodes_in_group(ArenaJumpPad.GROUP)
	var options: Array[Dictionary] = []
	var initial := state.get_initial_spawn()
	for index in ATTEMPTS:
		var point := initial.origin if index == 0 else _sample_point(index)
		var ground: Variant = _ground_at(space, body, point, ground_exclusions)
		if ground == null or not _is_clear(space, body, ground) or _on_jump_pad(ground, pads):
			continue
		if _nearest_distance(ground, occupied) < MIN_DISTANCE:
			continue
		if not safe_random_spawn and index == 0:
			if not candidate_filter.is_valid() or candidate_filter.call(ground):
				return _remember(state, initial.basis, ground, history)
			continue
		var exposure := _exposure(space, ground, alive, ground_exclusions)
		var distance := _nearest_distance(ground, alive)
		var score := minf(distance, PREFERRED_DISTANCE) + random.randf_range(0.0, 3.0)
		for recent: Vector3 in history:
			score -= maxf(0.0, 5.0 - ground.distance_to(recent))
		options.append({"point": ground, "exposure": exposure, "score": score})
	if options.is_empty():
		return null
	options.sort_custom(_prefer)
	# Evaluate the more expensive navigation check only in ranked order.
	# Surface-only concave collision tests can miss enclosed solid volumes.
	for option: Dictionary in options:
		var selected: Vector3 = option["point"]
		if candidate_filter.is_valid() and not candidate_filter.call(selected):
			continue
		var yaw := random.randf_range(-PI, PI)
		return _remember(state, Basis(Vector3.UP, yaw), selected, history)
	return null


func _sample_point(index: int) -> Vector3:
	# Only the accessible warehouse deck is eligible above ground; both ramps reach it.
	if index >= 40:
		var cell := index - 40
		return Vector3(lerpf(-3.4, 3.4, float(cell % 3) / 2.0), ROOF_HEIGHT,
			-2.0 if cell < 3 else 2.0)
	# A fixed coarse grid provides a bounded fallback when random candidates miss.
	if index >= 25:
		var cell := index - 25
		return Vector3(lerpf(-17.0, 17.0, float(cell % 5) / 4.0), 0.0,
			lerpf(-12.0, 12.0, float(cell / 5) / 2.0))
	return Vector3(random.randf_range(-ARENA_HALF_EXTENT.x, ARENA_HALF_EXTENT.x), 0.0,
		random.randf_range(-ARENA_HALF_EXTENT.y, ARENA_HALF_EXTENT.y))


func _ground_at(space: PhysicsDirectSpaceState3D, body: FpsController,
		point: Vector3, exclusions: Array[RID]) -> Variant:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.8,
		point - Vector3.UP * 0.5, body.collision_mask, exclusions)
	var hit := space.intersect_ray(query)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.9:
		return null
	var support: Vector3 = hit["position"]
	if absf(support.y - point.y) > 0.15:
		return null
	return support + Vector3.UP * SPAWN_CLEARANCE


func _on_jump_pad(point: Vector3, pads: Array[Node]) -> bool:
	for pad: ArenaJumpPad in pads:
		if pad.can_launch(point):
			return true
	return false


func _is_clear(space: PhysicsDirectSpaceState3D, body: FpsController, point: Vector3) -> bool:
	var capsule := CapsuleShape3D.new()
	var current_shape := (body.get_node("Capsule") as CollisionShape3D).shape as CapsuleShape3D
	capsule.radius = current_shape.radius
	capsule.height = body.standing_height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * capsule.height * 0.5)
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	return space.intersect_shape(query, 1).is_empty()


func _nearest_distance(point: Vector3, enemies: Array[ArenaDuelState]) -> float:
	var distance := INF
	for enemy: ArenaDuelState in enemies:
		distance = minf(distance, point.distance_to(enemy.get_body().global_position))
	return distance


func _exposure(space: PhysicsDirectSpaceState3D, point: Vector3,
		enemies: Array[ArenaDuelState], exclusions: Array[RID]) -> int:
	var visible_count := 0
	for enemy: ArenaDuelState in enemies:
		var body := enemy.get_body()
		var camera := body.first_person_camera
		var active_camera := body.get_viewport().get_camera_3d()
		var local_view := active_camera != null and body.is_ancestor_of(active_camera)
		if local_view:
			camera = active_camera
		var eye := camera.global_position
		var forward := -camera.global_basis.z
		for height: float in [0.9, 1.65]:
			var target := point + Vector3.UP * height
			var in_view := camera.is_position_in_frustum(target) if local_view \
				else forward.dot(eye.direction_to(target)) >= cos(deg_to_rad(VIEW_HALF_ANGLE))
			if not in_view:
				continue
			var query := PhysicsRayQueryParameters3D.create(eye, target, 1, exclusions)
			if space.intersect_ray(query).is_empty():
				visible_count += 1
				break
	return visible_count


func _prefer(left: Dictionary, right: Dictionary) -> bool:
	if left["exposure"] != right["exposure"]:
		return left["exposure"] < right["exposure"]
	return left["score"] > right["score"]


func _remember(state: ArenaDuelState, basis: Basis, point: Vector3, history: Array) -> Transform3D:
	history.append(point)
	if history.size() > HISTORY_LIMIT:
		history.pop_front()
	_history[state.get_instance_id()] = history
	return Transform3D(basis, point)
