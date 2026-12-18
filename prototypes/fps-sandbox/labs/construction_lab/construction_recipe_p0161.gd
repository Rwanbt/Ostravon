class_name ConstructionRecipeP0161
extends RefCounted

## P0.1.6.1 roof review recipe. All nine demonstration buildings are assembled
## through ConstructionRoofBuilderP0161 (same placement solver, anchors and
## collision validation as player controls), not by bypassing placement with
## direct transforms.

const Builder = preload("res://labs/construction_lab/construction_roof_builder_p0161.gd")
const FLOOR_Y := 0.30
const UPPER_FLOOR_Y := 2.94
const UPPER_WALL_Y := 3.08


static func build(world: ConstructionWorld) -> Dictionary:
	var counts: Dictionary = {}
	var failures: Array[Dictionary] = []
	if world == null:
		return {"counts": counts, "failures": failures}
	_remove_obstacles(world)
	_build_monopitch(world, counts, failures)
	_build_two_pane(world, counts, failures)
	_build_l_house(world, counts, failures)
	_build_t_house(world, counts, failures)
	_build_hip_house(world, counts, failures)
	_build_open_shelter(world, counts, failures)
	_build_multi_height(world, counts, failures)
	_build_accessible_attic(world, counts, failures)
	_build_covered_terrace(world, counts, failures)
	_add_label(world, "1 — CABANE MONOPENTE 26°", Vector3(-9.0, 6.0, -9.0))
	_add_label(world, "2 — MAISON DEUX PANS 26°", Vector3(0.0, 6.1, -9.0))
	_add_label(world, "3 — MAISON EN L (noue + angle de faîtage)", Vector3(9.0, 6.1, -9.0))
	_add_label(world, "4 — MAISON EN T", Vector3(-9.0, 4.6, 0.0))
	_add_label(world, "5 — MAISON À QUATRE PANS (pentes + arêtiers)", Vector3(0.0, 6.1, 0.0))
	_add_label(world, "6 — ABRI OUVERT SUR POTEAUX 45°", Vector3(9.0, 7.2, 0.0))
	_add_label(world, "7 — BÂTIMENT À PLUSIEURS HAUTEURS", Vector3(-9.0, 8.0, 9.0))
	_add_label(world, "8 — COMBLES ACCESSIBLES (escalier + trémie)", Vector3(0.0, 9.0, 9.0))
	_add_label(world, "9 — TERRASSE COUVERTE 26°", Vector3(9.0, 5.2, 9.0))
	return {"counts": counts, "failures": failures}


static func _remove_obstacles(world: ConstructionWorld) -> void:
	for obstacle_name: String in ["ObstacleA", "ObstacleB"]:
		var obstacle := world.get_node_or_null(obstacle_name)
		if obstacle != null:
			world.remove_child(obstacle)
			obstacle.queue_free()


# ---------- generic placement helpers ----------

static func _placed(world: ConstructionWorld, profile_id: String, result: Dictionary,
		counts: Dictionary, failures: Array[Dictionary], context: String) -> int:
	return Builder.record(counts, profile_id, result, failures, context)


static func _ground(world: ConstructionWorld, profile_id: String, point: Vector3,
		counts: Dictionary, failures: Array[Dictionary], context: String) -> int:
	return _placed(world, profile_id, Builder.place_ground(world, profile_id, point),
		counts, failures, context)


static func _anchor(world: ConstructionWorld, profile_id: String, target_uid: int,
		anchor_id: String, counts: Dictionary, failures: Array[Dictionary],
		context: String, yaw_steps: int = 0) -> int:
	return _placed(world, profile_id,
		Builder.place_on_anchor(world, profile_id, target_uid, anchor_id, yaw_steps),
		counts, failures, context)


static func _anchor_world(world: ConstructionWorld, target_uid: int, anchor_id: String) -> Vector3:
	if target_uid <= 0 or not world.state.contains(target_uid):
		return Vector3(INF, INF, INF)
	var target_piece := world.state.piece(target_uid)
	var target_profile := world.catalog.profile(str(target_piece.get("profile_id", "")))
	var anchor := _find_anchor(target_profile, anchor_id)
	if anchor.is_empty():
		return Vector3(INF, INF, INF)
	return (target_piece["transform"] as Transform3D) * _anchor_pos(anchor)


