extends "res://labs/construction_lab/construction_world_p015.gd"

## Experimental B.2 world adapter (axis-2m contract V2 + pilot kit).
##
## Keeps the P0.1.5 placement, anchors, collisions and logical sizes. Produced
## B.2 profiles use static GLB visuals at nominal size; the V2 envelope is
## completed by visual-only technical overlays:
## - exposed floor/foundation sides receive the 0.11 m B.2 rim GLB (no collision);
## - post-free perpendicular wall junctions receive the 0.14 x 0.14 x 2.50 m
##   corner trim GLB, hiding wall overlap and outer-corner gaps without
##   trimming static GLBs;
## - provisional profiles (door/window/half/stair/opening/small floor) keep the
##   P0.1.5 procedural kit and its existing edge extension behavior;
## - all B.2 materials are replaced by the shared five-material library.

const MaterialLibrary = preload("res://labs/construction_lab/construction_material_library_b2.gd")
const MODEL_CORNER_TRIM := "res://assets/environment/construction/b2/glb/ostravon-b2-corner-trim-a-v1.glb"
const MODEL_RIM_FLOOR := "res://assets/environment/construction/b2/glb/ostravon-b2-rim-floor-a-v1.glb"
const MODEL_RIM_FOUNDATION := "res://assets/environment/construction/b2/glb/ostravon-b2-rim-foundation-a-v1.glb"
const RIM_AUTHORED_LENGTH := 2.22
const SAME_LEVEL_TOLERANCE := 0.12

var _b2_materials: ConstructionMaterialLibraryB2
var _b2_corner_nodes: Dictionary = {}
var _b2_rim_nodes: Dictionary = {}
var _b2_rim_signatures: Dictionary = {}


func _material_library() -> ConstructionMaterialLibraryB2:
	if _b2_materials == null:
		_b2_materials = MaterialLibrary.new()
	return _b2_materials


func apply_b2_materials(node: Node3D) -> void:
	if node == null:
		return
	_material_library().apply_to(node)


func b2_material_stats() -> Dictionary:
	return _material_library().get_stats()


func b2_overlay_counts() -> Dictionary:
	var rim_count := 0
	for nodes: Variant in _b2_rim_nodes.values():
		if nodes is Array:
			rim_count += (nodes as Array).size()
	return {"corner_trims": _b2_corner_nodes.size(), "rim_pieces": rim_count,
		"rim_tiles": _b2_rim_nodes.size()}


func add_piece_node(uid: int, profile_id: String, transform_value: Transform3D) -> StaticBody3D:
	var body := super.add_piece_node(uid, profile_id, transform_value)
	if body != null:
		apply_b2_materials(body)
	return body


func _refresh_wall_visual_joints() -> void:
	if catalog == null or state == null:
		return
	_refresh_b2_corner_trims()
	_refresh_perimeter_extensions()


