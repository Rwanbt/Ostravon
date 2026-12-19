class_name ConstructionPlacement
extends RefCounted

## Pure placement solver shared by the three placement modes.
##
## SMART searches compatible anchors near the aimed hit, including direct hits
## on an anchor's rim/end span; GRID aligns ground placement to a local grid
## derived from an existing foundation/floor; FREE disables snapping while
## keeping the profile and collision restrictions. No physics query lives here:
## the caller supplies the aim hit and checks the returned transform for
## collision.

const OK := "OK"
const NO_TARGET := "NO_TARGET"
const OUT_OF_REACH := "OUT_OF_REACH"
const INVALID_PROFILE := "INVALID_PROFILE"
const UNSUPPORTED_SURFACE := "UNSUPPORTED_SURFACE"
const NO_COMPATIBLE_ANCHOR := "NO_COMPATIBLE_ANCHOR"
const NO_ANCHOR_IN_RANGE := "NO_ANCHOR_IN_RANGE"
const COLLISION := "COLLISION"

const MODE_SMART := "SMART"
const MODE_GRID := "GRID"
const MODE_FREE := "FREE"
const MODES: Array[String] = [MODE_SMART, MODE_GRID, MODE_FREE]

# Preferred anchors keep a small hysteresis so the target does not oscillate
# between two close sockets while the aim point moves a few millimetres.
const ANCHOR_HYSTERESIS := 0.35
# Angles above this threshold are on the struck face; grazing hits fall back to
# refusing rather than snapping through the piece, unless the hit lands directly
# on a declared anchor rim/end span.
const MIN_FACE_ALIGNMENT := 0.25
const SPAN_HIT_RADIUS := 0.35
const SUPPORT_ROLES: Array[String] = ["foundation", "floor", "small_floor"]
const WALL_ROLES: Array[String] = ["wall", "half_wall", "door_frame", "window_wall"]
const SLOT_EDGE_TOLERANCE := 0.03
const SLOT_VERTICAL_TOLERANCE := 0.08
const SUPPORT_ORIENTATION_WEIGHT := 4.0
const SUPPORT_COVERAGE_WEIGHT := 8.0
const SUPPORT_CENTER_WEIGHT := 0.05
const OPENING_STAIR_BONUS := 6.0
const COVERAGE_SAMPLES := 7
const POST_FALLBACK_HORIZONTAL_RANGE := 0.6
const POST_FALLBACK_VERTICAL_RANGE := 2.75


static func resolve(
	catalog: ConstructionCatalog,
	state: ConstructionState,
	profile_id: String,
	hit: Dictionary,
	yaw_steps: int,
	mode: String = MODE_SMART,
	options: Dictionary = {}
) -> Dictionary:
	var failure := {
		"ok": false,
		"reason": "",
		"profile_id": profile_id,
		"mode": mode if MODES.has(mode) else MODE_SMART,
		"has_transform": false,
		"transform": Transform3D.IDENTITY,
	}
	if catalog == null or state == null or not catalog.contains(profile_id):
		failure["reason"] = INVALID_PROFILE
		return failure
	if not bool(hit.get("valid", false)):
		failure["reason"] = NO_TARGET
		return failure
	if float(hit.get("distance", 0.0)) > catalog.max_reach():
		failure["reason"] = OUT_OF_REACH
		return failure
	if not MODES.has(mode):
		mode = MODE_SMART
	var profile := catalog.profile(profile_id)
	var free_mode := mode == MODE_FREE
	var step_degrees := catalog.profile_rotation_step_degrees(profile, free_mode)
	var steps := maxi(1, int(round(360.0 / step_degrees)))
	var normalized := posmod(yaw_steps, steps)
	var angle := deg_to_rad(float(normalized) * step_degrees)
	var surface := str(hit.get("surface", ""))
	failure["mode"] = mode
	failure["rotation_step_degrees"] = step_degrees
	if mode == MODE_FREE:
		return _resolve_free(profile, profile_id, hit, surface, normalized, steps,
			angle, step_degrees, failure)
	if surface == "ground":
		if not bool(profile.get("ground_allowed", false)):
			failure["reason"] = UNSUPPORTED_SURFACE
			return failure
		if mode == MODE_GRID:
			return _resolve_grid_ground(catalog, state, profile, profile_id, hit,
				normalized, steps, angle, step_degrees, options, failure)
		return _resolve_smart_ground(profile_id, hit, normalized, steps, angle,
			step_degrees, failure)
	if surface == "piece":
		return _resolve_anchor(catalog, state, profile, profile_id, hit, normalized,
			steps, angle, step_degrees, mode, options, failure)
	failure["reason"] = UNSUPPORTED_SURFACE
	return failure


