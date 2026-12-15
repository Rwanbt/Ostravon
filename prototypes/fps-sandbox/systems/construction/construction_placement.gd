class_name ConstructionPlacement
extends RefCounted

## Pure placement solver: profile data + placed records -> candidate transform.
##
## No physics query lives here. The caller supplies the aim hit and later
## checks the returned transform for collision, so preview and engagement share
## one deterministic resolution.

const OK := "OK"
const NO_TARGET := "NO_TARGET"
const OUT_OF_REACH := "OUT_OF_REACH"
const INVALID_PROFILE := "INVALID_PROFILE"
const UNSUPPORTED_SURFACE := "UNSUPPORTED_SURFACE"
const NO_COMPATIBLE_ANCHOR := "NO_COMPATIBLE_ANCHOR"
const NO_ANCHOR_IN_RANGE := "NO_ANCHOR_IN_RANGE"
const COLLISION := "COLLISION"

# Angles above this threshold are on the struck face; grazing hits fall back to
# refusing rather than snapping through the piece.
const MIN_FACE_ALIGNMENT := 0.25


static func resolve(
	catalog: ConstructionCatalog,
	state: ConstructionState,
	profile_id: String,
	hit: Dictionary,
	yaw_steps: int
) -> Dictionary:
	var failure := {
		"ok": false,
		"reason": "",
		"profile_id": profile_id,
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
	var profile := catalog.profile(profile_id)
	var steps := catalog.rotation_steps()
	var normalized := posmod(yaw_steps, steps)
	var angle := float(normalized) * catalog.rotation_step_radians()
	var surface := str(hit.get("surface", ""))
	if surface == "piece":
		return _resolve_anchor(catalog, state, profile, profile_id, hit, normalized, steps, angle, failure)
	if surface == "ground":
		if not bool(profile.get("ground_allowed", false)):
			failure["reason"] = UNSUPPORTED_SURFACE
			return failure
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
		failure["rotation_steps"] = normalized
		failure["yaw_degrees"] = float(normalized) * rad_to_deg(catalog.rotation_step_radians())
		return failure
	failure["reason"] = UNSUPPORTED_SURFACE
	return failure


static func _resolve_anchor(
	catalog: ConstructionCatalog,
	state: ConstructionState,
	profile: Dictionary,
	profile_id: String,
	hit: Dictionary,
	normalized: int,
	_steps: int,
	angle: float,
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

	var compatible_target_anchors: Array[Dictionary] = []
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
		compatible_target_anchors.append({
			"id": str(anchor["id"]),
			"position": world_pos,
			"normal": world_normal,
			"distance": hit_point.distance_to(world_pos),
			"index": compatible_target_anchors.size(),
		})
	if compatible_target_anchors.is_empty():
		failure["reason"] = NO_COMPATIBLE_ANCHOR
		return failure
	compatible_target_anchors.sort_custom(_nearest_anchor)
	var chosen: Dictionary = compatible_target_anchors[0]
	if float(chosen["distance"]) > catalog.max_snap_distance():
		failure["reason"] = NO_ANCHOR_IN_RANGE
		return failure

	var candidate_anchor := _pick_candidate_anchor(profile, target_role, chosen["normal"])
	if candidate_anchor.is_empty():
		failure["reason"] = NO_COMPATIBLE_ANCHOR
		return failure
	var candidate_pos := _to_vector3(candidate_anchor.get("position", []))
	var candidate_normal := _to_vector3(candidate_anchor.get("normal", [])).normalized()
	var target_position: Vector3 = chosen["position"]
	var opposing := -(chosen["normal"] as Vector3)
	var alignment := Quaternion(candidate_normal, opposing)
	var aligned_basis := Basis(alignment)
	var aligned := Transform3D(aligned_basis, target_position - aligned_basis * candidate_pos)
	var pivot_rotation := Basis(Vector3.UP, angle)
	var pivoted := Transform3D(pivot_rotation, target_position - pivot_rotation * target_position) * aligned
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
	failure["rotation_steps"] = normalized
	failure["yaw_degrees"] = float(normalized) * rad_to_deg(catalog.rotation_step_radians())
	failure["profile_id"] = profile_id
	return failure


static func _pick_candidate_anchor(profile: Dictionary, target_role: String, target_normal: Vector3) -> Dictionary:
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


static func _to_vector3(value: Variant) -> Vector3:
	if not value is Array or (value as Array).size() != 3:
		return Vector3.ZERO
	var array: Array = value
	return Vector3(float(array[0]), float(array[1]), float(array[2]))