static func _place_expected(world: ConstructionWorld, profile_id: String,
		attempts: Array, expected_position: Vector3, counts: Dictionary,
		failures: Array[Dictionary], context: String) -> int:
	var best_target := 0
	var best_anchor := ""
	var best_yaw := 0
	var best_distance := INF
	for raw: Variant in attempts:
		var attempt: Array = raw
		var target_uid := int(attempt[0])
		var anchor_id := str(attempt[1])
		var yaw := int(attempt[2]) if attempt.size() > 2 else 0
		var world_pos := _anchor_world(world, target_uid, anchor_id)
		if world_pos.x == INF:
			continue
		var distance := world_pos.distance_to(expected_position)
		if distance < best_distance:
			best_distance = distance
			best_target = target_uid
			best_anchor = anchor_id
			best_yaw = yaw
	if best_distance > 0.16 or best_target <= 0:
		failures.append({
			"context": context, "profile_id": profile_id,
			"reason": "NO_ANCHOR_AT_EXPECTED_JOINT",
		})
		return 0
	return _anchor(world, profile_id, best_target, best_anchor, counts, failures, context, best_yaw)


static func _try_attempts(world: ConstructionWorld, profile_id: String,
		attempts: Array, counts: Dictionary, failures: Array[Dictionary],
		context: String) -> Dictionary:
	var last: Dictionary = {}
	for raw: Variant in attempts:
		var attempt: Array = raw
		var result := Builder.place_on_anchor(world, profile_id, int(attempt[0]),
			str(attempt[1]), int(attempt[2]) if attempt.size() > 2 else 0)
		if bool(result.get("ok", false)):
			Builder.record(counts, profile_id, result, failures, context)
			return result
		last = result
	Builder.record(counts, profile_id, last, failures, context)
	return last


static func _bay(world: ConstructionWorld, cx: float, cz: float, counts: Dictionary,
		failures: Array[Dictionary], context: String) -> Dictionary:
	var foundation := _ground(world, "foundation", Vector3(cx, 0.0, cz), counts, failures, context)
	var floor_uid := 0
	if foundation > 0:
		floor_uid = _anchor(world, "floor", foundation, "top_center", counts, failures, context)
	return {"foundation": foundation, "floor": floor_uid}


static func _wall(world: ConstructionWorld, floor_uid: int, anchor_id: String,
		profile_id: String, counts: Dictionary, failures: Array[Dictionary], context: String) -> int:
	if floor_uid <= 0:
		return 0
	return _anchor(world, profile_id, floor_uid, anchor_id, counts, failures, context)


static func _gable_roof(world: ConstructionWorld, pitch: int, run: int,
		front_target: int, front_anchor: String, counts: Dictionary,
		failures: Array[Dictionary], context: String, options: Dictionary = {}) -> Dictionary:
	if front_target <= 0:
		failures.append({"context": context, "profile_id": "roof_slope", "reason": "NO_FRONT_TARGET"})
		return {}
	var slope_id := "roof_slope_2m_%d" % pitch if run == 2 else "roof_slope_1m_%d" % pitch
	var first_uid := _anchor(world, slope_id, front_target, front_anchor, counts, failures, context)
	if first_uid <= 0:
		return {}
	var second_uid := _anchor(world, slope_id, first_uid, "ridge_join", counts, failures, context + " ridge")
	var cap_uid := 0
	if bool(options.get("cap", true)):
		cap_uid = _anchor(world, "roof_ridge_2m_%d" % pitch, first_uid, "ridge_cap",
			counts, failures, context + " cap")
	var overhang_ids: Array[int] = []
	if bool(options.get("overhangs", false)):
		var overhang_id := "roof_overhang_2m_%d" % pitch
		overhang_ids.append(_anchor(world, overhang_id, first_uid, "eave_join",
			counts, failures, context + " overhang front"))
		if second_uid > 0:
			overhang_ids.append(_anchor(world, overhang_id, second_uid, "eave_join",
				counts, failures, context + " overhang back"))
	if bool(options.get("rafters", false)):
		_place_rafters(world, pitch, first_uid, counts, failures, context + " rafters")
		if second_uid > 0:
			_place_rafters(world, pitch, second_uid, counts, failures, context + " rafters back")
	if bool(options.get("rakes", false)):
		var rake_id := "roof_rake_2m_%d" % pitch
		_anchor(world, rake_id, first_uid, "rake_px", counts, failures, context + " rake px")
		_anchor(world, rake_id, first_uid, "rake_nx", counts, failures, context + " rake nx")
	return {"first": first_uid, "second": second_uid, "cap": cap_uid, "overhangs": overhang_ids}


