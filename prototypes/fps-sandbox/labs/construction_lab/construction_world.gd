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
const COLLISION_SHRINK_MARGIN: float = 0.002
# Modular joints (wall corners, post/wall and beam/post overlaps) interpenetrate
# slightly. The allowance is bounded below by overlap extents/volume so free
# placement cannot bury two structural shells inside each other.
const SHELL_ROLES: Array[String] = ["post", "wall", "half_wall", "beam", "door_frame", "window_wall"]
const WALL_LIKE_ROLES: Array[String] = ["wall", "half_wall", "door_frame", "window_wall"]
const SUPPORT_ROLES: Array[String] = ["foundation", "floor", "small_floor"]
const JOINT_AXIS_TOLERANCE: float = 0.26
const POST_SUPPORT_EDGE_TOLERANCE: float = 0.16
const POST_SUPPORT_MAX_VOLUME: float = 0.02
const SHELL_JOINT_MAX_VOLUME: float = 0.08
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
var _ground_predicate := Callable()


func setup(new_catalog: ConstructionCatalog, new_state: ConstructionState) -> void:
	catalog = new_catalog
	state = new_state


# Optional host hook: unlabelled colliders accepted by the predicate (the solo
# Terrain3D) act as natural ground. Lab geometry keeps its metadata rules.
func set_ground_predicate(predicate: Callable) -> void:
	_ground_predicate = predicate


func is_natural_ground(collider: Object) -> bool:
	return _ground_predicate.is_valid() and bool(_ground_predicate.call(collider))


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


func raycast(origin: Vector3, direction: Vector3, max_distance: float = 100.0, exclude: Array = []) -> Dictionary:
	if not is_inside_tree() or direction.length_squared() < 0.000001:
		return {"valid": false}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {"valid": false}
	# Accept dynamic callers passing an untyped literal array.
	var excluded: Array[RID] = []
	for item: Variant in exclude:
		if item is RID:
			excluded.append(item as RID)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction.normalized() * max_distance, QUERY_MASK, excluded)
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
		if not collider.has_meta("construction_surface") and _ground_predicate.is_valid() \
				and bool(_ground_predicate.call(collider)):
			surface = "ground"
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
	var has_hit := bool(hit.get("valid", false))
	var solution: Dictionary = {}
	if has_hit:
		solution = ConstructionPlacement.resolve(catalog, state, profile_id, hit,
			yaw_steps, mode, options)
	else:
		solution = _refusal(profile_id, ConstructionPlacement.NO_TARGET)
	var profile := catalog.profile(profile_id)
	if bool(solution.get("ok", false)):
		var blocked_reason := placement_block_reason(profile, solution["transform"])
		if blocked_reason.is_empty():
			return solution
		solution["ok"] = false
		solution["reason"] = blocked_reason
		solution["blocked"] = true
	var slot_failure: Dictionary = {}
	if mode != ConstructionPlacement.MODE_FREE and _slot_fallback_allowed(has_hit, solution):
		if has_hit and (str(solution.get("reason", "")) == ConstructionPlacement.NO_COMPATIBLE_ANCHOR
				or str(solution.get("reason", "")) == ConstructionPlacement.NO_ANCHOR_IN_RANGE):
			var occluded := _resolve_occluded_anchor_fallback(profile_id, profile, hit,
				float(hit.get("distance", 0.0)), yaw_steps, mode, options)
			if not occluded.is_empty():
				if bool(occluded.get("ok", false)):
					return occluded
				if slot_failure.is_empty():
					slot_failure = occluded
		var slot_failure_candidate := _resolve_slot_fallback(profile_id, profile, origin,
			direction, max_distance, yaw_steps, mode, options)
		if not slot_failure_candidate.is_empty():
			if bool(slot_failure_candidate.get("ok", false)):
				return slot_failure_candidate
			if slot_failure.is_empty():
				slot_failure = slot_failure_candidate
	if not has_hit:
		if not slot_failure.is_empty():
			return slot_failure
		return solution
	return solution