static func _resolve_smart_ground(profile_id: String, hit: Dictionary, normalized: int,
		steps: int, angle: float, step_degrees: float, failure: Dictionary) -> Dictionary:
	var point: Vector3 = hit.get("point", Vector3.ZERO)
	failure["ok"] = true
	failure["reason"] = OK
	failure["has_transform"] = true
	failure["surface"] = "ground"
	failure["transform"] = Transform3D(Basis(Vector3.UP, angle), point)
	failure["target_kind"] = "ground"
	failure["target_uid"] = 0
	failure["target_anchor"] = ""
	failure["piece_anchor"] = ""
	failure["snap_point"] = point
	failure["rotation_steps"] = normalized
	failure["rotation_total_steps"] = steps
	failure["yaw_degrees"] = float(normalized) * step_degrees
	failure["profile_id"] = profile_id
	return failure


static func _resolve_grid_ground(catalog: ConstructionCatalog, state: ConstructionState,
		profile: Dictionary, profile_id: String, hit: Dictionary, normalized: int,
		steps: int, angle: float, step_degrees: float, options: Dictionary,
		failure: Dictionary) -> Dictionary:
	var point: Vector3 = hit.get("point", Vector3.ZERO)
	var frame := grid_frame_for(catalog, state, point, options)
	var frame_origin: Vector3 = frame["origin"]
	var frame_yaw: float = float(frame["yaw"])
	var step := catalog.grid_step_for(profile)
	var to_local := Basis(Vector3.UP, -frame_yaw)
	var local := to_local * (point - Vector3(frame_origin.x, point.y, frame_origin.z))
	var snapped_x := roundf(local.x / step) * step
	var snapped_z := roundf(local.z / step) * step
	var world_point := Vector3(frame_origin.x, point.y, frame_origin.z) \
		+ Basis(Vector3.UP, frame_yaw) * Vector3(snapped_x, 0.0, snapped_z)
	var total_yaw := frame_yaw + angle
	failure["ok"] = true
	failure["reason"] = OK
	failure["has_transform"] = true
	failure["surface"] = "ground"
	failure["transform"] = Transform3D(Basis(Vector3.UP, total_yaw), world_point)
	failure["target_kind"] = "grid"
	failure["target_uid"] = int(frame.get("source_uid", 0))
	failure["target_anchor"] = ""
	failure["piece_anchor"] = ""
	failure["snap_point"] = world_point
	failure["grid_origin"] = frame_origin
	failure["grid_yaw_degrees"] = rad_to_deg(frame_yaw)
	failure["rotation_steps"] = normalized
	failure["rotation_total_steps"] = steps
	failure["yaw_degrees"] = rad_to_deg(total_yaw)
	failure["profile_id"] = profile_id
	return failure


static func _resolve_free(profile: Dictionary, profile_id: String, hit: Dictionary,
		surface: String, normalized: int, steps: int, angle: float, step_degrees: float,
		failure: Dictionary) -> Dictionary:
	var basis := Basis(Vector3.UP, angle)
	var point: Vector3 = hit.get("point", Vector3.ZERO)
	var normal := (hit.get("normal", Vector3.UP) as Vector3).normalized()
	var target_uid := 0
	var origin := point
	if surface == "ground":
		if not bool(profile.get("ground_allowed", false)):
			failure["reason"] = UNSUPPORTED_SURFACE
			return failure
	elif surface == "piece":
		target_uid = int(hit.get("piece_uid", 0))
		var size := _profile_size(profile)
		var half := size * 0.5
		var contact_distance := absf(normal.dot(basis.x)) * half.x \
			+ absf(normal.dot(basis.y)) * half.y \
			+ absf(normal.dot(basis.z)) * half.z
		var center := point + normal * contact_distance
		origin = center - basis * Vector3(0.0, half.y, 0.0)
	else:
		failure["reason"] = UNSUPPORTED_SURFACE
		return failure
	failure["ok"] = true
	failure["reason"] = OK
	failure["has_transform"] = true
	failure["surface"] = surface
	failure["transform"] = Transform3D(basis, origin)
	failure["target_kind"] = "free"
	failure["target_uid"] = target_uid
	failure["target_anchor"] = ""
	failure["piece_anchor"] = ""
	failure["snap_point"] = point
	failure["rotation_steps"] = normalized
	failure["rotation_total_steps"] = steps
	failure["yaw_degrees"] = float(normalized) * step_degrees
	failure["profile_id"] = profile_id
	return failure


