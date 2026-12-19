class_name ConstructionRoofBuilderP0161
extends RefCounted

## Places construction pieces through the same pure placement solver and
## collision validation used by the lab/player controls. Recipes and tests use
## this builder instead of bypassing anchors with direct transforms.


static func place_on_anchor(world: ConstructionWorld, profile_id: String, target_uid: int,
		anchor_id: String, yaw_steps: int = 0, mode: String = ConstructionPlacement.MODE_SMART,
		options: Dictionary = {}) -> Dictionary:
	if world == null or world.catalog == null or world.state == null:
		return {"ok": false, "reason": "NO_WORLD"}
	if not world.state.contains(target_uid):
		return {"ok": false, "reason": ConstructionPlacement.NO_TARGET}
	var target_piece: Dictionary = world.state.piece(target_uid)
	var target_profile: Dictionary = world.catalog.profile(str(target_piece.get("profile_id", "")))
	var target_anchor := _find_anchor(target_profile, anchor_id)
	if target_anchor.is_empty():
		return {"ok": false, "reason": "NO_TARGET_ANCHOR"}
	var target_xf: Transform3D = target_piece["transform"]
	var world_position: Vector3 = target_xf * _anchor_pos(target_anchor)
	var world_normal := (target_xf.basis * _anchor_normal(target_anchor)).normalized()
	var hit := {
		"valid": true,
		"surface": "piece",
		"piece_uid": target_uid,
		"point": world_position,
		"normal": world_normal,
		"distance": 0.6,
	}
	return place_with_hit(world, profile_id, hit, yaw_steps, mode, options)


static func place_ground(world: ConstructionWorld, profile_id: String, point: Vector3,
		yaw_steps: int = 0, mode: String = ConstructionPlacement.MODE_SMART,
		options: Dictionary = {}) -> Dictionary:
	var hit := {
		"valid": true,
		"surface": "ground",
		"point": point,
		"normal": Vector3.UP,
		"distance": 0.6,
	}
	return place_with_hit(world, profile_id, hit, yaw_steps, mode, options)


static func place_with_hit(world: ConstructionWorld, profile_id: String, hit: Dictionary,
		yaw_steps: int = 0, mode: String = ConstructionPlacement.MODE_SMART,
		options: Dictionary = {}) -> Dictionary:
	var solution := ConstructionPlacement.resolve(world.catalog, world.state, profile_id,
		hit, yaw_steps, mode, options)
	if not bool(solution.get("ok", false)):
		return solution
	var profile := world.catalog.profile(profile_id)
	var blocked := world.placement_block_reason(profile, solution["transform"])
	if not blocked.is_empty():
		solution["ok"] = false
		solution["reason"] = blocked
		solution["blocked"] = true
		return solution
	var placed := world.state.place(profile_id, solution["transform"])
	if not bool(placed.get("ok", false)):
		return placed
	var uid := int(placed["uid"])
	world.add_piece_node(uid, profile_id, solution["transform"])
	solution["uid"] = uid
	return solution


static func record(counts: Dictionary, profile_id: String, result: Dictionary,
		failures: Array[Dictionary], context: String) -> int:
	if bool(result.get("ok", false)) and int(result.get("uid", 0)) > 0:
		counts[profile_id] = int(counts.get(profile_id, 0)) + 1
		return int(result["uid"])
	failures.append({
		"context": context,
		"profile_id": profile_id,
		"reason": str(result.get("reason", "UNKNOWN")),
	})
	return 0


static func _find_anchor(profile: Dictionary, anchor_id: String) -> Dictionary:
	for anchor: Dictionary in profile.get("anchors", []):
		if str(anchor.get("id", "")) == anchor_id:
			return anchor
	return {}


static func _anchor_pos(anchor: Dictionary) -> Vector3:
	var raw: Variant = anchor.get("position", [])
	if raw is Array and (raw as Array).size() == 3:
		return Vector3(float((raw as Array)[0]), float((raw as Array)[1]), float((raw as Array)[2]))
	return Vector3.ZERO


static func _anchor_normal(anchor: Dictionary) -> Vector3:
	var raw: Variant = anchor.get("normal", [])
	if raw is Array and (raw as Array).size() == 3:
		return Vector3(float((raw as Array)[0]), float((raw as Array)[1]), float((raw as Array)[2]))
	return Vector3.UP
