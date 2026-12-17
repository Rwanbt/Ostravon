extends ConstructionWorld

## Experimental Option B world adapter (axis-grid 2.00 m).
##
## Keeps all P0.1.4 placement, anchors, collision volumes and logical sizes.
## Only presentation changes:
## - exposed foundation/floor edges extend 0.11 m to the outer face of corner
##   posts (visual envelope), shared edges stop on the structural axis;
## - wall corners covered by a post keep their nominal 2.00 m (the 0.11 m end
##   overlap and the perpendicular wall overlap are hidden inside the 0.22 m
##   post);
## - post-free wall corners/T/crosses follow an orientation-priority butt joint:
##   X-aligned walls run through or extend half a thickness at a terminating
##   end; Z-aligned walls stop half a thickness before the X wall face.

const POST_COVER_MARGIN: float = 0.015
const WALL_ENDPOINT_MARGIN: float = 0.02
const NEIGHBOR_PROBE: float = 0.04
const NEIGHBOR_MIN_PROBE: float = 0.005
const NEIGHBOR_EDGE_INSET: float = 0.05
const NEIGHBOR_Y_TOLERANCE: float = 0.2
const FLOOR_FAMILY: Array[String] = ["floor", "small_floor", "floor_opening"]
const FOUNDATION_FAMILY: Array[String] = ["foundation"]


func _refresh_wall_visual_joints() -> void:
	if catalog == null or state == null:
		return
	_refresh_axis_wall_trims()
	_refresh_perimeter_extensions()


func _refresh_axis_wall_trims() -> void:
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
	for wall: Dictionary in walls:
		var trims := Vector2.ZERO
		var transform_value: Transform3D = wall["transform"]
		var size: Vector3 = wall["size"]
		var aligned_x: bool = bool(wall["aligned_x"])
		for end_index in range(2):
			var end_sign := -1.0 if end_index == 0 else 1.0
			var endpoint: Vector3 = transform_value * Vector3(
				end_sign * size.x * 0.5, size.y * 0.5, 0.0)
			if _point_covered_by_post(endpoint, posts):
				continue
			var perpendicular_thickness := _perpendicular_wall_thickness(
				wall, endpoint, walls, not aligned_x)
			if perpendicular_thickness <= 0.0:
				continue
			if aligned_x:
				if not _has_collinear_wall_at(wall, endpoint, walls, true, size):
					trims[end_index] = -perpendicular_thickness * 0.5
			else:
				trims[end_index] = perpendicular_thickness * 0.5
		_apply_wall_visual_trims(int(wall["uid"]), wall["profile"], trims)


func _perpendicular_wall_thickness(wall: Dictionary, endpoint: Vector3,
		walls: Array[Dictionary], want_aligned_x: bool) -> float:
	var thickness := 0.0
	for other: Dictionary in walls:
		if int(other["uid"]) == int(wall["uid"]):
			continue
		if bool(other["aligned_x"]) != want_aligned_x:
			continue
		if _point_in_wall_footprint(other["profile"], other["transform"],
				endpoint, WALL_ENDPOINT_MARGIN):
			var other_size: Vector3 = other["size"]
			thickness = maxf(thickness, other_size.z)
	return thickness


func _has_collinear_wall_at(wall: Dictionary, endpoint: Vector3,
		walls: Array[Dictionary], aligned_x: bool, size: Vector3) -> bool:
	for other: Dictionary in walls:
		if int(other["uid"]) == int(wall["uid"]):
			continue
		if bool(other["aligned_x"]) != aligned_x:
			continue
		var other_transform: Transform3D = other["transform"]
		var other_size: Vector3 = other["size"]
		var local := other_transform.affine_inverse() * endpoint
		# A collinear neighbour sharing this node has its own end at the same
		# endpoint and the same thickness axis; check the end, not the middle.
		if absf(local.x) <= other_size.x * 0.5 + WALL_ENDPOINT_MARGIN \
				and absf(local.x) >= other_size.x * 0.5 - 0.08 \
				and absf(local.z) <= other_size.z * 0.5 + WALL_ENDPOINT_MARGIN:
			return true
	return false


func _point_covered_by_post(point: Vector3, posts: Array[Dictionary]) -> bool:
	for post: Dictionary in posts:
		var post_transform: Transform3D = post["transform"]
		var post_size: Vector3 = post["size"]
		var local := post_transform.affine_inverse() * point
		if absf(local.x) <= post_size.x * 0.5 + POST_COVER_MARGIN \
				and absf(local.z) <= post_size.z * 0.5 + POST_COVER_MARGIN \
				and local.y >= -POST_COVER_MARGIN \
				and local.y <= post_size.y + POST_COVER_MARGIN:
			return true
	return false


