extends SceneTree

## P0.1.6 experimental roof checks. Verifies the roof contract addendum and
## proposal profiles, 26/45 degree geometry vs the 2 m grid, provisional
## visuals and convex collisions, radial "Toits" category, snapping on
## walls/posts/beams/other roof pieces, order-independent gable assembly,
## dismantling/clearance, and the six-zone review scene. V2 and production
## profile documents remain unchanged.

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const State = preload("res://systems/construction/construction_state.gd")
const Placement = preload("res://systems/construction/construction_placement.gd")
const Factory = preload("res://systems/construction/construction_piece_factory.gd")
const Radial = preload("res://ui/construction/construction_radial.gd")
const WorldRoof = preload("res://labs/construction_lab/construction_world_p016.gd")

const V1_PROFILES := "res://systems/construction/construction_profiles_axis_v1.json"
const V2_PROFILES := "res://systems/construction/construction_profiles_axis_v2_roof.json"
const P016_SCENE := "res://labs/construction_lab/construction_recette_p016.tscn"
const EW_BASIS := Basis(Vector3.UP, -PI * 0.5)
const ROT_180 := Basis(Vector3.UP, PI)

const ROOF_PROFILE_IDS: Array[String] = [
	"roof_slope_2m_26", "roof_slope_2m_45",
	"roof_half_2m_26", "roof_half_2m_45",
	"roof_slope_1m_26", "roof_slope_1m_45",
	"roof_overhang_2m_26", "roof_overhang_2m_45",
	"roof_ridge_2m_26", "roof_ridge_2m_45",
	"roof_gable_4m_26", "roof_gable_4m_45",
	"roof_rafter_2m_26", "roof_rafter_2m_45",
	"roof_ridge_beam_2m",
]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _frames(count: int) -> void:
	for index in count:
		await physics_frame