static func _resolve_anchor(
	catalog: ConstructionCatalog,
	state: ConstructionState,
	profile: Dictionary,
	profile_id: String,
	hit: Dictionary,
	normalized: int,
	steps: int,
	angle: float,
	step_degrees: float,
	mode: String,
	options: Dictionary,
	failure: Dictionary
) -> Dictionary:
	var target_uid := int(hit.get("piece_uid", 0))
	if not state.contains(target_uid):
		failure["reason"] = NO_TARGET
		return failure
	var target_piece := state.piece(target_uid)
	var target_profile := catalog.profile(str(target_piece.get("profile_id", "")))
	var target_origin: Transform3D = target_piece["transform"]
	var hit_point: Vector3 = hit.get("point", Vector3.ZERO)
	var hit_normal := (hit.get("normal", Vector3.UP) as Vector3).normalized()
	var candidate_role := str(profile.get("role", ""))
	var target_role := str(target_profile.get("role", ""))

	var compatible: Array[Dictionary] = []
	for raw: Variant in target_profile.get("anchors", []):
		var anchor: Dictionary = raw
		if not _accepts(anchor, candidate_role):
			continue
		if not _has_anchor_accepting(profile, target_role):
			continue
		var local_pos := _to_vector3(anchor.get("position", []))
		var local_normal := _to_vector3(anchor.get("normal", [])).normalized()
		var world_pos: Vector3 = target_origin * local_pos
		var world_normal := (target_origin.basis * local_normal).normalized()
		var span_distance := INF
		if anchor.has("span"):
			span_distance = _distance_to_world_span(hit_point, anchor["span"], target_origin)
		var face_aligned := world_normal.dot(hit_normal) >= MIN_FACE_ALIGNMENT
		var direct_hit := span_distance <= SPAN_HIT_RADIUS
		if not face_aligned and not direct_hit:
			continue
		var candidate_distance := hit_point.distance_to(world_pos)
		if anchor.has("span"):
			candidate_distance = minf(candidate_distance, span_distance)
		var sort_distance := candidate_distance
		# Aiming the top face near a wall end must extend the run sideways
		# instead of stacking vertically on the top_center span; the raw
		# distance stays reported for hysteresis and diagnostics.
		if anchor.has("span") and direct_hit and absf(world_normal.y) < 0.5:
			sort_distance -= SPAN_HIT_RADIUS
		compatible.append({
			"id": str(anchor["id"]),
			"anchor": anchor,
			"position": world_pos,
			"normal": world_normal,
			"distance": candidate_distance,
			"sort_distance": sort_distance,
			"index": compatible.size(),
		})
	var fallback_used := false
	if compatible.is_empty() and candidate_role == "post":
		var fallback := _fallback_post_anchor(catalog, state, hit_point)
		if not fallback.is_empty():
			target_uid = int(fallback["target_uid"])
			target_piece = state.piece(target_uid)
			target_profile = catalog.profile(str(target_piece.get("profile_id", "")))
			target_origin = target_piece["transform"]
			target_role = str(target_profile.get("role", ""))
			compatible.append({
				"id": str(fallback["id"]),
				"anchor": fallback["anchor"],
				"position": fallback["position"],
				"normal": fallback["normal"],
				"distance": float(fallback["distance"]),
				"index": 0,
			})
			fallback_used = true
	if compatible.is_empty():
		failure["reason"] = NO_COMPATIBLE_ANCHOR
		return failure
	compatible.sort_custom(_nearest_anchor)
	var in_range: Array[Dictionary] = []
	for candidate: Dictionary in compatible:
		if float(candidate["distance"]) <= catalog.max_snap_distance():
			in_range.append(candidate)
	if in_range.is_empty():
		failure["reason"] = NO_ANCHOR_IN_RANGE
		return failure
	var selected := _select_candidate(catalog, in_range, target_uid, options)
	var chosen := in_range[selected]
	var target_anchor: Dictionary = chosen["anchor"]
	var candidate_options := _candidate_anchor_options(profile, target_role,
		chosen["normal"], str(target_anchor.get("socket", "")))
	if candidate_options.is_empty():
		failure["reason"] = NO_COMPATIBLE_ANCHOR
		return failure
	var target_position: Vector3 = chosen["position"]
	var candidate_anchor := _choose_candidate_anchor(catalog, state, profile, candidate_options,
		target_anchor, target_origin.basis, target_position, chosen["normal"])
	var aligned_basis := _aligned_basis(target_anchor, target_origin.basis,
		candidate_anchor, chosen["normal"])
	var candidate_pos := _to_vector3(candidate_anchor.get("position", []))
	var aligned_origin := target_position - aligned_basis * candidate_pos
	var pivot_rotation := Basis(Vector3.UP, angle)
	var pivoted := Transform3D(pivot_rotation, target_position - pivot_rotation * target_position) \
		* Transform3D(aligned_basis, aligned_origin)
	failure["ok"] = true
	failure["reason"] = OK
	failure["has_transform"] = true
	failure["surface"] = "piece"
	failure["transform"] = pivoted
	failure["target_kind"] = "anchor"
	failure["target_uid"] = target_uid
	failure["target_profile_id"] = str(target_piece.get("profile_id", ""))
	failure["target_anchor"] = str(chosen["id"])
	failure["piece_anchor"] = str(candidate_anchor["id"])
	failure["snap_point"] = target_position
	failure["snap_distance"] = float(chosen["distance"])
	failure["candidate_count"] = in_range.size()
	failure["candidate_index"] = selected
	failure["candidate_anchor_count"] = candidate_options.size()
	failure["fallback_anchor"] = fallback_used
	failure["rotation_steps"] = normalized
	failure["rotation_total_steps"] = steps
	failure["yaw_degrees"] = float(normalized) * step_degrees
	failure["profile_id"] = profile_id
	failure["mode"] = mode
	return failure