static func _place_rafters(world: ConstructionWorld, pitch: int, slope_uid: int,
		counts: Dictionary, failures: Array[Dictionary], context: String) -> void:
	var rafter_id := "roof_rafter_2m_%d" % pitch
	_anchor(world, rafter_id, slope_uid, "rafter_mount_a", counts, failures, context + " a")
	_anchor(world, rafter_id, slope_uid, "rafter_mount_b", counts, failures, context + " b")


static func _choose_yaw_for_apex(world: ConstructionWorld, profile_id: String, target_uid: int,
		anchor_id: String, expected_apex_xz: Vector2) -> int:
	var profile := world.catalog.profile(profile_id)
	var target_piece := world.state.piece(target_uid)
	var target_profile := world.catalog.profile(str(target_piece.get("profile_id", "")))
	var anchor := _find_anchor(target_profile, anchor_id)
	if anchor.is_empty():
		return 0
	var target_xf: Transform3D = target_piece["transform"]
	var hit := {
		"valid": true, "surface": "piece", "piece_uid": target_uid,
		"point": target_xf * _anchor_pos(anchor),
		"normal": (target_xf.basis * _anchor_normal(anchor)).normalized(),
		"distance": 0.6,
	}
	var steps := world.catalog.profile_rotation_steps(profile)
	var top_ridge := float((profile.get("roof", {}) as Dictionary).get("top_ridge_y", 0.0))
	for yaw in range(steps):
		var sol := ConstructionPlacement.resolve(world.catalog, world.state, profile_id,
			hit, yaw, ConstructionPlacement.MODE_SMART)
		if not bool(sol.get("ok", false)):
			continue
		var apex: Vector3 = (sol["transform"] as Transform3D) * Vector3(0.0, top_ridge, 1.0)
		if Vector2(apex.x, apex.z).distance_to(expected_apex_xz) <= 0.15:
			return yaw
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


# ---------- 1 monopitch ----------

static func _build_monopitch(world: ConstructionWorld, counts: Dictionary,
		failures: Array[Dictionary]) -> void:
	var bay := _bay(world, -9.0, -9.0, counts, failures, "monopitch bay")
	var floor_uid: int = bay["floor"]
	if floor_uid <= 0:
		return
	var front := _wall(world, floor_uid, "wall_n", "wall", counts, failures, "monopitch front")
	var back := _wall(world, floor_uid, "wall_s", "wall", counts, failures, "monopitch back")
	var left := _wall(world, floor_uid, "wall_w", "wall", counts, failures, "monopitch left")
	var right := _wall(world, floor_uid, "wall_e", "wall", counts, failures, "monopitch right")
	_anchor(world, "roof_mono_riser_2m_26", back, "top_center", counts, failures, "monopitch riser")
	var slope := _anchor(world, "roof_slope_2m_26", front, "top_center", counts, failures, "monopitch slope")
	if slope <= 0:
		return
	_anchor(world, "roof_overhang_2m_26", slope, "eave_join", counts, failures, "monopitch overhang")
	_anchor(world, "roof_rake_2m_26", slope, "rake_px", counts, failures, "monopitch rake px")
	_anchor(world, "roof_rake_2m_26", slope, "rake_nx", counts, failures, "monopitch rake nx")
	_anchor(world, "roof_gable_mono_2m_26", left, "gable_mono_26", counts, failures, "monopitch gable left")
	_anchor(world, "roof_gable_mono_2m_26", right, "gable_mono_26", counts, failures, "monopitch gable right")


# ---------- 2 two-pane gable ----------