func _run() -> void:
	create_timer(180.0).timeout.connect(func(): quit(1))
	_check_contract_and_profiles()
	_check_visuals_and_colliders()
	await _check_radial_categories()
	await _check_snapping_on_supports_and_roof_pieces()
	await _check_gable_and_ridge_beam_snapping()
	await _check_order_independence()
	await _check_p016_review_scene()
	print("Construction P0.1.6: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_contract_and_profiles() -> void:
	var v1 := Catalog.new()
	_expect(v1.load_file(V1_PROFILES) == OK and v1.size() == 13,
		"V2 axis profiles keep loading 13 profiles and stay unchanged")
	var v1_wall := v1.profile("wall")
	var v1_top := _find_anchor(v1_wall, "top_center")
	_expect(not _accepts_all(v1_top, ["roof_slope"]),
		"V2 profile file does not accept roof roles (P0.1.5 contract untouched)")
	var v1_raw := _read_json(V1_PROFILES)
	var v1_contract: Dictionary = v1_raw.get("contract", {})
	_expect(str(v1_contract.get("version", "")) == "2.0.0-proposal"
		and v1_contract.get("assembly_compatibility", {}).has("roof_future"),
		"V2 contract keeps version 2.0.0-proposal and roof_future note")
	var catalog := Catalog.new()
	_expect(catalog.load_file(V2_PROFILES) == OK and catalog.size() == 28,
		"P0.1.6 roof proposal loads 28 profiles (13 base + 15 roof)")
	var raw := _read_json(V2_PROFILES)
	var contract: Dictionary = raw.get("contract", {})
	var roof_contract: Dictionary = contract.get("roof_contract", {})
	_expect(str(contract.get("version", "")) == "2.0.0-roof-proposal"
		and str(roof_contract.get("status", "")) == "proposed_experimental_not_adopted"
		and str(contract.get("base_contract", "")).contains("construction_profiles_axis_v1.json"),
		"Roof contract addendum is versioned, proposed and references the untouched V2 base")
	var module: Dictionary = roof_contract.get("structural_module", {})
	var tan26 := tan(deg_to_rad(26.0))
	var tan45 := tan(deg_to_rad(45.0))
	_expect(absf(float(module.get("horizontal_run_m", 0.0)) - 2.0) <= 0.0001
		and absf(float(module.get("rise_26deg_full_run_m", 0.0)) - 2.0 * tan26) <= 0.0001
		and absf(float(module.get("rise_45deg_full_run_m", 0.0)) - 2.0 * tan45) <= 0.0001
		and absf(float(module.get("rise_26deg_half_run_m", 0.0)) - tan26) <= 0.0001,
		"Contract states 2.00 m runs and rise = run * tan(pitch) for 26/45 degrees")
	var expected := {
		"roof_slope_2m_26": [2.0, 2.0, 0.975708],
		"roof_slope_2m_45": [2.0, 2.0, 2.0],
		"roof_half_2m_26": [1.0, 2.0, 0.975708],
		"roof_half_2m_45": [1.0, 2.0, 2.0],
		"roof_slope_1m_26": [2.0, 1.0, 0.487854],
		"roof_slope_1m_45": [2.0, 1.0, 1.0],
		"roof_overhang_2m_26": [2.0, 0.6, 0.292629],
		"roof_overhang_2m_45": [2.0, 0.6, 0.6],
		"roof_gable_4m_26": [4.0, 2.0, 0.975708],
		"roof_gable_4m_45": [4.0, 2.0, 2.0],
	}
	for profile_id: String in expected:
		var profile := catalog.profile(profile_id)
		var values: Array = expected[profile_id]
		var meta: Dictionary = profile.get("roof", {})
		_expect(absf(float(meta.get("width_m", 0.0)) - float(values[0])) <= 0.001
			and absf(float(meta.get("run_m", 0.0)) - float(values[1])) <= 0.001
			and absf(float(meta.get("rise_m", 0.0)) - float(values[2])) <= 0.001,
			"%s matches width %.2f m, run %.2f m and rise %.4f m" % [
				profile_id, float(values[0]), float(values[1]), float(values[2])])
	for profile_id: String in ROOF_PROFILE_IDS:
		var profile := catalog.profile(profile_id)
		_expect(str(profile.get("category", "")) == "roofs"
			and bool(profile.get("ground_allowed", true)) == false
			and not (profile.get("anchors", []) as Array).is_empty(),
			"%s is a non-ground roof profile with sockets" % profile_id)
	var slope26 := catalog.profile("roof_slope_2m_26")
	var slope45 := catalog.profile("roof_slope_2m_45")
	_expect(absf(float((slope45["roof"] as Dictionary).get("rise_m", 0.0)) - 2.0) <= 0.001
		and absf(float((slope26["roof"] as Dictionary).get("rise_m", 0.0)) - 2.0 * tan26) <= 0.001,
		"45 degree module rises 2.00 m versus 2.00*tan(26) = 0.9757 m for 26 degree")
	var wall := catalog.profile("wall")
	_expect(_find_anchor(wall, "gable_join_a").size() > 0
		and _find_anchor(wall, "gable_join_b").size() > 0
		and _accepts_all(_find_anchor(wall, "top_center"), ["roof_slope", "roof_rafter"]),
		"Wall-like tops accept roof slopes/rafters and expose gable edge joins")
	_expect(_accepts_all(_find_anchor(catalog.profile("post"), "top"), ["roof_slope", "roof_rafter"])
		and _accepts_all(_find_anchor(catalog.profile("beam_2m"), "top_center"), ["roof_slope"]),
		"Post and beam tops accept roof sockets for free construction without a truss")
	var slope_meta: Dictionary = slope26.get("roof", {})
	var expected_vertical := 0.12 / cos(deg_to_rad(26.0))
	_expect(absf(float(slope_meta.get("vertical_thickness_m", 0.0)) - expected_vertical) <= 0.0005
		and absf(float(slope_meta.get("top_eave_y", 0.0)) - expected_vertical) <= 0.0005
		and not bool(roof_contract.get("accessibility", {}).get("mandatory_truss", true)),
		"Contract documents vertical thickness = 0.12/cos(pitch) and no mandatory truss")
	var limits: Array = roof_contract.get("known_limits", [])
	var limits_text := " ".join(limits)
	_expect(limits_text.contains("valley") and limits_text.contains("No final Asset Factory"),
		"Contract records valley/hip limits and provisional-asset status honestly")


func _check_visuals_and_colliders() -> void:
	var catalog := Catalog.new()
	catalog.load_file(V2_PROFILES)
	var slope26 := catalog.profile("roof_slope_2m_26")
	var slope45 := catalog.profile("roof_slope_2m_45")
	var sets26 := Factory.convex_colliders(slope26)
	_expect(sets26.size() == 1 and sets26[0].size() == 8,
		"Slope profile exposes one 8-point convex prism collider")
	if sets26.size() == 1:
		var points := sets26[0]
		var min_point := Vector3(INF, INF, INF)
		var max_point := Vector3(-INF, -INF, -INF)
		for point: Vector3 in points:
			min_point = min_point.min(point)
			max_point = max_point.max(point)
		var expected_height := float(slope26["roof"]["top_ridge_y"])
		_expect(_near(Vector3(min_point.x, 0.0, min_point.z), Vector3(-1.0, 0.0, -1.0), 0.002)
			and _near(Vector3(max_point.x, max_point.y, max_point.z),
				Vector3(1.0, expected_height, 1.0), 0.002),
			"26 degree collider spans 2.00 m x 2.00 m run and vertical thickness + rise")
	var body26 := Factory.build_body(slope26)
	var convex_count := 0
	for child: Node in body26.get_children():
		if child is CollisionShape3D:
			var shape := (child as CollisionShape3D).shape
			if shape is ConvexPolygonShape3D:
				convex_count += 1
	_expect(convex_count == 1,
		"Placed slope body uses ConvexPolygonShape3D instead of an AABB box")
	body26.free()
	var visual26 := Factory.build_visual(slope26)
	var box26 := _root_aabb(visual26)
	visual26.free()
	_expect(_near_float(box26.position.x, -1.0, 0.01) and _near_float(box26.end.x, 1.0, 0.01)
		and _near_float(box26.end.y, float(slope26["roof"]["top_ridge_y"]), 0.015)
		and absf(box26.position.z) < 1.09 and absf(box26.end.z) < 1.09,
		"Provisional slope visual matches the 2 m module envelope and top ridge line")
	var visual45 := Factory.build_visual(slope45)
	var box45 := _root_aabb(visual45)
	visual45.free()
	var expected_delta := (float((slope45["roof"] as Dictionary)["top_ridge_y"])
		- float((slope26["roof"] as Dictionary)["top_ridge_y"]))
	_expect(_near_float(box26.end.y, float((slope26["roof"] as Dictionary)["top_ridge_y"]), 0.015)
		and _near_float(box45.end.y, float((slope45["roof"] as Dictionary)["top_ridge_y"]), 0.015)
		and _near_float(box45.end.y - box26.end.y, expected_delta, 0.02),
		"45 degree visual top line sits at 2.1697 m versus 1.1092 m for 26 degree (vertical thickness + rise)")
	var gable := catalog.profile("roof_gable_4m_26")
	var gable_sets := Factory.convex_colliders(gable)
	_expect(gable_sets.size() == 1 and gable_sets[0].size() == 6,
		"Gable wall exposes one triangular prism convex collider")
	if gable_sets.size() == 1:
		var apex_count := 0
		for point: Vector3 in gable_sets[0]:
			if point.y > 0.9:
				apex_count += 1
		_expect(apex_count == 2, "Gable prism has front and back apex points at rise height")
	var gable_visual := Factory.build_visual(gable)
	var gable_box := _root_aabb(gable_visual)
	gable_visual.free()
	_expect(_near_float(gable_box.position.x, -2.0, 0.01) and _near_float(gable_box.end.x, 2.0, 0.01)
		and _near_float(gable_box.end.y, float(gable["roof"]["rise_m"]), 0.01)
		and _near_float(gable_box.size.z, 0.14, 0.01),
		"Gable visual is a 4.00 m wide, 0.14 m thick triangle at roof rise")
	var cap := catalog.profile("roof_ridge_2m_26")
	var cap_sets := Factory.convex_colliders(cap)
	_expect(cap_sets.size() == 2 and Factory.convex_colliders(catalog.profile("roof_ridge_2m_45")).size() == 2,
		"Ridge caps use two convex prism arms matching the slope pitch")
	var cap_body := Factory.build_body(cap)
	var cap_shapes := 0
	for child: Node in cap_body.get_children():
		if child is CollisionShape3D:
			cap_shapes += 1
	_expect(cap_shapes == 2, "Ridge cap body carries one collider per arm")
	cap_body.free()
	var beam := catalog.profile("roof_ridge_beam_2m")
	_expect(Factory.convex_colliders(beam).is_empty()
		and Factory.collision_boxes(beam).size() == 1
		and _near(Factory.collision_boxes(beam)[0]["size"], Vector3(2.0, 0.22, 0.22), 0.001),
		"Ridge beam uses the 2.00 x 0.22 x 0.22 m box collider")


func _check_radial_categories() -> void:
	var v1 := Catalog.new()
	v1.load_file(V1_PROFILES)
	var radial_v1 := Radial.new()
	root.add_child(radial_v1)
	var error_v1 := radial_v1.configure(v1)
	await _frames(1)
	var snap_v1 := radial_v1.snapshot()
	_expect(error_v1 == OK and snap_v1.size() == 7
		and not str((snap_v1[6] as Dictionary).get("id", "")).begins_with("roofs")
		and str((snap_v1[6] as Dictionary).get("id", "")) == "furniture",
		"P0.1.4/P0.1.5 radial still exposes exactly seven categories")
	radial_v1.queue_free()
	var v2 := Catalog.new()
	v2.load_file(V2_PROFILES)
	var radial_v2 := Radial.new()
	root.add_child(radial_v2)
	var error_v2 := radial_v2.configure(v2)
	await _frames(1)
	var snap_v2 := radial_v2.snapshot()
	var roofs: Dictionary = snap_v2[snap_v2.size() - 1] if not snap_v2.is_empty() else {}
	_expect(error_v2 == OK and snap_v2.size() == 8
		and str(roofs.get("id", "")) == "roofs"
		and str(roofs.get("label", "")) == "Toits"
		and (roofs.get("entries", []) as Array).size() == 15,
		"Roof contract radial adds an eighth 'Toits' category with 15 roof pieces")
	_expect(radial_v2.select_profile("roof_slope_2m_26")
		and radial_v2.selected_category_id() == "roofs"
		and radial_v2.selected_profile_id() == "roof_slope_2m_26",
		"Radial selects roof pieces inside the Toits category")
	radial_v2.queue_free()
	await _frames(1)


func _check_snapping_on_supports_and_roof_pieces() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var floor_uid := world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.30, 0.0)))
	var wall_uid := world.place_for_recipe("wall", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.44, 0.0)))
	_expect(floor_uid > 0 and wall_uid > 0, "Wall support fixture places on the lab floor")
	await _frames(2)
	var first := _place_via_anchor(world, "roof_slope_2m_26", wall_uid, "top_center")
	var first_profile := world.catalog.profile("roof_slope_2m_26")
	_expect(_solution_ok(first) and str(first.get("target_anchor", "")) == "top_center"
		and str(first.get("piece_anchor", "")) == "wall_support"
		and _near((first["transform"] as Transform3D).origin, Vector3(0.0, 2.94, 1.0), 0.004)
		and _near((first["transform"] as Transform3D).basis.x, Vector3.RIGHT, 0.004),
		"26 degree slope snaps intuitively on the wall top at eave datum (z=0 wall)")
	await _frames(1)
	var first_uid := int(first.get("uid", 0))
	if first_uid <= 0:
		await _cleanup(ctx)
		return
	var second := _place_via_anchor(world, "roof_slope_2m_26", first_uid, "ridge_join")
	var second_xf: Transform3D = second.get("transform", Transform3D.IDENTITY)
	_expect(_solution_ok(second) and str(second.get("target_anchor", "")) == "ridge_join"
		and str(second.get("piece_anchor", "")) == "ridge_join"
		and (first["transform"] as Transform3D).basis.is_equal_approx(Basis.IDENTITY)
		and second_xf.basis.is_equal_approx(ROT_180)
		and _near(second_xf.origin, Vector3(0.0, 2.94, 3.0), 0.004),
		"Opposite slope snaps on the first slope ridge socket upright, yawed 180 degrees")
	var ridge_local := _anchor_pos(_find_anchor(first_profile, "ridge_join"))
	var first_ridge: Vector3 = (first["transform"] as Transform3D) * ridge_local
	var second_ridge: Vector3 = second_xf * ridge_local
	_expect(_near(first_ridge, second_ridge, 0.003)
		and absf(first_ridge.z - 2.0) <= 0.003,
		"Both slopes meet exactly on the ridge line at z=2.00 m")
	await _frames(1)
	var second_uid := int(second.get("uid", 0))
	var cap := _place_via_anchor(world, "roof_ridge_2m_26", first_uid, "ridge_cap")
	_expect(_solution_ok(cap) and str(cap.get("target_anchor", "")) == "ridge_cap"
		and str(cap.get("piece_anchor", "")) == "base"
		and _near((cap["transform"] as Transform3D).origin, Vector3(0.0, 3.8834, 2.0), 0.005),
		"Ridge cap snaps centered on the ridge top of the slope pair")
	await _frames(1)
	var overhang := _place_via_anchor(world, "roof_overhang_2m_26", first_uid, "eave_join")
	_expect(_solution_ok(overhang) and str(overhang.get("target_anchor", "")) == "eave_join"
		and str(overhang.get("piece_anchor", "")) == "attach_eave"
		and _near((overhang["transform"] as Transform3D).origin, Vector3(0.0, 2.647371, -0.3), 0.005),
		"Overhang snaps on the eave socket and continues 0.60 m outward below the eave")
	await _frames(1)
	var side := _place_via_anchor(world, "roof_slope_2m_26", first_uid, "side_px")
	_expect(_solution_ok(side) and str(side.get("target_anchor", "")) == "side_px"
		and str(side.get("piece_anchor", "")) == "side_nx"
		and _near((side["transform"] as Transform3D).origin, Vector3(2.0, 2.94, 1.0), 0.004),
		"Slope extends sideways by 2.00 m on the side socket (modular eave width)")
	await _frames(1)
	var back_overhang_placed := _place_via_anchor(world, "roof_overhang_2m_26", second_uid, "eave_join")
	_expect(_solution_ok(back_overhang_placed)
		and _near((back_overhang_placed["transform"] as Transform3D).origin,
			Vector3(0.0, 2.647371, 4.3), 0.006),
		"Second overhang attaches to the yawed opposite slope eave outside the building")
	await _frames(1)
	# Dismantling one slope node leaves the other pieces intact.
	var before_count := world.state.piece_count()
	var dismantled := world.try_dismantle(second_uid)
	_expect(bool(dismantled.get("ok", false)) and world.state.piece_count() == before_count - 1
		and world.state.contains(first_uid) and world.state.contains(int(cap.get("uid", 0))),
		"Dismantling one roof slope is targeted and leaves ridge cap/other slope intact")
	await _cleanup(ctx)

	var support_ctx := await _make_context()
	var support_world: ConstructionWorld = support_ctx["world"]
	var post_uid := support_world.place_for_recipe("post", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.44, 0.0)))
	support_world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.30, 0.0)))
	var beam_uid := support_world.place_for_recipe("beam_2m", Transform3D(Basis.IDENTITY, Vector3(4.0, 2.72, 0.0)))
	var post2_uid := support_world.place_for_recipe("post", Transform3D(Basis.IDENTITY, Vector3(8.0, 0.44, 0.0)))
	var post3_uid := support_world.place_for_recipe("post", Transform3D(Basis.IDENTITY, Vector3(12.0, 0.44, 0.0)))
	await _frames(2)
	var on_post := _place_via_anchor(support_world, "roof_slope_2m_45", post_uid, "top")
	_expect(_solution_ok(on_post) and _near((on_post["transform"] as Transform3D).origin,
		Vector3(0.0, 2.94, 1.0), 0.004)
		and (on_post["transform"] as Transform3D).basis.is_equal_approx(Basis.IDENTITY),
		"45 degree slope snaps on a post top without any truss or wall")
	await _frames(1)
	var on_beam := _place_via_anchor(support_world, "roof_slope_2m_26", beam_uid, "top_center")
	_expect(_solution_ok(on_beam) and str(on_beam.get("target_anchor", "")) == "top_center"
		and _near((on_beam["transform"] as Transform3D).origin, Vector3(4.0, 2.94, 1.0), 0.004),
		"Slope snaps on a beam top axis at the same +2.50 m wall-top datum")
	await _frames(1)
	var rafter := _place_via_anchor(support_world, "roof_rafter_2m_26", post2_uid, "top")
	_expect(_solution_ok(rafter) and _near((rafter["transform"] as Transform3D).origin,
		Vector3(8.0, 2.94, 1.0), 0.004),
		"Inclined rafter snaps on a post top with the shared slope frame")
	await _frames(1)
	var ridge_beam := _place_via_anchor(support_world, "roof_ridge_beam_2m", post3_uid, "top")
	_expect(_solution_ok(ridge_beam) and _near((ridge_beam["transform"] as Transform3D).origin,
		Vector3(12.0, 2.94, 0.0), 0.004),
		"Horizontal ridge beam snaps on a post top")
	await _frames(1)
	var beam_ext := _place_via_anchor(support_world, "roof_ridge_beam_2m",
		int(ridge_beam.get("uid", 0)), "end_b")
	_expect(_solution_ok(beam_ext) and str(beam_ext.get("target_anchor", "")) == "end_b"
		and str(beam_ext.get("piece_anchor", "")) == "end_a"
		and _near((beam_ext["transform"] as Transform3D).origin, Vector3(14.0, 2.94, 0.0), 0.004),
		"Ridge beam extends end-to-end in 2.00 m modules")
	await _cleanup(support_ctx)