static func _select_candidate(catalog: ConstructionCatalog, in_range: Array[Dictionary],
		target_uid: int, options: Dictionary) -> int:
	var cycle := int(options.get("anchor_cycle", 0))
	if cycle != 0:
		return posmod(cycle, in_range.size())
	var preferred_uid := int(options.get("preferred_target_uid", 0))
	var preferred_anchor := str(options.get("preferred_anchor", ""))
	if preferred_anchor.is_empty() or preferred_uid != target_uid:
		return 0
	for index in range(in_range.size()):
		var candidate := in_range[index]
		if str(candidate["id"]) == preferred_anchor \
				and float(candidate["distance"]) <= catalog.max_snap_distance() + ANCHOR_HYSTERESIS:
			return index
	return 0


static func _aligned_basis(target_anchor: Dictionary, target_basis: Basis,
		candidate_anchor: Dictionary, target_normal_world: Vector3) -> Basis:
	var target_tangent := _anchor_tangent(target_anchor, target_basis).normalized()
	var desired_normal := -target_normal_world
	target_tangent = (target_tangent - desired_normal * target_tangent.dot(desired_normal)).normalized()
	var desired_binormal := target_tangent.cross(desired_normal).normalized()
	var desired_frame := Basis(target_tangent, desired_normal, desired_binormal)
	var candidate_frame := _anchor_frame(candidate_anchor, Basis.IDENTITY)
	return (desired_frame * candidate_frame.transposed()).orthonormalized()


static func _anchor_frame(anchor: Dictionary, piece_basis: Basis) -> Basis:
	var normal := _to_vector3(anchor.get("normal", [])).normalized()
	var tangent := _anchor_tangent(anchor, piece_basis).normalized()
	var binormal := tangent.cross(normal).normalized()
	return Basis(tangent, normal, binormal)