static func _build_two_pane(world: ConstructionWorld, counts: Dictionary,
		failures: Array[Dictionary]) -> void:
	var bay_a := _bay(world, 0.0, -10.0, counts, failures, "two-pane bay a")
	var bay_b := _bay(world, 0.0, -8.0, counts, failures, "two-pane bay b")
	var floor_a: int = bay_a["floor"]
	var floor_b: int = bay_b["floor"]
	if floor_a <= 0 or floor_b <= 0:
		return
	var front := _wall(world, floor_a, "wall_n", "door_frame", counts, failures, "two-pane front door")
	_wall(world, floor_b, "wall_s", "wall", counts, failures, "two-pane back")
	var side_west_a := _wall(world, floor_a, "wall_w", "wall", counts, failures, "two-pane west a")
	var side_west_b := _wall(world, floor_b, "wall_w", "wall", counts, failures, "two-pane west b")
	var side_east_a := _wall(world, floor_a, "wall_e", "wall", counts, failures, "two-pane east a")
	var side_east_b := _wall(world, floor_b, "wall_e", "wall", counts, failures, "two-pane east b")
	var roof := _gable_roof(world, 26, 2, front, "top_center", counts, failures,
		"two-pane roof", {"overhangs": true, "rakes": true})
	if int(roof.get("first", 0)) <= 0:
		return
	_place_expected(world, "roof_gable_4m_26", [
		[side_west_a, "gable_join_b"], [side_west_b, "gable_join_a"],
		[side_west_a, "gable_join_a"], [side_west_b, "gable_join_b"],
	], Vector3(-1.0, 2.94, -9.0), counts, failures, "two-pane gable west")
	_place_expected(world, "roof_gable_4m_26", [
		[side_east_a, "gable_join_b"], [side_east_b, "gable_join_a"],
		[side_east_a, "gable_join_a"], [side_east_b, "gable_join_b"],
	], Vector3(1.0, 2.94, -9.0), counts, failures, "two-pane gable east")
	_anchor(world, "roof_ridge_end_26", int(roof.get("cap", 0)), "end_b", counts, failures, "two-pane ridge end b")
	_anchor(world, "roof_ridge_end_26", int(roof.get("cap", 0)), "end_a", counts, failures, "two-pane ridge end a")


# ---------- 3 L house with valley + ridge corner ----------

static func _build_l_house(world: ConstructionWorld, counts: Dictionary,
		failures: Array[Dictionary]) -> void:
	var bay_a := _bay(world, 9.0, -9.0, counts, failures, "L bay a")
	var bay_b := _bay(world, 11.0, -9.0, counts, failures, "L bay b")
	var bay_c := _bay(world, 9.0, -7.0, counts, failures, "L bay c")
	var fa: int = bay_a["floor"]
	var fb: int = bay_b["floor"]
	var fc: int = bay_c["floor"]
	if fa <= 0 or fb <= 0 or fc <= 0:
		return
	var front_west := _wall(world, fa, "wall_n", "wall", counts, failures, "L front west")
	var front_door := _wall(world, fb, "wall_n", "door_frame", counts, failures, "L front door")
	_wall(world, fc, "wall_s", "wall", counts, failures, "L back")
	_wall(world, fb, "wall_s", "wall", counts, failures, "L inner z-8")
	var west_a := _wall(world, fa, "wall_w", "wall", counts, failures, "L west a")
	_wall(world, fc, "wall_w", "wall", counts, failures, "L west c")
	var east_wing := _wall(world, fb, "wall_e", "wall", counts, failures, "L east wing")
	_wall(world, fc, "wall_e", "wall", counts, failures, "L inner x10")
	var main_roof := _gable_roof(world, 26, 2, front_west, "top_center",
		counts, failures, "L main roof", {"overhangs": true})
	if int(main_roof.get("first", 0)) <= 0:
		return
	var main_first: int = main_roof["first"]
	var main_second: int = int(main_roof["second"])
	var wing_roof := _gable_roof(world, 26, 2, east_wing, "top_center",
		counts, failures, "L wing roof", {"overhangs": true})
	if int(wing_roof.get("first", 0)) <= 0:
		return
	_anchor(world, "roof_valley_2m_26", main_first, "valley_corner_a", counts, failures, "L valley")
	_try_attempts(world, "roof_ridge_corner_26", [
		[main_first, "ridge_end_b", 0], [main_first, "ridge_end_a", 2],
		[main_second, "ridge_end_a", 0], [main_second, "ridge_end_b", 2],
	], counts, failures, "L ridge corner hub")
	_place_expected(world, "roof_gable_4m_26", [
		[west_a, "gable_join_b"], [west_a, "gable_join_a"],
	], Vector3(8.0, 2.94, -8.0), counts, failures, "L west gable")
	_place_expected(world, "roof_gable_4m_26", [
		[front_west, "gable_join_b"], [front_door, "gable_join_a"],
		[front_west, "gable_join_a"], [front_door, "gable_join_b"],
	], Vector3(10.0, 2.94, -10.0), counts, failures, "L front gable")
	_anchor(world, "roof_ridge_end_26", int(main_roof.get("cap", 0)), "end_a", counts, failures, "L main ridge end")
	_anchor(world, "roof_ridge_end_26", int(wing_roof.get("cap", 0)), "end_b", counts, failures, "L wing ridge end")