func _resolve_occluded_anchor_fallback(profile_id: String, profile: Dictionary,
		hit: Dictionary, hit_distance: float, yaw_steps: int, mode: String,
		options: Dictionary) -> Dictionary:
	var hit_point: Vector3 = hit.get("point", Vector3.ZERO)
	var hit_normal := (hit.get("normal", Vector3.UP) as Vector3).normalized()
	var anchors := ConstructionPlacement.find_occluded_anchor_hits(catalog, state,
		profile_id, hit_point, hit_normal)
	if anchors.is_empty():
		return {}
	var blocked: Dictionary = {}
	for anchor: Dictionary in anchors:
		var pseudo_hit := {
			"valid": true,
			"surface": "piece",
			"piece_uid": int(anchor.get("target_uid", 0)),
			"point": anchor.get("anchor_position", Vector3.ZERO),
			"normal": anchor.get("anchor_normal", Vector3.UP),
			"distance": hit_distance,
		}
		var candidate := ConstructionPlacement.resolve(catalog, state, profile_id,
			pseudo_hit, yaw_steps, mode, options)
		if not bool(candidate.get("ok", false)):
			continue
		candidate["occluded_anchor"] = true
		var blocked_reason := placement_block_reason(profile, candidate["transform"])
		if blocked_reason.is_empty():
			return candidate
		if blocked.is_empty():
			candidate["ok"] = false
			candidate["reason"] = blocked_reason
			candidate["blocked"] = true
			blocked = candidate
	return blocked


func _slot_fallback_allowed(has_hit: bool, solution: Dictionary) -> bool:
	if not has_hit:
		return true
	var reason := str(solution.get("reason", ""))
	return reason == ConstructionPlacement.NO_COMPATIBLE_ANCHOR \
		or reason == ConstructionPlacement.NO_ANCHOR_IN_RANGE


func _resolve_slot_fallback(profile_id: String, profile: Dictionary, origin: Vector3,
		direction: Vector3, max_distance: float, yaw_steps: int, mode: String,
		options: Dictionary) -> Dictionary:
	var hits := ConstructionPlacement.find_slot_hits(catalog, state, profile_id, origin,
		direction, max_distance)
	if hits.is_empty():
		return {}
	var blocked: Dictionary = {}
	for slot: Dictionary in hits:
		var pseudo_hit := {
			"valid": true,
			"surface": "piece",
			"piece_uid": int(slot.get("target_uid", 0)),
			"point": slot.get("anchor_position", Vector3.ZERO),
			"normal": slot.get("anchor_normal", Vector3.UP),
			"distance": float(slot.get("ray_distance", 0.0)),
		}
		var candidate := ConstructionPlacement.resolve(catalog, state, profile_id,
			pseudo_hit, yaw_steps, mode, options)
		if not bool(candidate.get("ok", false)):
			continue
		candidate["slot_aim"] = true
		candidate["slot_hit_point"] = slot.get("hit_point", pseudo_hit["point"])
		var blocked_reason := placement_block_reason(profile, candidate["transform"])
		if blocked_reason.is_empty():
			return candidate
		if blocked.is_empty():
			candidate["ok"] = false
			candidate["reason"] = blocked_reason
			candidate["blocked"] = true
			blocked = candidate
	return blocked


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
		var existing_transform := Transform3D.IDENTITY
		if collider is Node3D:
			existing_transform = (collider as Node3D).global_transform
		if not _joint_overlap_allowed(candidate_role, str(existing_profile.get("role", "")),
				profile, candidate, existing_profile, existing_transform):
			return ConstructionPlacement.COLLISION
	return ""


func _joint_overlap_allowed(candidate_role: String, existing_role: String,
		candidate_profile: Dictionary, candidate_transform: Transform3D,
		existing_profile: Dictionary, existing_transform: Transform3D) -> bool:
	var post_support := (candidate_role == "post" and SUPPORT_ROLES.has(existing_role)) \
		or (existing_role == "post" and SUPPORT_ROLES.has(candidate_role))
	if not post_support and (not SHELL_ROLES.has(candidate_role) or not SHELL_ROLES.has(existing_role)):
		return false
	var extents := _aabb_overlap_extents(candidate_profile, candidate_transform,
		existing_profile, existing_transform)
	if post_support:
		var min_horizontal := minf(extents.x, extents.z)
		var volume := extents.x * extents.y * extents.z
		return min_horizontal <= POST_SUPPORT_EDGE_TOLERANCE and volume <= POST_SUPPORT_MAX_VOLUME
	if candidate_role == "beam" or existing_role == "beam":
		return _beam_joint_allowed(candidate_role, existing_role, candidate_profile,
			candidate_transform, existing_profile, existing_transform, extents)
	if candidate_role == "post" and existing_role == "post":
		return false
	var large_axes := 0
	for extent: float in [extents.x, extents.y, extents.z]:
		if extent > JOINT_AXIS_TOLERANCE:
			large_axes += 1
	var volume := extents.x * extents.y * extents.z
	return large_axes <= 1 and volume <= SHELL_JOINT_MAX_VOLUME