static func _anchor_tangent(anchor: Dictionary, piece_basis: Basis) -> Vector3:
	var normal := _to_vector3(anchor.get("normal", [])).normalized()
	var local_tangent := _to_vector3(anchor.get("tangent", [1.0, 0.0, 0.0]))
	local_tangent = local_tangent - normal * local_tangent.dot(normal)
	if local_tangent.length_squared() < 0.0001:
		local_tangent = Vector3.FORWARD - normal * Vector3.FORWARD.dot(normal)
	if local_tangent.length_squared() < 0.0001:
		local_tangent = Vector3.RIGHT - normal * Vector3.RIGHT.dot(normal)
	return (piece_basis * local_tangent.normalized()).normalized()


## Grid frame derived from the nearest foundation/floor (or small_floor fallback).
## The origin and yaw are exposed for the discreet visual grid in the lab.
static func grid_frame_for(catalog: ConstructionCatalog, state: ConstructionState,
		point: Vector3, options: Dictionary = {}) -> Dictionary:
	if options.has("grid_origin") and options.has("grid_yaw"):
		return {"origin": options["grid_origin"], "yaw": float(options["grid_yaw"]), "source_uid": 0}
	if catalog == null or state == null:
		return {"origin": Vector3.ZERO, "yaw": 0.0, "source_uid": 0}
	var primary: Dictionary = {}
	var primary_distance := INF
	var fallback: Dictionary = {}
	var fallback_distance := INF
	for piece: Dictionary in state.pieces():
		var transform_value: Transform3D = piece["transform"]
		var origin := transform_value.origin
		var dx := point.x - origin.x
		var dz := point.z - origin.z
		var distance := dx * dx + dz * dz
		var profile := catalog.profile(str(piece.get("profile_id", "")))
		var role := str(profile.get("role", ""))
		if role == "foundation" or role == "floor":
			if distance < primary_distance:
				primary_distance = distance
				primary = {"origin": Vector3(origin.x, 0.0, origin.z),
					"yaw": transform_value.basis.get_euler().y,
					"source_uid": int(piece.get("uid", 0))}
		elif role == "small_floor":
			if distance < fallback_distance:
				fallback_distance = distance
				fallback = {"origin": Vector3(roundf(origin.x), 0.0, roundf(origin.z)),
					"yaw": transform_value.basis.get_euler().y,
					"source_uid": int(piece.get("uid", 0))}
	if not primary.is_empty():
		return primary
	if not fallback.is_empty():
		return fallback
	return {"origin": Vector3.ZERO, "yaw": 0.0, "source_uid": 0}


static func _candidate_anchor_options(profile: Dictionary, target_role: String,
		target_normal: Vector3, target_socket: String = "") -> Array[Dictionary]:
	var opposing := -target_normal.normalized()
	var best_score := -INF
	for raw: Variant in profile.get("anchors", []):
		var anchor: Dictionary = raw
		if not _accepts(anchor, target_role) or not bool(anchor.get("candidate_allowed", true)):
			continue
		# Optional socket pair (roof profiles only): same-profile ridge/side
		# sockets can be perpendicular to the mating normal, so normal scoring
		# alone would pick the wrong family. Older profiles have no socket and
		# keep the original normal-only selection.
		if not target_socket.is_empty() and str(anchor.get("socket", "")) != target_socket:
			continue
		var score := _to_vector3(anchor.get("normal", [])).normalized().dot(opposing)
		if score > best_score:
			best_score = score
	var result: Array[Dictionary] = []
	for raw: Variant in profile.get("anchors", []):
		var anchor: Dictionary = raw
		if not _accepts(anchor, target_role) or not bool(anchor.get("candidate_allowed", true)):
			continue
		if not target_socket.is_empty() and str(anchor.get("socket", "")) != target_socket:
			continue
		var score := _to_vector3(anchor.get("normal", [])).normalized().dot(opposing)
		if score >= best_score - 0.001:
			result.append(anchor)
	return result


static func _choose_candidate_anchor(catalog: ConstructionCatalog, state: ConstructionState,
		profile: Dictionary, options: Array[Dictionary], target_anchor: Dictionary,
		target_basis: Basis, target_position: Vector3, target_normal_world: Vector3) -> Dictionary:
	if options.size() == 1:
		return options[0]
	var best: Dictionary = options[0]
	var best_score := -INF
	for option: Dictionary in options:
		var basis := _aligned_basis(target_anchor, target_basis, option,
			target_normal_world)
		var origin := target_position - basis * _to_vector3(option.get("position", []))
		var score := _support_alignment_score(catalog, state, profile, origin, basis)
		if score > best_score + 0.0001:
			best_score = score
			best = option
	return best


