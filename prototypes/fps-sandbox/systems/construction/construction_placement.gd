class_name ConstructionPlacement
extends RefCounted

## Pure placement solver shared by the three P0.1.1 modes.
##
## SMART searches compatible anchors near the aimed hit; GRID aligns ground
## placement to a local grid derived from an existing foundation/floor; FREE
## disables snapping while keeping the profile and collision restrictions. No
## physics query lives here: the caller supplies the aim hit and checks the
## returned transform for collision.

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
# refusing rather than snapping through the piece.
const MIN_FACE_ALIGNMENT := 0.25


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
		if world_normal.dot(hit_normal) < MIN_FACE_ALIGNMENT:
			continue
		compatible.append({
			"id": str(anchor["id"]),
			"anchor": anchor,
			"position": world_pos,
			"normal": world_normal,
			"distance": hit_point.distance_to(world_pos),
			"index": compatible.size(),
		})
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
	var candidate_anchor := _pick_candidate_anchor(profile, target_role, chosen["normal"])
	if candidate_anchor.is_empty():
		failure["reason"] = NO_COMPATIBLE_ANCHOR
		return failure
	var target_position: Vector3 = chosen["position"]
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


static func _pick_candidate_anchor(profile: Dictionary, target_role: String,
		target_normal: Vector3) -> Dictionary:
	var opposing := -target_normal
	var best: Dictionary = {}
	var best_score := -INF
	for raw: Variant in profile.get("anchors", []):
		var anchor: Dictionary = raw
		if not _accepts(anchor, target_role):
			continue
		var normal := _to_vector3(anchor.get("normal", [])).normalized()
		var score := normal.dot(opposing)
		# Deterministic tie-break: the first declared anchor wins.
		if score > best_score + 0.0001:
			best_score = score
			best = anchor
	return best


static func _nearest_anchor(a: Dictionary, b: Dictionary) -> bool:
	if not is_equal_approx(float(a["distance"]), float(b["distance"])):
		return float(a["distance"]) < float(b["distance"])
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