func _beam_joint_allowed(candidate_role: String, existing_role: String,
		candidate_profile: Dictionary, candidate_transform: Transform3D,
		existing_profile: Dictionary, existing_transform: Transform3D,
		extents: Vector3) -> bool:
	if candidate_role == "beam" and existing_role == "beam":
		return extents.x <= JOINT_AXIS_TOLERANCE and extents.y <= JOINT_AXIS_TOLERANCE \
			and extents.z <= JOINT_AXIS_TOLERANCE
	var other_role := existing_role if candidate_role == "beam" else candidate_role
	if other_role == "post":
		return extents.x <= JOINT_AXIS_TOLERANCE and extents.y <= JOINT_AXIS_TOLERANCE \
			and extents.z <= JOINT_AXIS_TOLERANCE
	if not WALL_LIKE_ROLES.has(other_role):
		return false
	var beam_profile := candidate_profile if candidate_role == "beam" else existing_profile
	var beam_transform := candidate_transform if candidate_role == "beam" else existing_transform
	var wall_profile := existing_profile if candidate_role == "beam" else candidate_profile
	var wall_transform := existing_transform if candidate_role == "beam" else candidate_transform
	var beam_box := _profile_aabb(beam_profile, beam_transform)
	var wall_box := _profile_aabb(wall_profile, wall_transform)
	var beam_top := beam_box.position.y + beam_box.size.y
	var beam_bottom := beam_box.position.y
	var wall_top := wall_box.position.y + wall_box.size.y
	# A beam on posts at beam level sits in the top plate band of a wall. Only
	# that structural joint band is tolerated; a beam buried in the middle of
	# a wall is still refused.
	if absf(beam_top - wall_top) > JOINT_AXIS_TOLERANCE or beam_bottom < wall_top - 0.34:
		return false
	var localized := extents.x <= JOINT_AXIS_TOLERANCE \
		and extents.y <= JOINT_AXIS_TOLERANCE and extents.z <= JOINT_AXIS_TOLERANCE
	if localized:
		return true
	var beam_axis := beam_transform.basis.x.normalized()
	var wall_axis := wall_transform.basis.x.normalized()
	var parallel := absf(beam_axis.dot(wall_axis)) >= 0.95
	if not parallel or extents.y > JOINT_AXIS_TOLERANCE:
		return false
	if absf(beam_axis.x) >= absf(beam_axis.z):
		return extents.z <= JOINT_AXIS_TOLERANCE
	return extents.x <= JOINT_AXIS_TOLERANCE


func _aabb_overlap_extents(first_profile: Dictionary, first_transform: Transform3D,
		second_profile: Dictionary, second_transform: Transform3D) -> Vector3:
	var first_box := _profile_aabb(first_profile, first_transform)
	var second_box := _profile_aabb(second_profile, second_transform)
	var overlap_min := Vector3(
		maxf(first_box.position.x, second_box.position.x),
		maxf(first_box.position.y, second_box.position.y),
		maxf(first_box.position.z, second_box.position.z)
	)
	var first_end := first_box.position + first_box.size
	var second_end := second_box.position + second_box.size
	var overlap_max := Vector3(
		minf(first_end.x, second_end.x),
		minf(first_end.y, second_end.y),
		minf(first_end.z, second_end.z)
	)
	return Vector3(
		maxf(0.0, overlap_max.x - overlap_min.x),
		maxf(0.0, overlap_max.y - overlap_min.y),
		maxf(0.0, overlap_max.z - overlap_min.z)
	)


func _profile_aabb(profile: Dictionary, transform_value: Transform3D) -> AABB:
	var size := ConstructionPieceFactory.profile_size(profile)
	var half_x := size.x * 0.5
	var half_z := size.z * 0.5
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for x: float in [-half_x, half_x]:
		for y: float in [0.0, size.y]:
			for z: float in [-half_z, half_z]:
				var point := transform_value * Vector3(x, y, z)
				minimum = minimum.min(point)
				maximum = maximum.max(point)
	return AABB(minimum, maximum - minimum)


func _overlap_hits(space: PhysicsDirectSpaceState3D, profile: Dictionary,
		candidate: Transform3D, mask: int) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	for box: Dictionary in ConstructionPieceFactory.collision_boxes(profile):
		var box_size: Vector3 = box["size"]
		# Shrinking separates legitimate face contact from a real interpenetration.
		var queried_size := Vector3(
			maxf(0.02, box_size.x - COLLISION_SHRINK_MARGIN * 2.0),
			maxf(0.02, box_size.y - COLLISION_SHRINK_MARGIN * 2.0),
			maxf(0.02, box_size.z - COLLISION_SHRINK_MARGIN * 2.0)
		)
		var shape := BoxShape3D.new()
		shape.size = queried_size
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(candidate.basis,
			candidate * (box["center"] as Vector3))
		query.collision_mask = mask
		query.collide_with_bodies = true
		query.collide_with_areas = false
		for result: Dictionary in space.intersect_shape(query, 16):
			hits.append(result)
	return hits