func _refresh_perimeter_extensions() -> void:
	var pieces: Array[Dictionary] = []
	for piece: Dictionary in state.pieces():
		var profile := catalog.profile(str(piece.get("profile_id", "")))
		var extension := float(profile.get("perimeter_extension", 0.0))
		if extension <= 0.0:
			continue
		pieces.append({
			"uid": int(piece.get("uid", 0)),
			"profile": profile,
			"role": str(profile.get("role", "")),
			"transform": piece["transform"],
			"size": ConstructionPieceFactory.profile_size(profile),
			"extension": extension,
		})
	for piece: Dictionary in pieces:
		var ext := Vector4.ZERO
		var amount := float(piece["extension"])
		var transform_value: Transform3D = piece["transform"]
		var size: Vector3 = piece["size"]
		var family := _neighbor_family(str(piece["role"]))
		if not _has_neighbor_on_side(piece, pieces, family, Vector3.RIGHT, size.x * 0.5):
			ext.x = amount
		if not _has_neighbor_on_side(piece, pieces, family, Vector3.LEFT, size.x * 0.5):
			ext.y = amount
		if not _has_neighbor_on_side(piece, pieces, family, Vector3.BACK, size.z * 0.5):
			ext.z = amount
		if not _has_neighbor_on_side(piece, pieces, family, Vector3.FORWARD, size.z * 0.5):
			ext.w = amount
		_apply_perimeter_extension(int(piece["uid"]), piece["profile"], ext)


func _neighbor_family(role: String) -> Array[String]:
	if role == "foundation":
		return FOUNDATION_FAMILY
	return FLOOR_FAMILY


func _has_neighbor_on_side(piece: Dictionary, pieces: Array[Dictionary],
		family: Array[String], local_direction: Vector3, half_extent: float) -> bool:
	var transform_value: Transform3D = piece["transform"]
	var size: Vector3 = piece["size"]
	var local_axis := Vector3(local_direction.x, 0.0, local_direction.z)
	# Probe just outside one tile side in the tile's local frame, inset on the
	# perpendicular axis so a diagonal tile touching a single corner never
	# counts as a shared edge.
	var probe_min := Vector2.ZERO
	var probe_max := Vector2.ZERO
	var along := half_extent + NEIGHBOR_MIN_PROBE
	var beyond := half_extent + NEIGHBOR_PROBE
	if absf(local_axis.x) > 0.5:
		var sign_x := signf(local_axis.x)
		probe_min.x = minf(sign_x * along, sign_x * beyond)
		probe_max.x = maxf(sign_x * along, sign_x * beyond)
		probe_min.y = -size.z * 0.5 + NEIGHBOR_EDGE_INSET
		probe_max.y = size.z * 0.5 - NEIGHBOR_EDGE_INSET
	else:
		var sign_z := signf(local_axis.z)
		probe_min.x = -size.x * 0.5 + NEIGHBOR_EDGE_INSET
		probe_max.x = size.x * 0.5 - NEIGHBOR_EDGE_INSET
		probe_min.y = minf(sign_z * along, sign_z * beyond)
		probe_max.y = maxf(sign_z * along, sign_z * beyond)
	var inverse := transform_value.affine_inverse()
	for other: Dictionary in pieces:
		if int(other["uid"]) == int(piece["uid"]) or not family.has(str(other["role"])):
			continue
		var other_transform: Transform3D = other["transform"]
		if absf(other_transform.origin.y - transform_value.origin.y) > NEIGHBOR_Y_TOLERANCE:
			continue
		var other_size: Vector3 = other["size"]
		var minimum := Vector2(INF, INF)
		var maximum := Vector2(-INF, -INF)
		for corner_x: float in [-other_size.x * 0.5, other_size.x * 0.5]:
			for corner_z: float in [-other_size.z * 0.5, other_size.z * 0.5]:
				var world_corner := other_transform * Vector3(corner_x, 0.0, corner_z)
				var local_corner := inverse * world_corner
				minimum.x = minf(minimum.x, local_corner.x)
				minimum.y = minf(minimum.y, local_corner.z)
				maximum.x = maxf(maximum.x, local_corner.x)
				maximum.y = maxf(maximum.y, local_corner.z)
		if maximum.x >= probe_min.x and minimum.x <= probe_max.x \
				and maximum.y >= probe_min.y and minimum.y <= probe_max.y:
			return true
	return false


func _apply_perimeter_extension(uid: int, profile: Dictionary, extension: Vector4) -> void:
	var body: StaticBody3D = _pieces_by_uid.get(uid)
	if body == null:
		return
	var old_extension: Vector4 = body.get_meta("_edge_extension", Vector4(-1.0, -1.0, -1.0, -1.0))
	if old_extension == extension:
		return
	body.set_meta("_edge_extension", extension)
	var old_visual := body.get_node_or_null("Visual")
	if old_visual != null:
		body.remove_child(old_visual)
		old_visual.queue_free()
	var visual := ConstructionPieceFactory.build_visual(profile, {
		"edge_extension": extension,
	})
	body.add_child(visual)
	body.move_child(visual, 0)
	if _hovered_uid == uid:
		ConstructionPieceFactory.set_highlighted(body, true)