static func _support_alignment_score(catalog: ConstructionCatalog, state: ConstructionState,
		profile: Dictionary, origin: Vector3, basis: Basis) -> float:
	var basis_x := Vector3(basis.x.x, 0.0, basis.x.z)
	if basis_x.length_squared() < 0.0001:
		basis_x = Vector3.RIGHT
	basis_x = basis_x.normalized()
	var candidate_rect := _profile_footprint(profile, Transform3D(basis, origin))
	var support_rects: Array[Rect2] = []
	var support_orientations: Array[float] = []
	var nearest_distance := INF
	for piece: Dictionary in state.pieces():
		var piece_transform: Transform3D = piece["transform"]
		if piece_transform.origin.y >= origin.y - 0.1:
			continue
		var support_profile := catalog.profile(str(piece.get("profile_id", "")))
		if not SUPPORT_ROLES.has(str(support_profile.get("role", ""))):
			continue
		var support_rect := _profile_footprint(support_profile, piece_transform)
		var support_x := Vector3(piece_transform.basis.x.x, 0.0,
			piece_transform.basis.x.z).normalized()
		support_rects.append(support_rect)
		support_orientations.append(absf(basis_x.dot(support_x)))
		var dx := origin.x - piece_transform.origin.x
		var dz := origin.z - piece_transform.origin.z
		nearest_distance = minf(nearest_distance, sqrt(dx * dx + dz * dz))
	if support_rects.is_empty():
		return 0.0
	var covered := 0
	var samples := COVERAGE_SAMPLES * COVERAGE_SAMPLES
	for ix in range(COVERAGE_SAMPLES):
		var u := (float(ix) + 0.5) / float(COVERAGE_SAMPLES)
		var px := lerpf(candidate_rect.position.x, candidate_rect.end.x, u)
		for iz in range(COVERAGE_SAMPLES):
			var v := (float(iz) + 0.5) / float(COVERAGE_SAMPLES)
			var pz := lerpf(candidate_rect.position.y, candidate_rect.end.y, v)
			var point := Vector2(px, pz)
			for support_rect: Rect2 in support_rects:
				if support_rect.has_point(point):
					covered += 1
					break
	var coverage := float(covered) / float(samples)
	var orientation_match := 0.0
	for index in range(support_rects.size()):
		if candidate_rect.intersects(support_rects[index]):
			orientation_match = maxf(orientation_match, support_orientations[index])
	var score := coverage * SUPPORT_COVERAGE_WEIGHT \
		+ orientation_match * SUPPORT_ORIENTATION_WEIGHT \
		- nearest_distance * SUPPORT_CENTER_WEIGHT
	if str(profile.get("role", "")) == "floor_opening":
		for piece: Dictionary in state.pieces():
			var piece_profile := catalog.profile(str(piece.get("profile_id", "")))
			if str(piece_profile.get("role", "")) != "stair":
				continue
			var stair_transform: Transform3D = piece["transform"]
			var dx := origin.x - stair_transform.origin.x
			var dz := origin.z - stair_transform.origin.z
			if dx * dx + dz * dz <= 0.04:
				score += OPENING_STAIR_BONUS
				break
	return score


static func _profile_footprint(profile: Dictionary, transform_value: Transform3D) -> Rect2:
	var size := _profile_size(profile)
	var half_x := size.x * 0.5
	var half_z := size.z * 0.5
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for x: float in [-half_x, half_x]:
		for z: float in [-half_z, half_z]:
			var point := transform_value * Vector3(x, 0.0, z)
			minimum.x = minf(minimum.x, point.x)
			minimum.y = minf(minimum.y, point.z)
			maximum.x = maxf(maximum.x, point.x)
			maximum.y = maxf(maximum.y, point.z)
	return Rect2(minimum, maximum - minimum)