func _check_gable_and_ridge_beam_snapping() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var wall_a := world.place_for_recipe("wall", Transform3D(EW_BASIS, Vector3(-1.0, 0.44, 0.0)))
	var wall_b := world.place_for_recipe("wall", Transform3D(EW_BASIS, Vector3(-1.0, 0.44, 2.0)))
	var floor_uid := world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(-1.0, 0.30, 0.0)))
	await _frames(2)
	var gable := _place_via_anchor(world, "roof_gable_4m_26", wall_a, "gable_join_b")
	var gable_xf: Transform3D = gable.get("transform", Transform3D.IDENTITY)
	_expect(_solution_ok(gable) and floor_uid > 0 and wall_b > 0
		and str(gable.get("piece_anchor", "")) == "base"
		and _near(gable_xf.origin, Vector3(-1.0, 2.94, 1.0), 0.004)
		and gable_xf.basis.is_equal_approx(EW_BASIS),
		"Gable wall snaps on the shared wall-top edge between two side wall modules")
	_expect(not _accepts_all(_find_anchor(world.catalog.profile("wall"), "top_center"), ["roof_gable"]),
		"Gable walls use dedicated wall-edge sockets instead of the wall top centre")
	await _cleanup(ctx)


func _check_order_independence() -> void:
	var order_a := await _build_roof_order_scene(true)
	var order_b := await _build_roof_order_scene(false)
	_expect(bool(order_a["ok"]) and bool(order_b["ok"]),
		"Two-pane roof assembles via either slope first (order independence)")
	if bool(order_a["ok"]) and bool(order_b["ok"]):
		if not _same_signature(order_a["signature"], order_b["signature"]):
			print("  A=", order_a["signature"], " B=", order_b["signature"])
		_expect(_same_signature(order_a["signature"], order_b["signature"]),
			"Both assembly orders converge to identical roof piece origins/profiles")
		_expect(_near(order_a["first_origin"], Vector3(0.0, 2.94, 0.0), 0.004)
			and _near(order_a["second_origin"], Vector3(0.0, 2.94, 2.0), 0.004)
			and _near(order_a["cap_origin"], Vector3(0.0, 3.8834, 1.0), 0.005)
			and _near(order_a["front_overhang_origin"], Vector3(0.0, 2.647371, -1.3), 0.005)
			and _near(order_a["back_overhang_origin"], Vector3(0.0, 2.647371, 3.3), 0.005),
			"Roof converged origins match the 2.94 wall-top datum and 26 degree rise")


