class_name ConstructionWorld
extends Node3D

## Physics adapter for the Construction Lab.
##
## The world owns static lab geometry (ground and two obstacles), ray-based
## aiming, collision validation and the mapping uid -> placed body. It keeps
## all physics queries in one place so the placement solver stays pure.

const WORLD_COLLISION_LAYER: int = ConstructionLayers.WORLD
const PIECES_COLLISION_LAYER: int = ConstructionLayers.CONSTRUCTIONS
const QUERY_MASK: int = WORLD_COLLISION_LAYER | PIECES_COLLISION_LAYER
const COLLISION_SHRINK_MARGIN: float = 0.02
# Modular joints (wall corners, post/wall and beam/post overlaps) interpenetrate
# slightly; only non-joint piece overlaps remain placement collisions.
const SHELL_ROLES: Array[String] = ["post", "wall", "half_wall", "beam"]
const SUPPORT_ROLES: Array[String] = ["foundation", "floor", "small_floor"]
const GROUND_SIZE := Vector3(30.0, 0.2, 30.0)
# Obstacles sit at the edge of the build area so the central 2 m / 1 m modular
# platform stays free for assembly tests.
const OBSTACLES: Array[Dictionary] = [
	{
		"name": "ObstacleA",
		"position": Vector3(7.5, 0.5, -3.0),
		"size": Vector3(1.2, 1.0, 1.2),
		"color": Color(0.42, 0.36, 0.32),
	},
	{
		"name": "ObstacleB",
		"position": Vector3(-7.5, 0.4, -3.0),
		"size": Vector3(0.8, 0.8, 0.8),
		"color": Color(0.36, 0.38, 0.44),
	},
]

var catalog: ConstructionCatalog
var state: ConstructionState

var _pieces_by_uid: Dictionary[int, StaticBody3D] = {}
var _environment_built: bool = false
var _hovered_uid: int = 0


func setup(new_catalog: ConstructionCatalog, new_state: ConstructionState) -> void:
	catalog = new_catalog
	state = new_state


func build_environment() -> void:
	if _environment_built:
		return
	_environment_built = true
	var ground := _add_static_box("Ground", Vector3(0.0, -GROUND_SIZE.y * 0.5, 0.0),
		GROUND_SIZE, Color(0.38, 0.45, 0.34), "ground")
	ground.set_meta("construction_surface", "ground")
	for definition: Dictionary in OBSTACLES:
		var obstacle := _add_static_box(
			str(definition["name"]),
			definition["position"],
			definition["size"],
			definition["color"],
			"obstacle"
		)
		obstacle.set_meta("construction_surface", "obstacle")


func raycast(origin: Vector3, direction: Vector3, max_distance: float = 100.0, exclude: Array[RID] = []) -> Dictionary:
	if not is_inside_tree() or direction.length_squared() < 0.000001:
		return {"valid": false}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {"valid": false}
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction.normalized() * max_distance, QUERY_MASK, exclude)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.hit_from_inside = false
	var result := space.intersect_ray(query)
	if result.is_empty():
		return {"valid": false}
	var collider := result["collider"] as Node
	var surface := "obstacle"
	var piece_uid := 0
	if collider != null:
		surface = str(collider.get_meta("construction_surface", "obstacle"))
		piece_uid = int(collider.get_meta("piece_uid", 0))
	return {
		"valid": true,
		"point": result["position"],
		"normal": result["normal"],
		"distance": origin.distance_to(result["position"]),
		"surface": surface,
		"piece_uid": piece_uid,
		"collider": collider,
	}


func evaluate(
	profile_id: String,
	origin: Vector3,
	direction: Vector3,
	yaw_steps: int = 0,
	max_distance: float = 100.0,
	mode: String = ConstructionPlacement.MODE_SMART,
	options: Dictionary = {}
) -> Dictionary:
	if catalog == null or state == null or not catalog.contains(profile_id):
		return _refusal(profile_id, ConstructionPlacement.INVALID_PROFILE)
	var hit := raycast(origin, direction, max_distance)
	if not bool(hit.get("valid", false)):
		return _refusal(profile_id, ConstructionPlacement.NO_TARGET)
	var solution := ConstructionPlacement.resolve(catalog, state, profile_id, hit,
		yaw_steps, mode, options)
	if not bool(solution.get("ok", false)):
		return solution
	var profile := catalog.profile(profile_id)
	var blocked_reason := placement_block_reason(profile, solution["transform"])
	if not blocked_reason.is_empty():
		solution["ok"] = false
		solution["reason"] = blocked_reason
		solution["blocked"] = true
	return solution


func grid_frame(point: Vector3, options: Dictionary = {}) -> Dictionary:
	return ConstructionPlacement.grid_frame_for(catalog, state, point, options)


func is_blocked(profile: Dictionary, candidate: Transform3D) -> bool:
	return not placement_block_reason(profile, candidate).is_empty()