func _refresh_b2_corner_trims() -> void:
	var walls: Array[Dictionary] = []
	var posts: Array[Dictionary] = []
	for piece: Dictionary in state.pieces():
		var profile := catalog.profile(str(piece.get("profile_id", "")))
		var role := str(profile.get("role", ""))
		var transform_value: Transform3D = piece["transform"]
		if WALL_LIKE_ROLES.has(role):
			walls.append({
				"uid": int(piece.get("uid", 0)),
				"profile": profile,
				"transform": transform_value,
				"size": ConstructionPieceFactory.profile_size(profile),
				"aligned_x": absf(transform_value.basis.x.x) >= absf(transform_value.basis.x.z),
			})
		elif role == "post":
			posts.append({
				"transform": transform_value,
				"size": ConstructionPieceFactory.profile_size(profile),
			})
	var desired: Dictionary = {}
	for wall: Dictionary in walls:
		var transform_value: Transform3D = wall["transform"]
		var size: Vector3 = wall["size"]
		for end_index in range(2):
			var end_sign := -1.0 if end_index == 0 else 1.0
			var base_point: Vector3 = transform_value * Vector3(end_sign * size.x * 0.5, 0.0, 0.0)
			var middle_point: Vector3 = transform_value * Vector3(
				end_sign * size.x * 0.5, size.y * 0.5, 0.0)
			if _point_covered_by_post(middle_point, posts):
				continue
			var perpendicular := false
			for other: Dictionary in walls:
				if int(other["uid"]) == int(wall["uid"]):
					continue
				if bool(other["aligned_x"]) == bool(wall["aligned_x"]):
					continue
				var other_transform: Transform3D = other["transform"]
				if absf(other_transform.origin.y - transform_value.origin.y) > SAME_LEVEL_TOLERANCE:
					continue
				if _point_in_wall_footprint(other["profile"], other_transform,
						middle_point, WALL_ENDPOINT_MARGIN):
					perpendicular = true
					break
			if perpendicular:
				var key := _node_key(base_point)
				desired[key] = base_point
	for key: String in _b2_corner_nodes.keys():
		if not desired.has(key):
			var existing: Node3D = _b2_corner_nodes[key]
			if existing != null and is_instance_valid(existing):
				existing.queue_free()
			_b2_corner_nodes.erase(key)
	for key: String in desired.keys():
		if _b2_corner_nodes.has(key):
			continue
		var point: Vector3 = desired[key]
		var node := _instantiate_b2_model(MODEL_CORNER_TRIM, "B2CornerTrim")
		if node == null:
			continue
		node.position = point
		add_child(node)
		apply_b2_materials(node)
		_b2_corner_nodes[key] = node


func _refresh_perimeter_extensions() -> void:
	var all_pieces: Array[Dictionary] = []
	for piece: Dictionary in state.pieces():
		var profile := catalog.profile(str(piece.get("profile_id", "")))
		var extension := float(profile.get("perimeter_extension", 0.0))
		if extension <= 0.0:
			continue
		all_pieces.append({
			"uid": int(piece.get("uid", 0)),
			"profile": profile,
			"role": str(profile.get("role", "")),
			"transform": piece["transform"],
			"size": ConstructionPieceFactory.profile_size(profile),
			"extension": extension,
		})
	var active_model_uids: Dictionary = {}
	for piece: Dictionary in all_pieces:
		var profile: Dictionary = piece["profile"]
		var uid := int(piece["uid"])
		if ConstructionPieceFactory.uses_model(profile):
			active_model_uids[uid] = true
			_update_b2_rims(piece, all_pieces)
		else:
			var extension := _compute_edge_extension(piece, all_pieces)
			_apply_perimeter_extension(uid, profile, extension)
	for uid: int in _b2_rim_nodes.keys():
		if not active_model_uids.has(uid):
			_free_b2_rim_nodes(uid)


func _compute_edge_extension(piece: Dictionary, all_pieces: Array[Dictionary]) -> Vector4:
	var extension := Vector4.ZERO
	var amount := float(piece["extension"])
	var size: Vector3 = piece["size"]
	var family := _neighbor_family(str(piece["role"]))
	if not _has_neighbor_on_side(piece, all_pieces, family, Vector3.RIGHT, size.x * 0.5):
		extension.x = amount
	if not _has_neighbor_on_side(piece, all_pieces, family, Vector3.LEFT, size.x * 0.5):
		extension.y = amount
	if not _has_neighbor_on_side(piece, all_pieces, family, Vector3.BACK, size.z * 0.5):
		extension.z = amount
	if not _has_neighbor_on_side(piece, all_pieces, family, Vector3.FORWARD, size.z * 0.5):
		extension.w = amount
	return extension