func _build_roof_order_scene(slope_first: bool) -> Dictionary:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.30, 0.0)))
	world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.30, 2.0)))
	var front_wall := world.place_for_recipe("wall", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.44, -1.0)))
	var back_wall := world.place_for_recipe("wall", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.44, 3.0)))
	await _frames(2)
	var ok := front_wall > 0 and back_wall > 0
	var first_uid := 0
	var second_uid := 0
	var first_res: Dictionary = {}
	var second_res: Dictionary = {}
	var cap_res: Dictionary = {}
	if slope_first:
		first_res = _place_via_anchor(world, "roof_slope_2m_26", front_wall, "top_center")
		ok = ok and _solution_ok(first_res)
		first_uid = int(first_res.get("uid", 0))
		await _frames(1)
		second_res = _place_via_anchor(world, "roof_slope_2m_26", first_uid, "ridge_join")
		ok = ok and _solution_ok(second_res)
		second_uid = int(second_res.get("uid", 0))
		await _frames(1)
		cap_res = _place_via_anchor(world, "roof_ridge_2m_26", first_uid, "ridge_cap")
	else:
		second_res = _place_via_anchor(world, "roof_slope_2m_26", back_wall, "top_center", 2)
		ok = ok and _solution_ok(second_res)
		second_uid = int(second_res.get("uid", 0))
		await _frames(1)
		first_res = _place_via_anchor(world, "roof_slope_2m_26", second_uid, "ridge_join")
		ok = ok and _solution_ok(first_res)
		first_uid = int(first_res.get("uid", 0))
		await _frames(1)
		cap_res = _place_via_anchor(world, "roof_ridge_2m_26", first_uid, "ridge_cap")
	ok = ok and _solution_ok(cap_res)
	await _frames(1)
	var front_overhang := _place_via_anchor(world, "roof_overhang_2m_26", first_uid, "eave_join")
	await _frames(1)
	var back_overhang := _place_via_anchor(world, "roof_overhang_2m_26", second_uid, "eave_join")
	ok = ok and _solution_ok(front_overhang) and _solution_ok(back_overhang)
	var signature: Array[String] = []
	for profile_id: String in ["roof_slope_2m_26", "roof_ridge_2m_26", "roof_overhang_2m_26"]:
		for piece: Dictionary in world.state.pieces():
			if str(piece.get("profile_id", "")) != profile_id:
				continue
			var origin: Vector3 = (piece["transform"] as Transform3D).origin
			signature.append("%s@%.3f,%.3f,%.3f" % [profile_id,
				_sanitize_coord(origin.x), _sanitize_coord(origin.y), _sanitize_coord(origin.z)])
	signature.sort()
	var piece_count := world.state.piece_count()
	await _cleanup(ctx)
	var first_xf: Transform3D = first_res.get("transform", Transform3D.IDENTITY)
	var second_xf: Transform3D = second_res.get("transform", Transform3D.IDENTITY)
	var cap_xf: Transform3D = cap_res.get("transform", Transform3D.IDENTITY)
	var front_xf: Transform3D = front_overhang.get("transform", Transform3D.IDENTITY)
	var back_xf: Transform3D = back_overhang.get("transform", Transform3D.IDENTITY)
	return {
		"ok": ok and piece_count == 9,
		"signature": signature,
		"first_origin": first_xf.origin,
		"second_origin": second_xf.origin,
		"cap_origin": cap_xf.origin,
		"front_overhang_origin": front_xf.origin,
		"back_overhang_origin": back_xf.origin,
	}