func placement_block_reason(profile: Dictionary, candidate: Transform3D) -> String:
	if not is_inside_tree():
		return ConstructionPlacement.COLLISION
	var space := get_world_3d().direct_space_state
	if space == null:
		return ConstructionPlacement.COLLISION
	if not _overlap_hits(space, profile, candidate, WORLD_COLLISION_LAYER).is_empty():
		return ConstructionPlacement.COLLISION
	var candidate_role := str(profile.get("role", ""))
	for hit: Dictionary in _overlap_hits(space, profile, candidate, PIECES_COLLISION_LAYER):
		var collider := hit.get("collider") as Node
		if collider == null:
			continue
		var existing_profile := catalog.profile(str(collider.get_meta("profile_id", "")))
		if not _joint_overlap_allowed(candidate_role, str(existing_profile.get("role", ""))):
			return ConstructionPlacement.COLLISION
	return ""


func _joint_overlap_allowed(candidate_role: String, existing_role: String) -> bool:
	if SHELL_ROLES.has(candidate_role) and SHELL_ROLES.has(existing_role):
		return true
	if candidate_role == "post" and SUPPORT_ROLES.has(existing_role):
		return true
	if existing_role == "post" and SUPPORT_ROLES.has(candidate_role):
		return true
	return false


func _overlap_hits(space: PhysicsDirectSpaceState3D, profile: Dictionary,
		candidate: Transform3D, mask: int) -> Array[Dictionary]:
	var size := ConstructionPieceFactory.profile_size(profile)
	# Shrinking separates legitimate face contact from a real interpenetration.
	var queried_size := Vector3(
		maxf(0.02, size.x - COLLISION_SHRINK_MARGIN * 2.0),
		maxf(0.02, size.y - COLLISION_SHRINK_MARGIN * 2.0),
		maxf(0.02, size.z - COLLISION_SHRINK_MARGIN * 2.0)
	)
	var shape := BoxShape3D.new()
	shape.size = queried_size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(candidate.basis, candidate * Vector3(0.0, size.y * 0.5, 0.0))
	query.collision_mask = mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var hits: Array[Dictionary] = []
	for result: Dictionary in space.intersect_shape(query, 16):
		hits.append(result)
	return hits


func try_place(
	profile_id: String,
	origin: Vector3,
	direction: Vector3,
	yaw_steps: int = 0,
	max_distance: float = 100.0,
	mode: String = ConstructionPlacement.MODE_SMART,
	options: Dictionary = {}
) -> Dictionary:
	var solution := evaluate(profile_id, origin, direction, yaw_steps, max_distance,
		mode, options)
	if not bool(solution.get("ok", false)):
		return solution
	var placed := state.place(profile_id, solution["transform"])
	if not bool(placed.get("ok", false)):
		return placed
	var uid := int(placed["uid"])
	add_piece_node(uid, profile_id, solution["transform"])
	solution["uid"] = uid
	solution["piece"] = placed["piece"]
	solution["state_revision"] = placed["revision"]
	return solution


func add_piece_node(uid: int, profile_id: String, transform_value: Transform3D) -> StaticBody3D:
	var profile := catalog.profile(profile_id)
	var body := ConstructionPieceFactory.build_body(profile)
	body.name = "Piece_%d" % uid
	body.set_meta("construction_surface", "piece")
	body.set_meta("piece_uid", uid)
	body.set_meta("profile_id", profile_id)
	body.transform = transform_value
	add_child(body)
	_pieces_by_uid[uid] = body
	return body


func remove_piece_node(uid: int) -> void:
	var body: StaticBody3D = _pieces_by_uid.get(uid)
	if body == null:
		return
	if _hovered_uid == uid:
		_hovered_uid = 0
	_pieces_by_uid.erase(uid)
	remove_child(body)
	body.queue_free()


func set_hovered_piece(uid: int) -> void:
	if uid == _hovered_uid:
		return
	if _hovered_uid != 0:
		var previous: Node3D = _pieces_by_uid.get(_hovered_uid)
		if previous != null and is_instance_valid(previous):
			ConstructionPieceFactory.set_highlighted(previous, false)
	_hovered_uid = 0
	if uid != 0:
		var current: Node3D = _pieces_by_uid.get(uid)
		if current != null and is_instance_valid(current):
			ConstructionPieceFactory.set_highlighted(current, true)
			_hovered_uid = uid


func hovered_piece_uid() -> int:
	return _hovered_uid


func try_dismantle(uid: int) -> Dictionary:
	var removed := state.dismantle(uid)
	if not bool(removed.get("ok", false)):
		return removed
	remove_piece_node(uid)
	return removed


func try_dismantle_aimed(origin: Vector3, direction: Vector3, max_distance: float = 100.0) -> Dictionary:
	var hit := raycast(origin, direction, max_distance)
	if not bool(hit.get("valid", false)):
		return {"ok": false, "reason": ConstructionPlacement.NO_TARGET}
	if str(hit.get("surface", "")) != "piece":
		return {"ok": false, "reason": "NOT_A_PIECE"}
	return try_dismantle(int(hit.get("piece_uid", 0)))


func piece_node(uid: int) -> Node3D:
	return _pieces_by_uid.get(uid)


func piece_node_count() -> int:
	return _pieces_by_uid.size()


func _add_static_box(
	node_name: String,
	position: Vector3,
	size: Vector3,
	color: Color,
	_surface: String
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = position
	body.collision_layer = WORLD_COLLISION_LAYER
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	add_child(body)
	return body


func _refusal(profile_id: String, reason: String) -> Dictionary:
	return {
		"ok": false,
		"reason": reason,
		"profile_id": profile_id,
		"has_transform": false,
		"transform": Transform3D.IDENTITY,
	}