# ---------- 4 T house ----------

static func _build_t_house(world: ConstructionWorld, counts: Dictionary,
		failures: Array[Dictionary]) -> void:
	var bay_a := _bay(world, -11.0, 0.0, counts, failures, "T bay a")
	var bay_b := _bay(world, -9.0, 0.0, counts, failures, "T bay b")
	var bay_c := _bay(world, -7.0, 0.0, counts, failures, "T bay c")
	var bay_s := _bay(world, -9.0, 2.0, counts, failures, "T bay stem")
	var fa: int = bay_a["floor"]
	var fb: int = bay_b["floor"]
	var fc: int = bay_c["floor"]
	var fs: int = bay_s["floor"]
	if fa <= 0 or fb <= 0 or fc <= 0 or fs <= 0:
		return
	var front_a := _wall(world, fa, "wall_n", "wall", counts, failures, "T front a")
	var front_b := _wall(world, fb, "wall_n", "door_frame", counts, failures, "T front b")
	var front_c := _wall(world, fc, "wall_n", "wall", counts, failures, "T front c")
	var back_a := _wall(world, fa, "wall_s", "wall", counts, failures, "T back a")
	var back_c := _wall(world, fc, "wall_s", "wall", counts, failures, "T back c")
	var stem_front := _wall(world, fs, "wall_n", "wall", counts, failures, "T stem front")
	var side_left_a := _wall(world, fa, "wall_w", "wall", counts, failures, "T left")
	var side_right_c := _wall(world, fc, "wall_e", "wall", counts, failures, "T right")
	_wall(world, fs, "wall_w", "wall", counts, failures, "T stem west")
	_wall(world, fs, "wall_e", "wall", counts, failures, "T stem east")
	_gable_roof(world, 26, 1, front_a, "top_center", counts, failures, "T roof a", {})
	_gable_roof(world, 26, 1, front_b, "top_center", counts, failures, "T roof b", {})
	_gable_roof(world, 26, 1, front_c, "top_center", counts, failures, "T roof c", {})
	_gable_roof(world, 26, 1, stem_front, "top_center", counts, failures, "T roof stem", {})
	# Half-run gables close the outer ends of the bar's run1 roofs.
	_place_expected(world, "roof_gable_2m_26", [
		[side_left_a, "gable_half_26"], [side_left_a, "gable_mono_26"],
	], Vector3(-12.0, 2.94, 0.0), counts, failures, "T gable left")
	_place_expected(world, "roof_gable_2m_26", [
		[side_right_c, "gable_half_26"], [side_right_c, "gable_mono_26"],
	], Vector3(-6.0, 2.94, 0.0), counts, failures, "T gable right")
	if back_a < 0 or back_c < 0:
		failures.append({"context": "T walls", "profile_id": "wall", "reason": "UNEXPECTED"})


# ---------- 5 four-pane hip ----------