static func _fallback_post_anchor(catalog: ConstructionCatalog, state: ConstructionState,
		hit_point: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_horizontal := INF
	var best_3d := INF
	for piece: Dictionary in state.pieces():
		var profile := catalog.profile(str(piece.get("profile_id", "")))
		if not SUPPORT_ROLES.has(str(profile.get("role", ""))):
			continue
		var piece_transform: Transform3D = piece["transform"]
		for raw: Variant in profile.get("anchors", []):
			var anchor: Dictionary = raw
			if not _accepts(anchor, "post"):
				continue
			var world_pos: Vector3 = piece_transform * _to_vector3(anchor.get("position", []))
			var world_normal: Vector3 = (piece_transform.basis
				* _to_vector3(anchor.get("normal", [])).normalized()).normalized()
			if world_normal.y < 0.5:
				continue
			if world_pos.y > hit_point.y + 0.05:
				continue
			var vertical := hit_point.y - world_pos.y
			if vertical > POST_FALLBACK_VERTICAL_RANGE:
				continue
			var dx := hit_point.x - world_pos.x
			var dz := hit_point.z - world_pos.z
			var horizontal := sqrt(dx * dx + dz * dz)
			if horizontal > POST_FALLBACK_HORIZONTAL_RANGE:
				continue
			var distance_3d := hit_point.distance_to(world_pos)
			if horizontal < best_horizontal - 0.0001 \
					or (is_equal_approx(horizontal, best_horizontal) and distance_3d < best_3d):
				best_horizontal = horizontal
				best_3d = distance_3d
				best = {
					"target_uid": int(piece.get("uid", 0)),
					"id": str(anchor["id"]),
					"anchor": anchor,
					"position": world_pos,
					"normal": world_normal,
					"distance": horizontal,
				}
	return best


static func _distance_to_world_span(point: Vector3, raw_span: Variant,
		target_origin: Transform3D) -> float:
	if not raw_span is Array or (raw_span as Array).size() != 2:
		return INF
	var start: Vector3 = target_origin * _to_vector3((raw_span as Array)[0])
	var end: Vector3 = target_origin * _to_vector3((raw_span as Array)[1])
	var closest := Geometry3D.get_closest_point_to_segment(point, start, end)
	return point.distance_to(closest)


## Vertical aim slots for wall-like pieces on floor/foundation/opening edges.
## A ray crossing the upright strip above a wall anchor is enough to target
## that slot even when another piece (stairs, post) hides the floor edge.
static func find_slot_hits(catalog: ConstructionCatalog, state: ConstructionState,
		profile_id: String, ray_origin: Vector3, ray_direction: Vector3,
		max_distance: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if catalog == null or state == null or not catalog.contains(profile_id):
		return result
	var profile := catalog.profile(profile_id)
	var role := str(profile.get("role", ""))
	if not WALL_ROLES.has(role):
		return result
	var curtain_height := _profile_size(profile).y
	var ray_dir := ray_direction.normalized()
	if ray_dir.length_squared() < 0.000001:
		return result
	for piece: Dictionary in state.pieces():
		var uid := int(piece.get("uid", 0))
		var target_profile := catalog.profile(str(piece.get("profile_id", "")))
		var target_role := str(target_profile.get("role", ""))
		if not _has_anchor_accepting(profile, target_role):
			continue
		var target_origin: Transform3D = piece["transform"]
		for raw: Variant in target_profile.get("anchors", []):
			var anchor: Dictionary = raw
			if not _accepts(anchor, role) or not anchor.has("span"):
				continue
			var local_normal := _to_vector3(anchor.get("normal", [])).normalized()
			var world_normal := (target_origin.basis * local_normal).normalized()
			if world_normal.y < 0.5:
				continue
			var raw_span: Variant = anchor["span"]
			if not raw_span is Array or (raw_span as Array).size() != 2:
				continue
			var span_start: Vector3 = target_origin * _to_vector3((raw_span as Array)[0])
			var span_end: Vector3 = target_origin * _to_vector3((raw_span as Array)[1])
			var edge := Vector3(span_end.x - span_start.x, 0.0, span_end.z - span_start.z)
			var edge_length := edge.length()
			if edge_length < 0.05:
				continue
			var edge_dir := edge / edge_length
			var plane_normal := edge_dir.cross(Vector3.UP).normalized()
			var denominator := ray_dir.dot(plane_normal)
			if absf(denominator) < 0.0001:
				continue
			var anchor_position: Vector3 = target_origin * _to_vector3(anchor.get("position", []))
			var plane_point := Vector3(span_start.x, anchor_position.y, span_start.z)
			var ray_distance := (plane_point - ray_origin).dot(plane_normal) / denominator
			if ray_distance <= 0.05 or ray_distance > max_distance:
				continue
			var point := ray_origin + ray_dir * ray_distance
			var lateral := Vector3(point.x - span_start.x, 0.0, point.z - span_start.z).dot(edge_dir)
			if lateral < -SLOT_EDGE_TOLERANCE or lateral > edge_length + SLOT_EDGE_TOLERANCE:
				continue
			var height := point.y - anchor_position.y
			if height < -SLOT_VERTICAL_TOLERANCE or height > curtain_height + SLOT_VERTICAL_TOLERANCE:
				continue
			result.append({
				"target_uid": uid,
				"anchor_id": str(anchor.get("id", "")),
				"anchor_position": anchor_position,
				"anchor_normal": world_normal,
				"hit_point": point,
				"ray_distance": ray_distance,
				"index": result.size(),
			})
	result.sort_custom(_nearest_slot)
	return result


## Nearby compatible anchors on any piece when the first ray hit is an
## occluding piece without a matching socket (for example an existing beam
## hides the post face needed to attach another beam).
static func find_occluded_anchor_hits(catalog: ConstructionCatalog, state: ConstructionState,
		profile_id: String, hit_point: Vector3, hit_normal: Vector3) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if catalog == null or state == null or not catalog.contains(profile_id):
		return result
	var profile := catalog.profile(profile_id)
	var candidate_role := str(profile.get("role", ""))
	for piece: Dictionary in state.pieces():
		var uid := int(piece.get("uid", 0))
		var target_profile := catalog.profile(str(piece.get("profile_id", "")))
		var target_role := str(target_profile.get("role", ""))
		if not _has_anchor_accepting(profile, target_role):
			continue
		var target_origin: Transform3D = piece["transform"]
		for raw: Variant in target_profile.get("anchors", []):
			var anchor: Dictionary = raw
			if not _accepts(anchor, candidate_role):
				continue
			var world_pos: Vector3 = target_origin * _to_vector3(anchor.get("position", []))
			var world_normal: Vector3 = (target_origin.basis
				* _to_vector3(anchor.get("normal", [])).normalized()).normalized()
			if world_normal.dot(hit_normal) < MIN_FACE_ALIGNMENT:
				continue
			var distance := hit_point.distance_to(world_pos)
			if distance > catalog.max_snap_distance():
				continue
			result.append({
				"target_uid": uid,
				"anchor_id": str(anchor.get("id", "")),
				"anchor_position": world_pos,
				"anchor_normal": world_normal,
				"distance": distance,
				"index": result.size(),
			})
	result.sort_custom(_nearest_occluded_anchor)
	return result


static func _nearest_occluded_anchor(a: Dictionary, b: Dictionary) -> bool:
	if not is_equal_approx(float(a["distance"]), float(b["distance"])):
		return float(a["distance"]) < float(b["distance"])
	return int(a["index"]) < int(b["index"])


static func _nearest_slot(a: Dictionary, b: Dictionary) -> bool:
	if not is_equal_approx(float(a["ray_distance"]), float(b["ray_distance"])):
		return float(a["ray_distance"]) < float(b["ray_distance"])
	return int(a["index"]) < int(b["index"])


static func _nearest_anchor(a: Dictionary, b: Dictionary) -> bool:
	var a_distance := float(a.get("sort_distance", a["distance"]))
	var b_distance := float(b.get("sort_distance", b["distance"]))
	if not is_equal_approx(a_distance, b_distance):
		return a_distance < b_distance
	return int(a["index"]) < int(b["index"])


static func _accepts(anchor: Dictionary, role: String) -> bool:
	for accepted: Variant in anchor.get("accepts", []):
		if str(accepted) == role:
			return true
	return false


static func _has_anchor_accepting(profile: Dictionary, role: String) -> bool:
	for raw: Variant in profile.get("anchors", []):
		if _accepts(raw as Dictionary, role):
			return true
	return false


static func _profile_size(profile: Dictionary) -> Vector3:
	var raw: Variant = profile.get("base_size", [])
	if not raw is Array or (raw as Array).size() != 3:
		return Vector3.ONE * 0.1
	var values: Array = raw
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


static func _to_vector3(value: Variant) -> Vector3:
	if not value is Array or (value as Array).size() != 3:
		return Vector3.ZERO
	var array: Array = value
	return Vector3(float(array[0]), float(array[1]), float(array[2]))