func _check_p016_review_scene() -> void:
	var packed := load(P016_SCENE) as PackedScene
	_expect(packed != null, "P0.1.6 roof review scene loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(10)
	var world := scene.get_node_or_null("World") as ConstructionWorld
	_expect(world != null and world.get_script() == WorldRoof,
		"P0.1.6 scene uses the roof-aware convex world adapter")
	if world == null:
		scene.queue_free()
		await _frames(2)
		return
	var state := world.state
	var counts := _profile_counts(state)
	_expect(state.piece_count() == 121,
		"P0.1.6 scene prebuilds 121 pieces across the six review zones")
	_expect(int(counts.get("roof_slope_2m_26", 0)) == 13
		and int(counts.get("roof_slope_2m_45", 0)) == 2
		and int(counts.get("roof_overhang_2m_26", 0)) == 3
		and int(counts.get("roof_ridge_2m_26", 0)) == 6
		and int(counts.get("roof_ridge_2m_45", 0)) == 1
		and int(counts.get("roof_gable_4m_26", 0)) == 6
		and int(counts.get("roof_rafter_2m_45", 0)) == 4
		and int(counts.get("roof_ridge_beam_2m", 0)) == 2
		and int(counts.get("floor_opening", 0)) == 1 and int(counts.get("stair", 0)) == 1,
		"Scene counts cover 26/45 slopes, overhangs, caps, gables, rafters, ridge beams and attic access")
	_expect(int(counts.get("foundation", 0)) == 14 and int(counts.get("floor", 0)) == 18
		and int(counts.get("wall", 0)) == 35 and int(counts.get("door_frame", 0)) == 3
		and int(counts.get("post", 0)) == 6 and int(counts.get("beam_2m", 0)) == 6,
		"Base axis-2m structures remain coherent under all review roofs")
	var labels: Array[String] = []
	for child: Node in world.get_children():
		if child is Label3D:
			labels.append((child as Label3D).text)
	var label_text := " ".join(labels)
	_expect(labels.size() == 6
		and label_text.contains("MONOPENTE") and label_text.contains("DEUX PENTES")
		and label_text.contains("MAISON EN L") and label_text.contains("POTEAUX 45")
		and label_text.contains("COMBLES ACCESSIBLES") and label_text.contains("ZONE LIBRE"),
		"Six readable zone labels cover monopitch, two-pane, L-house, post shelter, attic and free build")
	var free_zone_piece := false
	for piece: Dictionary in state.pieces():
		var origin: Vector3 = (piece["transform"] as Transform3D).origin
		if origin.x > 0.5 and origin.x < 11.0 and origin.z > 3.0 and origin.z < 10.5:
			free_zone_piece = true
	_expect(not free_zone_piece, "Free-build zone south-east remains empty")
	var player := scene.get_node_or_null("Player") as FpsController
	_expect(player != null and absf(player.max_step_height - 0.46) <= 0.001,
		"Scene keeps the shared FPS controller and lab step height")
	var current_camera := scene.get_viewport().get_camera_3d()
	_expect(current_camera != null and scene.get_node_or_null("Hud") != null,
		"Scene launches with an active review camera and inherited radial/HUD")
	_expect(str(scene.get("_control_mode")) == "FREE_CAMERA"
		and bool(scene.get("_mouse_captured")),
		"Scene starts in captured free review camera mode")
	var radial := scene.get("_radial") as ConstructionRadial
	_expect(radial != null and radial.snapshot().size() == 8
		and str((radial.snapshot()[7] as Dictionary).get("label", "")) == "Toits",
		"Scene radial exposes the eight categories including Toits")
	var roof_body_count := 0
	for piece: Dictionary in state.pieces():
		var profile := world.catalog.profile(str(piece.get("profile_id", "")))
		if str(profile.get("category", "")) == "roofs":
			var body := world.piece_node(int(piece.get("uid", 0)))
			if body != null:
				roof_body_count += 1
	_expect(roof_body_count == 13 + 2 + 3 + 6 + 1 + 6 + 4 + 2,
		"All 37 roof pieces have instantiated collision/visual bodies in the review scene")
	scene.queue_free()
	await _frames(3)


func _make_context() -> Dictionary:
	var catalog := Catalog.new()
	if catalog.load_file(V2_PROFILES) != OK:
		push_error(catalog.last_error)
	var state := State.new(catalog)
	var world := WorldRoof.new()
	root.add_child(world)
	world.setup(catalog, state)
	world.build_environment()
	await _frames(2)
	return {"catalog": catalog, "state": state, "world": world}


func _cleanup(ctx: Dictionary) -> void:
	var world: Node = ctx["world"]
	if world != null and is_instance_valid(world):
		world.queue_free()
	await _frames(1)


func _place_via_anchor(world: ConstructionWorld, profile_id: String, target_uid: int,
		anchor_id: String, yaw_steps: int = 0) -> Dictionary:
	if not world.state.contains(target_uid):
		return {"ok": false, "reason": "NO_TARGET"}
	var target_piece := world.state.piece(target_uid)
	var target_profile := world.catalog.profile(str(target_piece.get("profile_id", "")))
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
	var solution := Placement.resolve(world.catalog, world.state, profile_id, hit,
		yaw_steps, Placement.MODE_SMART)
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


func _solution_ok(solution: Dictionary) -> bool:
	if not bool(solution.get("ok", false)):
		print("  (refusal: %s)" % str(solution.get("reason", "")))
	return bool(solution.get("ok", false))


func _profile_counts(state: ConstructionState) -> Dictionary:
	var counts: Dictionary = {}
	for piece: Dictionary in state.pieces():
		var profile_id := str(piece.get("profile_id", ""))
		counts[profile_id] = int(counts.get(profile_id, 0)) + 1
	return counts


func _read_json(path: String) -> Dictionary:
	var content := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(content)
	if parsed is Dictionary:
		return parsed
	return {}


func _profile_size(profile: Dictionary) -> Vector3:
	var raw: Variant = profile.get("base_size", [])
	if raw is Array and (raw as Array).size() == 3:
		return Vector3(float((raw as Array)[0]), float((raw as Array)[1]), float((raw as Array)[2]))
	return Vector3.ZERO


func _find_anchor(profile: Dictionary, anchor_id: String) -> Dictionary:
	for anchor: Dictionary in profile.get("anchors", []):
		if str(anchor.get("id", "")) == anchor_id:
			return anchor
	return {}


func _anchor_pos(anchor: Dictionary) -> Vector3:
	var raw: Variant = anchor.get("position", [])
	if raw is Array and (raw as Array).size() == 3:
		return Vector3(float((raw as Array)[0]), float((raw as Array)[1]), float((raw as Array)[2]))
	return Vector3.ZERO


func _anchor_normal(anchor: Dictionary) -> Vector3:
	var raw: Variant = anchor.get("normal", [])
	if raw is Array and (raw as Array).size() == 3:
		return Vector3(float((raw as Array)[0]), float((raw as Array)[1]), float((raw as Array)[2]))
	return Vector3.UP


func _accepts_all(anchor: Dictionary, roles: Array[String]) -> bool:
	if anchor.is_empty():
		return false
	var accepts: Array = anchor.get("accepts", [])
	for role: String in roles:
		if not accepts.has(role):
			return false
	return true


func _same_signature(first: Array[String], second: Array[String]) -> bool:
	if first.size() != second.size():
		return false
	for index in range(first.size()):
		if first[index] != second[index]:
			return false
	return true


func _root_aabb(root_node: Node3D) -> AABB:
	var boxes: Array[AABB] = []
	_collect_mesh_boxes(root_node, Transform3D.IDENTITY, boxes)
	return _merge_boxes(boxes)


func _collect_mesh_boxes(node: Node, parent_transform: Transform3D, boxes: Array[AABB]) -> void:
	var transform_value := parent_transform
	if node is Node3D:
		transform_value = parent_transform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		boxes.append(_transform_aabb(mesh_instance.get_aabb(), transform_value))
	for child: Node in node.get_children():
		_collect_mesh_boxes(child, transform_value, boxes)


func _transform_aabb(box: AABB, transform_value: Transform3D) -> AABB:
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for x: float in [box.position.x, box.end.x]:
		for y: float in [box.position.y, box.end.y]:
			for z: float in [box.position.z, box.end.z]:
				var point := transform_value * Vector3(x, y, z)
				minimum = minimum.min(point)
				maximum = maximum.max(point)
	return AABB(minimum, maximum - minimum)


func _merge_boxes(boxes: Array[AABB]) -> AABB:
	if boxes.is_empty():
		return AABB()
	var result := boxes[0]
	for index in range(1, boxes.size()):
		result = result.merge(boxes[index])
	return result


func _sanitize_coord(value: float) -> float:
	return 0.0 if absf(value) < 0.0005 else value


func _near(a: Vector3, b: Vector3, epsilon: float = 0.01) -> bool:
	return a.distance_to(b) <= epsilon


func _near_float(a: float, b: float, epsilon: float) -> bool:
	return absf(a - b) <= epsilon