static func _build_hip_house(world: ConstructionWorld, counts: Dictionary,
		failures: Array[Dictionary]) -> void:
	var bay_a := _bay(world, -1.0, -1.0, counts, failures, "hip bay a")
	var bay_b := _bay(world, 1.0, -1.0, counts, failures, "hip bay b")
	var bay_c := _bay(world, -1.0, 1.0, counts, failures, "hip bay c")
	var bay_d := _bay(world, 1.0, 1.0, counts, failures, "hip bay d")
	var ba: int = bay_a["floor"]
	var bb: int = bay_b["floor"]
	var bc: int = bay_c["floor"]
	var bd: int = bay_d["floor"]
	if ba <= 0 or bb <= 0 or bc <= 0 or bd <= 0:
		return
	var front_l := _wall(world, ba, "wall_n", "wall", counts, failures, "hip front l")
	var front_r := _wall(world, bb, "wall_n", "door_frame", counts, failures, "hip front r")
	var back_l := _wall(world, bc, "wall_s", "wall", counts, failures, "hip back l")
	var back_r := _wall(world, bd, "wall_s", "wall", counts, failures, "hip back r")
	var left_f := _wall(world, ba, "wall_w", "wall", counts, failures, "hip left f")
	var left_b := _wall(world, bc, "wall_w", "wall", counts, failures, "hip left b")
	var right_f := _wall(world, bb, "wall_e", "wall", counts, failures, "hip right f")
	var right_b := _wall(world, bd, "wall_e", "wall", counts, failures, "hip right b")
	var hips: Array[int] = []
	hips.append(_hip_side(world, front_l, "hip_join_b_26", Vector2(0, 0), counts, failures, "hip front"))
	hips.append(_hip_side(world, back_l, "hip_join_b_26", Vector2(0, 0), counts, failures, "hip back"))
	hips.append(_hip_side(world, left_f, "hip_join_b_26", Vector2(0, 0), counts, failures, "hip left"))
	hips.append(_hip_side(world, right_f, "hip_join_b_26", Vector2(0, 0), counts, failures, "hip right"))
	_anchor(world, "roof_hip_ridge_2m_26", hips[0], "hip_corner_a", counts, failures, "hip ridge fl")
	_anchor(world, "roof_hip_ridge_2m_26", hips[0], "hip_corner_b", counts, failures, "hip ridge fr")
	_anchor(world, "roof_hip_ridge_2m_26", hips[1], "hip_corner_a", counts, failures, "hip ridge bl")
	_anchor(world, "roof_hip_ridge_2m_26", hips[1], "hip_corner_b", counts, failures, "hip ridge br")
	if front_r <= 0 or back_r <= 0 or left_b <= 0 or right_b <= 0:
		failures.append({"context": "hip walls", "profile_id": "wall", "reason": "UNEXPECTED"})


static func _hip_side(world: ConstructionWorld, target_uid: int, anchor_id: String,
		expected_apex: Vector2, counts: Dictionary, failures: Array[Dictionary],
		context: String) -> int:
	if target_uid <= 0:
		failures.append({"context": context, "profile_id": "roof_hip_2m_26", "reason": "NO_TARGET"})
		return 0
	var yaw := _choose_yaw_for_apex(world, "roof_hip_2m_26", target_uid, anchor_id, expected_apex)
	return _anchor(world, "roof_hip_2m_26", target_uid, anchor_id, counts, failures, context, yaw)


# ---------- 6 open post shelter 45 ----------

static func _build_open_shelter(world: ConstructionWorld, counts: Dictionary,
		failures: Array[Dictionary]) -> void:
	var bay_a := _bay(world, 9.0, -1.0, counts, failures, "shelter bay a")
	var bay_b := _bay(world, 9.0, 1.0, counts, failures, "shelter bay b")
	var fa: int = bay_a["floor"]
	var fb: int = bay_b["floor"]
	if fa <= 0 or fb <= 0:
		return
	var post_fl := _anchor(world, "post", fa, "post_nw", counts, failures, "shelter post fl")
	var post_fr := _anchor(world, "post", fa, "post_ne", counts, failures, "shelter post fr")
	var post_bl := _anchor(world, "post", fb, "post_sw", counts, failures, "shelter post bl")
	var post_br := _anchor(world, "post", fb, "post_se", counts, failures, "shelter post br")
	var beam_front := _anchor(world, "beam_2m", post_fl, "beam_px", counts, failures, "shelter beam front")
	_anchor(world, "beam_2m", post_bl, "beam_px", counts, failures, "shelter beam back")
	# Side beams along Z spanning both bays from front posts.
	var side_l_1 := _anchor(world, "beam_2m", post_fl, "beam_pz", counts, failures, "shelter side l1")
	_anchor(world, "beam_2m", side_l_1, "end_b", counts, failures, "shelter side l2")
	var side_r_1 := _anchor(world, "beam_2m", post_fr, "beam_pz", counts, failures, "shelter side r1")
	_anchor(world, "beam_2m", side_r_1, "end_b", counts, failures, "shelter side r2")
	_gable_roof(world, 45, 2, beam_front, "top_center", counts, failures,
		"shelter roof", {"cap": true, "rafters": true})