func _update_b2_rims(piece: Dictionary, all_pieces: Array[Dictionary]) -> void:
	var uid := int(piece["uid"])
	var extension := _compute_edge_extension(piece, all_pieces)
	var signature := "%.3f,%.3f,%.3f,%.3f" % [extension.x, extension.y, extension.z, extension.w]
	if str(_b2_rim_signatures.get(uid, "")) == signature:
		return
	_free_b2_rim_nodes(uid)
	_b2_rim_signatures[uid] = signature
	var role := str(piece["role"])
	var model_path := MODEL_RIM_FLOOR if role == "floor" else MODEL_RIM_FOUNDATION
	if role != "floor" and role != "foundation":
		return
	var size: Vector3 = piece["size"]
	var piece_transform: Transform3D = piece["transform"]
	var nodes: Array[Node3D] = []
	if extension.x > 0.0:
		nodes.append(_spawn_rim(model_path, piece_transform,
			_b2_rim_transform_x(size, extension, 1.0)))
	if extension.y > 0.0:
		nodes.append(_spawn_rim(model_path, piece_transform,
			_b2_rim_transform_x(size, extension, -1.0)))
	if extension.z > 0.0:
		nodes.append(_spawn_rim(model_path, piece_transform,
			_b2_rim_transform_z(size, extension, 1.0)))
	if extension.w > 0.0:
		nodes.append(_spawn_rim(model_path, piece_transform,
			_b2_rim_transform_z(size, extension, -1.0)))
	var valid_nodes: Array[Node3D] = []
	for node: Node3D in nodes:
		if node != null:
			valid_nodes.append(node)
	_b2_rim_nodes[uid] = valid_nodes


func _b2_rim_transform_x(size: Vector3, extension: Vector4, side: float) -> Transform3D:
	# Rim mesh: X width 0.11, Y height, Z length 2.22 (authored max).
	var length_z := size.z + extension.z + extension.w
	var scale_z := length_z / RIM_AUTHORED_LENGTH
	var offset_x := side * (size.x * 0.5 + (extension.x if side > 0.0 else extension.y) * 0.5)
	var offset_z := (extension.z - extension.w) * 0.5
	var rotation := Basis.IDENTITY if side > 0.0 else Basis(Vector3.UP, PI)
	return Transform3D(rotation * Basis.from_scale(Vector3(1.0, 1.0, scale_z)),
		Vector3(offset_x, 0.0, offset_z))


func _b2_rim_transform_z(size: Vector3, extension: Vector4, side: float) -> Transform3D:
	# Z-side rims own the nominal 2.00 m length; X-side rims own the corners.
	var scale_z := size.x / RIM_AUTHORED_LENGTH
	var offset_z := side * (size.z * 0.5 + (extension.z if side > 0.0 else extension.w) * 0.5)
	var rotation := Basis(Vector3.UP, PI * 0.5)
	return Transform3D(rotation * Basis.from_scale(Vector3(1.0, 1.0, scale_z)),
		Vector3(0.0, 0.0, offset_z))


func _spawn_rim(model_path: String, piece_transform: Transform3D,
		local_transform: Transform3D) -> Node3D:
	var node := _instantiate_b2_model(model_path, "B2ExposedRim")
	if node == null:
		return null
	add_child(node)
	node.transform = piece_transform * local_transform
	apply_b2_materials(node)
	return node


func _free_b2_rim_nodes(uid: int) -> void:
	var existing: Variant = _b2_rim_nodes.get(uid, null)
	if existing is Array:
		for node: Variant in existing as Array:
			if node is Node3D and is_instance_valid(node as Node3D):
				(node as Node3D).queue_free()
	_b2_rim_nodes.erase(uid)
	_b2_rim_signatures.erase(uid)


func _instantiate_b2_model(model_path: String, node_name: String) -> Node3D:
	if not ResourceLoader.exists(model_path):
		return null
	var packed := load(model_path) as PackedScene
	if packed == null:
		return null
	var instance := packed.instantiate()
	if not instance is Node3D:
		if instance != null:
			instance.free()
		return null
	var node := instance as Node3D
	node.name = node_name
	return node


func _node_key(point: Vector3) -> String:
	return "%.3f|%.3f|%.3f" % [point.x, point.y, point.z]