func place_for_recipe(profile_id: String, transform_value: Transform3D) -> int:
	if catalog == null or state == null or not catalog.contains(profile_id):
		return 0
	var placed := state.place(profile_id, transform_value)
	if not bool(placed.get("ok", false)):
		return 0
	var uid := int(placed["uid"])
	add_piece_node(uid, profile_id, transform_value)
	return uid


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
	_refresh_wall_visual_joints()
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
	_refresh_wall_visual_joints()


## Visual-only wall joint rule: walls running along world X keep their full
## width; walls running along world Z are trimmed by the X-wall thickness
## where their end meets an X wall. Collisions, anchors and dimensions are
## untouched. This removes overlapping coplanar faces at corners without
## introducing gaps along straight wall runs or depending on piece order.
func _refresh_wall_visual_joints() -> void:
	if catalog == null or state == null:
		return
	var walls: Array[Dictionary] = []
	for piece: Dictionary in state.pieces():
		var profile := catalog.profile(str(piece.get("profile_id", "")))
		var role := str(profile.get("role", ""))
		if not WALL_LIKE_ROLES.has(role):
			continue
		var transform_value: Transform3D = piece["transform"]
		walls.append({
			"uid": int(piece.get("uid", 0)),
			"profile": profile,
			"transform": transform_value,
			"size": ConstructionPieceFactory.profile_size(profile),
			"aligned_x": absf(transform_value.basis.x.x) >= absf(transform_value.basis.x.z),
		})
	for wall: Dictionary in walls:
		var trims := Vector2.ZERO
		if not bool(wall["aligned_x"]):
			var transform_value: Transform3D = wall["transform"]
			var size: Vector3 = wall["size"]
			for end_index in range(2):
				var end_sign := -1.0 if end_index == 0 else 1.0
				var endpoint: Vector3 = transform_value * Vector3(
					end_sign * size.x * 0.5, size.y * 0.5, 0.0)
				var trim := 0.0
				for other: Dictionary in walls:
					if int(other["uid"]) == int(wall["uid"]) or not bool(other["aligned_x"]):
						continue
					var other_size: Vector3 = other["size"]
					if _point_in_wall_footprint(other["profile"], other["transform"],
							endpoint, other_size.z * 0.75):
						trim = maxf(trim, other_size.z)
				trims[end_index] = clampf(trim, 0.0, size.x * 0.4)
		_apply_wall_visual_trims(int(wall["uid"]), wall["profile"], trims)


func _point_in_wall_footprint(profile: Dictionary, transform_value: Transform3D,
		point: Vector3, margin: float) -> bool:
	var size := ConstructionPieceFactory.profile_size(profile)
	var half_x := size.x * 0.5
	var half_z := size.z * 0.5
	var minimum_x := INF
	var maximum_x := -INF
	var minimum_z := INF
	var maximum_z := -INF
	for x: float in [-half_x, half_x]:
		for z: float in [-half_z, half_z]:
			var corner := transform_value * Vector3(x, 0.0, z)
			minimum_x = minf(minimum_x, corner.x)
			maximum_x = maxf(maximum_x, corner.x)
			minimum_z = minf(minimum_z, corner.z)
			maximum_z = maxf(maximum_z, corner.z)
	return point.x >= minimum_x - margin and point.x <= maximum_x + margin \
		and point.z >= minimum_z - margin and point.z <= maximum_z + margin


func _apply_wall_visual_trims(uid: int, profile: Dictionary, trims: Vector2) -> void:
	var body: StaticBody3D = _pieces_by_uid.get(uid)
	if body == null:
		return
	var old_minus := float(body.get_meta("_wall_trim_minus", 0.0))
	var old_plus := float(body.get_meta("_wall_trim_plus", 0.0))
	if is_equal_approx(old_minus, trims.x) and is_equal_approx(old_plus, trims.y):
		return
	body.set_meta("_wall_trim_minus", trims.x)
	body.set_meta("_wall_trim_plus", trims.y)
	var old_visual := body.get_node_or_null("Visual")
	if old_visual != null:
		body.remove_child(old_visual)
		old_visual.queue_free()
	var visual := ConstructionPieceFactory.build_visual(profile, {
		"trim_minus": trims.x,
		"trim_plus": trims.y,
	})
	body.add_child(visual)
	body.move_child(visual, 0)
	if _hovered_uid == uid:
		ConstructionPieceFactory.set_highlighted(body, true)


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