# ---------- 7 multi-height ----------

static func _build_multi_height(world: ConstructionWorld, counts: Dictionary,
		failures: Array[Dictionary]) -> void:
	var tower := _bay(world, -10.0, 9.0, counts, failures, "multi tower bay")
	var low := _bay(world, -8.0, 9.0, counts, failures, "multi low bay")
	var ft: int = tower["floor"]
	var fl: int = low["floor"]
	if ft <= 0 or fl <= 0:
		return
	var t_front := _wall(world, ft, "wall_n", "wall", counts, failures, "multi tower front")
	var t_back := _wall(world, ft, "wall_s", "wall", counts, failures, "multi tower back")
	var t_left := _wall(world, ft, "wall_w", "wall", counts, failures, "multi tower left")
	var t_right := _wall(world, ft, "wall_e", "wall", counts, failures, "multi tower right")
	# Upper floor on ground wall top.
	var upper_floor := _anchor(world, "floor", t_front, "top_center", counts, failures, "multi upper floor")
	var ut_front := 0
	var ut_back := 0
	var ut_left := 0
	var ut_right := 0
	var ut_floor_uid := 0
	if upper_floor > 0:
		# Upper floor must be at y=UPPER_FLOOR_Y; the floor support anchor on the
		# wall top places it at wall top = 2.94.
		ut_floor_uid = upper_floor
		ut_front = _wall(world, ut_floor_uid, "wall_n", "wall", counts, failures, "multi upper front")
		ut_back = _wall(world, ut_floor_uid, "wall_s", "wall", counts, failures, "multi upper back")
		ut_left = _wall(world, ut_floor_uid, "wall_w", "wall", counts, failures, "multi upper left")
		ut_right = _wall(world, ut_floor_uid, "wall_e", "wall", counts, failures, "multi upper right")
		_gable_roof(world, 26, 1, ut_front, "top_center", counts, failures,
			"multi tower roof", {"cap": true})
		_try_attempts(world, "roof_gable_2m_26", [[ut_left, "gable_half_26", 0], [ut_left, "gable_mono_26", 0]],
			counts, failures, "multi tower gable left")
		_try_attempts(world, "roof_gable_2m_26", [[ut_right, "gable_half_26", 0], [ut_right, "gable_mono_26", 0]],
			counts, failures, "multi tower gable right")
	# Low bay single storey: front/back and outer wall only; shares tower wall on west.
	var l_front := _wall(world, fl, "wall_n", "wall", counts, failures, "multi low front")
	var l_back := _wall(world, fl, "wall_s", "wall", counts, failures, "multi low back")
	var l_right := _wall(world, fl, "wall_e", "wall", counts, failures, "multi low right")
	_gable_roof(world, 26, 1, l_front, "top_center", counts, failures,
		"multi low roof", {"cap": true})
	_try_attempts(world, "roof_gable_2m_26", [[l_right, "gable_half_26", 0], [l_right, "gable_mono_26", 0]],
		counts, failures, "multi low gable")
	if t_back < 0 or t_left < 0 or t_right < 0:
		failures.append({"context": "multi tower walls", "profile_id": "wall", "reason": "UNEXPECTED"})


# ---------- 8 accessible attic ----------

static func _build_accessible_attic(world: ConstructionWorld, counts: Dictionary,
		failures: Array[Dictionary]) -> void:
	# Single-storey 6 x 4 m open-under-roof attic house: no ceiling collider, the
	# whole interior under the gable roof is directly accessible through the
	# front door (walk-in attic/loft). Three slope modules per side demonstrate
	# multi-width assembly and gables span the full 4 m roof depth.
	var xs: Array[float] = [-2.0, 0.0, 2.0]
	var zs: Array[float] = [8.0, 10.0]
	var floors: Dictionary = {}
	for z: float in zs:
		for x: float in xs:
			var bay := _bay(world, x, z, counts, failures, "attic bay %.0f,%.0f" % [x, z])
			floors[Vector2(x, z)] = int(bay["floor"])
	if int(floors[Vector2(0, 8)]) <= 0:
		return
	var front_walls: Dictionary = {}
	var back_walls: Dictionary = {}
	var side_west: Dictionary = {}
	var side_east: Dictionary = {}
	for x: float in xs:
		front_walls[x] = _wall(world, int(floors[Vector2(x, 8)]), "wall_n",
			"door_frame" if is_equal_approx(x, 0.0) else "wall", counts, failures, "attic front %.0f" % x)
		back_walls[x] = _wall(world, int(floors[Vector2(x, 10)]), "wall_s", "wall",
			counts, failures, "attic back %.0f" % x)
	for z: float in zs:
		side_west[z] = _wall(world, int(floors[Vector2(-2, z)]), "wall_w", "wall",
			counts, failures, "attic west %.0f" % z)
		side_east[z] = _wall(world, int(floors[Vector2(2, z)]), "wall_e", "wall",
			counts, failures, "attic east %.0f" % z)
	for x: float in xs:
		_gable_roof(world, 26, 2, int(front_walls[x]), "top_center", counts, failures,
			"attic roof x=%.0f" % x, {})
	_place_expected(world, "roof_gable_4m_26", [
		[int(side_west[8.0]), "gable_join_b"], [int(side_west[10.0]), "gable_join_a"],
		[int(side_west[8.0]), "gable_join_a"], [int(side_west[10.0]), "gable_join_b"],
	], Vector3(-3.0, 2.94, 9.0), counts, failures, "attic gable west")
	_place_expected(world, "roof_gable_4m_26", [
		[int(side_east[8.0]), "gable_join_b"], [int(side_east[10.0]), "gable_join_a"],
		[int(side_east[8.0]), "gable_join_a"], [int(side_east[10.0]), "gable_join_b"],
	], Vector3(3.0, 2.94, 9.0), counts, failures, "attic gable east")
	if int(back_walls[0.0]) <= 0:
		failures.append({"context": "attic back walls", "profile_id": "wall", "reason": "UNEXPECTED"})


# ---------- 9 covered terrace ----------

static func _build_covered_terrace(world: ConstructionWorld, counts: Dictionary,
		failures: Array[Dictionary]) -> void:
	var bay := _bay(world, 9.0, 9.0, counts, failures, "terrace bay")
	var floor_uid: int = bay["floor"]
	if floor_uid <= 0:
		return
	var post_fl := _anchor(world, "post", floor_uid, "post_nw", counts, failures, "terrace post fl")
	var post_fr := _anchor(world, "post", floor_uid, "post_ne", counts, failures, "terrace post fr")
	var post_bl := _anchor(world, "post", floor_uid, "post_sw", counts, failures, "terrace post bl")
	var post_br := _anchor(world, "post", floor_uid, "post_se", counts, failures, "terrace post br")
	var beam_front := _anchor(world, "beam_2m", post_fl, "beam_px", counts, failures, "terrace beam front")
	_anchor(world, "beam_2m", post_bl, "beam_px", counts, failures, "terrace beam back")
	if post_fr < 0 or post_br < 0:
		failures.append({"context": "terrace posts", "profile_id": "post", "reason": "UNEXPECTED"})
	_gable_roof(world, 26, 1, beam_front, "top_center", counts, failures,
		"terrace roof", {"cap": true, "overhangs": true})


static func _add_label(world: ConstructionWorld, text: String, position: Vector3) -> void:
	var label := Label3D.new()
	label.name = "ZoneLabel_%d" % world.get_child_count()
	label.text = text
	label.position = position
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 30
	label.pixel_size = 0.008
	label.modulate = Color(0.70, 0.93, 1.0, 1.0)
	label.outline_modulate = Color(0.05, 0.05, 0.05, 0.9)
	label.outline_size = 8
	world.add_child(label)
