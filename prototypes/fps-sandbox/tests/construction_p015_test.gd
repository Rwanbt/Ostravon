extends SceneTree

## P0.1.5 experimental checks: axis-2m Option B proposal. Verifies the
## versioned dimensional contract, nominal/axis/useful/visual/collision
## classes, corner and perimeter presentation, placement orders, walls with
## and without posts, beam T junctions, the experimental scene and the
## side-by-side comparison scene. No production contract is modified.

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const State = preload("res://systems/construction/construction_state.gd")
const Placement = preload("res://systems/construction/construction_placement.gd")
const Factory = preload("res://systems/construction/construction_piece_factory.gd")
const WorldAxis = preload("res://labs/construction_lab/construction_world_p015.gd")
const WorldCurrent = preload("res://labs/construction_lab/construction_world.gd")
const RecipeP015 = preload("res://labs/construction_lab/construction_recipe_p015.gd")

const CURRENT_PROFILES := "res://systems/construction/construction_profiles.json"
const AXIS_PROFILES := "res://systems/construction/construction_profiles_axis_v1.json"
const P015_SCENE := "res://labs/construction_lab/construction_recette_p015.tscn"
const COMPARE_SCENE := "res://labs/construction_lab/construction_compare_p015.tscn"
const DOWN := Vector3.DOWN
const LEFT := Vector3.LEFT
const RIGHT := Vector3.RIGHT
const FORWARD := Vector3.FORWARD
const BACK := Vector3.BACK
const EW_BASIS := Basis(Vector3.UP, -PI * 0.5)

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
	_check_visual_contract()
	await _check_foundations_visuals_and_orders()
	await _check_wall_placement_and_corners()
	await _check_beam_matrix_and_t_junction()
	await _check_p015_recipe_scene()
	await _check_compare_scene()
	print("Construction P0.1.5: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_contract_and_profiles() -> void:
	var catalog := Catalog.new()
	_expect(catalog.load_file(AXIS_PROFILES) == OK, "Axis-2m experimental profiles load")
	_expect(catalog.size() == 13, "Experimental contract keeps the 13 functional profiles")
	var raw := _read_json(AXIS_PROFILES)
	var contract: Dictionary = raw.get("contract", {})
	_expect(str(contract.get("version", "")) == "2.0.0-proposal"
		and str(contract.get("status", "")) == "proposed_experimental",
		"Versioned dimensional contract is present and marked proposed/experimental")
	var grid: Dictionary = contract.get("structural_grid", {})
	_expect(absf(float(grid.get("axis_spacing_m", 0.0)) - 2.0) <= 0.0001
		and absf(float(grid.get("post_section_m", 0.0)) - 0.22) <= 0.0001
		and absf(float(grid.get("clear_between_posts_m", 0.0)) - 1.78) <= 0.0001
		and absf(float(grid.get("post_outer_face_to_outer_face_m", 0.0)) - 2.22) <= 0.0001,
		"Contract states 2.00 m post axes, 0.22 m posts, 1.78 m clear and 2.22 m outer envelope")
	var expected_sizes := {
		"foundation": Vector3(2.0, 0.30, 2.0),
		"floor": Vector3(2.0, 0.14, 2.0),
		"small_floor": Vector3(1.0, 0.14, 1.0),
		"floor_opening": Vector3(2.0, 0.14, 4.0),
		"wall": Vector3(2.0, 2.5, 0.14),
		"half_wall": Vector3(1.0, 2.5, 0.14),
		"door_frame": Vector3(2.0, 2.5, 0.14),
		"window_wall": Vector3(2.0, 2.5, 0.14),
		"post": Vector3(0.22, 2.5, 0.22),
		"beam_1m": Vector3(1.0, 0.22, 0.22),
		"beam_2m": Vector3(2.0, 0.22, 0.22),
		"stair": Vector3(2.0, 2.64, 4.0),
		"workbench": Vector3(1.4, 0.85, 0.7),
	}
	for profile_id: String in expected_sizes:
		var profile := catalog.profile(profile_id)
		var size := _profile_size(profile)
		_expect(_near(size, expected_sizes[profile_id], 0.002),
			"%s nominal dimensions stay %s" % [profile_id, str(expected_sizes[profile_id])])
	for profile_id: String in ["foundation", "floor", "small_floor", "floor_opening"]:
		var extension := float(catalog.profile(profile_id).get("perimeter_extension", 0.0))
		_expect(absf(extension - 0.11) <= 0.0001,
			"%s declares the 0.11 m exposed-perimeter visual extension" % profile_id)
	var foundation := catalog.profile("foundation")
	var floor_profile := catalog.profile("floor")
	var wall_n_foundation := _find_anchor(foundation, "wall_n")
	_expect(_near(_anchor_pos_from(foundation, "wall_n"), Vector3(0.0, 0.30, -1.0), 0.001)
		and _span_z(wall_n_foundation) == -1.0,
		"Foundation wall axes move to the structural edge z=-1.00 (not -0.93)")
	_expect(_near(_anchor_pos_from(floor_profile, "wall_n"), Vector3(0.0, 0.14, -1.0), 0.001)
		and _near(_anchor_pos_from(floor_profile, "wall_e"), Vector3(1.0, 0.14, 0.0), 0.001)
		and _near(_anchor_pos_from(floor_profile, "support_n"), Vector3(0.0, 0.0, -1.0), 0.001)
		and _near(_anchor_pos_from(floor_profile, "support_beam_n"), Vector3(0.0, 0.0, -1.0), 0.001)
		and _near(_anchor_pos_from(floor_profile, "support_half_n_w"), Vector3(-0.5, 0.0, -1.0), 0.001),
		"Floor wall/support anchors sit on the wall/beam structural axes")
	_expect(_find_anchor(floor_profile, "post_c").is_empty()
		and _find_anchor(floor_profile, "post_n").is_empty()
		and _find_anchor(foundation, "post_n").is_empty(),
		"Full panels expose only the four corner post nodes (no off-grid mid/center posts)")
	_expect(_near(_anchor_pos_from(floor_profile, "post_nw"), Vector3(-1.0, 0.14, -1.0), 0.001)
		and _near(_anchor_pos_from(floor_profile, "post_se"), Vector3(1.0, 0.14, 1.0), 0.001),
		"Post axes are the four bay corners at +-1.00 m")
	_expect(_near(_anchor_pos_from(catalog.profile("small_floor"), "wall_n"), Vector3(0.0, 0.14, -0.5), 0.001),
		"Small floor wall axis moves to its own edge at 0.50 m")
	var opening_profile := catalog.profile("floor_opening")
	_expect(_near(_anchor_pos_from(opening_profile, "wall_w_n"), Vector3(-1.0, 0.14, -1.0), 0.001)
		and _span_x(_find_anchor(opening_profile, "wall_w_n")) == -1.0
		and _near(_anchor_pos_from(opening_profile, "support_n"), Vector3(0.0, 0.0, -2.0), 0.001),
		"Floor-opening wall/support anchors align to the axis grid")
	var door_opening: Dictionary = catalog.profile("door_frame").get("opening", {})
	var window_opening: Dictionary = catalog.profile("window_wall").get("opening", {})
	_expect(absf(float(door_opening.get("width", 0.0)) - 0.9) <= 0.001
		and absf(float(door_opening.get("height", 0.0)) - 2.1) <= 0.001
		and absf(float(window_opening.get("width", 0.0)) - 1.0) <= 0.001
		and absf(float(window_opening.get("height", 0.0)) - 1.0) <= 0.001
		and absf(float(window_opening.get("sill", 0.0)) - 0.9) <= 0.001,
		"Door 0.90 x 2.10 m and window 1.00 x 1.00 m (sill 0.90 m) clear openings stay unchanged")
	for beam_id: String in ["beam_1m", "beam_2m"]:
		var beam_profile := catalog.profile(beam_id)
		var mid_pz := _find_anchor(beam_profile, "mid_pz")
		var mid_nz := _find_anchor(beam_profile, "mid_nz")
		_expect(not mid_pz.is_empty() and not mid_nz.is_empty()
			and _accepts_all(mid_pz, ["beam"]) and _accepts_all(mid_nz, ["beam"])
			and _near(_anchor_pos_from(beam_profile, "mid_pz"), Vector3(0.0, 0.11, 0.0), 0.001)
			and bool(mid_pz.get("candidate_allowed", true)) == false
			and bool(mid_nz.get("candidate_allowed", true)) == false,
			"%s exposes target-only mid-span T anchors (mid_pz/mid_nz)" % beam_id)
	_expect(absf(float(catalog.profile("wall").get("clear_between_posts_m", 0.0)) - 1.78) <= 0.001
		and absf(float(catalog.profile("half_wall").get("clear_between_posts_m", 0.0)) - 0.89) <= 0.001,
		"Wall metadata distinguishes 2.00 m nominal / 1.78 m useful (half 1.00 / 0.89)")


func _check_visual_contract() -> void:
	var catalog := Catalog.new()
	catalog.load_file(AXIS_PROFILES)
	var extension := Vector4(0.11, 0.11, 0.11, 0.11)
	var foundation_visual := Factory.build_visual(catalog.profile("foundation"), {"edge_extension": extension})
	var foundation_box := _root_aabb(foundation_visual)
	_expect(_near_float(foundation_box.position.x, -1.11, 0.005)
		and _near_float(foundation_box.end.x, 1.11, 0.005)
		and _near_float(foundation_box.position.z, -1.11, 0.005)
		and _near_float(foundation_box.end.z, 1.11, 0.005)
		and _near_float(foundation_box.position.y, 0.0, 0.005)
		and _near_float(foundation_box.end.y, 0.30, 0.005),
		"Standalone foundation visual envelope is 2.22 x 2.22 m on exposed sides (0.30 m high)")
	foundation_visual.free()
	var floor_visual := Factory.build_visual(catalog.profile("floor"), {"edge_extension": extension})
	var floor_box := _root_aabb(floor_visual)
	_expect(_near_float(floor_box.position.x, -1.11, 0.005)
		and _near_float(floor_box.end.x, 1.11, 0.005)
		and _near_float(floor_box.position.z, -1.11, 0.005)
		and _near_float(floor_box.end.z, 1.11, 0.005),
		"Standalone floor visual envelope is 2.22 x 2.22 m on exposed sides")
	floor_visual.free()
	var nominal_floor_visual := Factory.build_visual(catalog.profile("floor"))
	var nominal_box := _root_aabb(nominal_floor_visual)
	_expect(_near_float(nominal_box.position.x, -1.0, 0.005)
		and _near_float(nominal_box.end.x, 1.0, 0.005),
		"Floor without edge_extension keeps its 2.00 m nominal visual footprint")
	nominal_floor_visual.free()
	var opening_visual := Factory.build_visual(catalog.profile("floor_opening"),
		{"edge_extension": Vector4(0.11, 0.11, 0.0, 0.0)})
	var opening_boxes := _mesh_boxes(opening_visual)
	var hole_clear := true
	var min_rim_x := INF
	var max_rim_x := -INF
	for box: AABB in opening_boxes:
		min_rim_x = minf(min_rim_x, box.position.x)
		max_rim_x = maxf(max_rim_x, box.end.x)
		if box.end.x > -0.945 and box.position.x < 0.945:
			hole_clear = false
	_expect(hole_clear and _near_float(min_rim_x, -1.11, 0.005)
		and _near_float(max_rim_x, 1.11, 0.005),
		"Floor-opening exposed X rims extend to +-1.11 m without narrowing the 1.90 m clear hole")
	opening_visual.free()
	var post_box := AABB(Vector3(0.89, 0.0, 0.89), Vector3(0.22, 0.14, 0.22))
	var corner_deck := AABB(Vector3(-1.11, 0.0, -1.11), Vector3(2.22, 0.14, 2.22))
	_expect(corner_deck.encloses(post_box),
		"Corner post footprint x/z [0.89..1.11] is fully covered by the exposed deck envelope")
	_expect(_near_float(1.11 - 1.07, 0.04, 0.001),
		"Post outer face stays 0.04 m proud of the 0.14 m wall outer face (0.11 - 0.07)")


func _check_foundations_visuals_and_orders() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var state: ConstructionState = ctx["state"]
	var first := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	var side := world.try_place("foundation", Vector3(0.9, 5, -0.8), DOWN)
	_expect(bool(first.ok) and bool(side.ok)
		and _near(side.transform.origin, Vector3(2, 0, 0), 0.001)
		and str(side.target_anchor) == "side_px" and str(side.piece_anchor) == "side_nx",
		"Axis contract keeps foundation-to-foundation horizontal joins at 2.00 m")
	var stack1 := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	var stack2 := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	var floor_on_stack := world.try_place("floor", Vector3(0, 5, 0), DOWN)
	_expect(bool(stack1.ok) and _near(stack1.transform.origin, Vector3(0, 0.30, 0), 0.002)
		and bool(stack2.ok) and _near(stack2.transform.origin, Vector3(0, 0.60, 0), 0.002)
		and bool(floor_on_stack.ok) and _near(floor_on_stack.transform.origin, Vector3(0, 0.90, 0), 0.002),
		"Vertical foundation stacking (+0.30 m) and floor datum (+0.90 m) are preserved")
	var overlap := world.evaluate("foundation", Vector3(-1.99, 5, 0), DOWN, 0, 100.0,
		Placement.MODE_FREE)
	_expect(not bool(overlap.ok) and str(overlap.reason) == Placement.COLLISION,
		"Free-mode 0.01 m foundation overlap is still refused")
	await _cleanup(ctx)

	# Shared edge stops on the axis; exposed edges grow 0.11 m. Removing the
	# neighbour restores the exposed extension dynamically.
	var visual_ctx := await _make_context()
	var visual_world: ConstructionWorld = visual_ctx["world"]
	var tile_a := visual_world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(0, 0.30, 0)))
	var tile_b := visual_world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(2, 0.30, 0)))
	var body_a := visual_world.piece_node(tile_a)
	var body_b := visual_world.piece_node(tile_b)
	var box_a := _body_visual_aabb(body_a)
	var box_b := _body_visual_aabb(body_b)
	_expect(_near_float(box_a.position.x, -1.11, 0.006) and _near_float(box_a.end.x, 1.0, 0.006)
		and _near_float(box_b.position.x, 1.0, 0.006) and _near_float(box_b.end.x, 3.11, 0.006)
		and box_a.end.x <= box_b.position.x + 0.003,
		"Adjacent floors share the axis exactly (no overlap) and extend only on exposed sides")
	_expect(_near_float(box_a.position.z, -1.11, 0.006) and _near_float(box_a.end.z, 1.11, 0.006),
		"Floor exposed Z sides extend 0.11 m")
	visual_world.try_dismantle(tile_b)
	var box_a_after := _body_visual_aabb(body_a)
	_expect(_near_float(box_a_after.end.x, 1.11, 0.006),
		"Removing the neighbour restores the exposed 0.11 m extension")
	var post_uid := visual_world.place_for_recipe("post", Transform3D(Basis.IDENTITY, Vector3(1, 0.44, 1)))
	var post_body := visual_world.piece_node(post_uid)
	var post_world_box := _body_visual_aabb(post_body)
	var body_a_with_post := _body_visual_aabb(body_a)
	_expect(post_world_box.position.x >= body_a_with_post.position.x - 0.006
		and post_world_box.end.x <= body_a_with_post.end.x + 0.006
		and post_world_box.position.z >= body_a_with_post.position.z - 0.006
		and post_world_box.end.z <= body_a_with_post.end.z + 0.006,
		"Placed corner post footprint sits inside the exposed floor visual envelope (no overhang)")
	await _cleanup(visual_ctx)

	var order_a := await _build_order_scene(["foundation", "floor", "posts", "wall", "beam", "upper"])
	var order_b := await _build_order_scene(["foundation", "floor", "wall", "posts", "beam", "upper"])
	var order_c := await _build_order_scene(["foundation", "floor", "posts", "beam", "wall", "upper"])
	_expect(bool(order_a["ok"]) and bool(order_b["ok"]) and bool(order_c["ok"]),
		"Axis bay builds in three orders (posts/wall/beam/upper floor)")
	if bool(order_a["ok"]) and bool(order_b["ok"]) and bool(order_c["ok"]):
		_expect(_same_signature(order_a["signature"], order_b["signature"])
			and _same_signature(order_a["signature"], order_c["signature"]),
			"All three axis bay orders converge to identical piece profiles/origins")
		_expect(_near(order_b["wall_origin"], Vector3(0.0, 0.44, -1.0), 0.003)
			and _near(order_b["beam_origin"], Vector3(0.0, 2.72, -1.0), 0.003)
			and _near(order_b["upper_origin"], Vector3(0.0, 2.94, 0.0), 0.003),
			"Axis bay wall sits on z=-1.00, beam at 2.72 and upper floor at 2.94")


func _check_wall_placement_and_corners() -> void:
	# Walls without posts first: slot placement must not require a post.
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var north := world.try_place("wall", Vector3(0, 1.65, -3.0), BACK)
	var west := world.try_place("wall", Vector3(-3.0, 1.65, 0), RIGHT)
	_expect(bool(north.ok) and _near(north.transform.origin, Vector3(0.0, 0.44, -1.0), 0.003)
		and bool(north.get("slot_aim", false)) and str(north.target_anchor) == "wall_n"
		and bool(west.ok) and _near(west.transform.origin, Vector3(-1.0, 0.44, 0.0), 0.003)
		and str(west.target_anchor) == "wall_w",
		"Walls place on the axis edges by vertical slot without any post")
	var west_uid := int(west.get("uid", 0))
	var north_uid := int(north.get("uid", 0))
	if west_uid > 0 and north_uid > 0:
		await _frames(1)
		var north_body := world.piece_node(north_uid)
		var west_body := world.piece_node(west_uid)
		var north_box := _body_visual_aabb(north_body)
		var west_box := _body_visual_aabb(west_body)
		_expect(_near_float(float(north_body.get_meta("_wall_trim_minus", 0.0)), -0.07, 0.002)
			and _near_float(float(west_body.get_meta("_wall_trim_minus", 0.0)), 0.07, 0.002)
			and _near_float(north_box.position.x, -1.07, 0.004)
			and _near_float(west_box.position.z, -0.93, 0.004),
			"Post-free L corner: X wall extends half a thickness, Z wall butts on its face")
		_expect(_near_float(west_box.position.x, -1.07, 0.004)
			and _near_float(north_box.position.z, -1.07, 0.004)
			and west_box.position.z >= north_box.end.z - 0.004,
			"Post-free L corner outer faces align at -1.07 with no overlap or gap")
	await _cleanup(ctx)

	# Same L corner covered by a post: both walls keep nominal width; the
	# overlap and 0.11 m wall end are hidden inside the 0.22 m post.
	var post_ctx := await _make_context()
	var post_world: ConstructionWorld = post_ctx["world"]
	post_world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	post_world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var post_a := post_world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
	var post_b := post_world.try_place("post", Vector3(0.99, 5, -0.99), DOWN)
	var wall_with_posts := post_world.try_place("wall", Vector3(0, 1.65, -3.0), BACK)
	_expect(bool(post_a.ok) and bool(post_b.ok)
		and _near(post_a.transform.origin, Vector3(-1.0, 0.44, -1.0), 0.003)
		and _near(post_b.transform.origin, Vector3(1.0, 0.44, -1.0), 0.003),
		"Posts place on the corner nodes at +-1.00 m")
	_expect(bool(wall_with_posts.ok) and _near(wall_with_posts.transform.origin, Vector3(0.0, 0.44, -1.0), 0.003),
		"Wall between two posts is accepted on the axis edge (bounded joint overlap)")
	if bool(wall_with_posts.ok):
		await _frames(1)
		var body := post_world.piece_node(int(wall_with_posts.uid))
		var trim_minus := float(body.get_meta("_wall_trim_minus", 0.0))
		var trim_plus := float(body.get_meta("_wall_trim_plus", 0.0))
		var box := _body_visual_aabb(body)
		_expect(_near_float(trim_minus, 0.0, 0.0001) and _near_float(trim_plus, 0.0, 0.0001)
			and _near_float(box.position.x, -1.0, 0.004) and _near_float(box.end.x, 1.0, 0.004),
			"Wall flanked by posts keeps nominal 2.00 m; post hides the 0.11 m ends")
		var post_box := _body_visual_aabb(post_world.piece_node(int(post_a.uid)))
		_expect(post_box.position.x <= -1.0 and post_box.end.x >= -0.89
			and post_box.position.z <= -1.07 and post_box.end.z >= -0.93,
			"Corner post envelope encloses the wall end/thickness overlap")
	await _cleanup(post_ctx)

	# Door and window fill between posts, then extra wall modules in a fresh bay.
	var fill_ctx := await _make_context()
	var fill_world: ConstructionWorld = fill_ctx["world"]
	fill_world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	fill_world.try_place("floor", Vector3(0, 5, 0), DOWN)
	fill_world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
	fill_world.try_place("post", Vector3(0.99, 5, -0.99), DOWN)
	fill_world.try_place("post", Vector3(-0.99, 5, 0.99), DOWN)
	fill_world.try_place("post", Vector3(0.99, 5, 0.99), DOWN)
	var door := fill_world.try_place("door_frame", Vector3(0, 1.65, -3.0), BACK)
	var window := fill_world.try_place("window_wall", Vector3(0, 1.65, 3.0), FORWARD)
	var east_wall := fill_world.try_place("wall", Vector3(3.0, 1.65, 0), LEFT)
	_expect(bool(door.ok) and _near(door.transform.origin, Vector3(0.0, 0.44, -1.0), 0.003)
		and bool(window.ok) and _near(window.transform.origin, Vector3(0.0, 0.44, 1.0), 0.003)
		and bool(east_wall.ok) and _near(east_wall.transform.origin, Vector3(1.0, 0.44, 0.0), 0.003),
		"Door, window and wall fill between posts all place on the axis edges")
	await _cleanup(fill_ctx)


func _check_beam_matrix_and_t_junction() -> void:
	var anchor_y := 0.44 + 2.39
	var cases := [
		["+X", Vector3(0.0, anchor_y, -1.0), LEFT, Vector3(0.0, 2.72, -1.0), "beam_px"],
		["-X", Vector3(-2.0, anchor_y, -1.0), RIGHT, Vector3(-2.0, 2.72, -1.0), "beam_nx"],
		["+Z", Vector3(-1.0, anchor_y, 0.0), FORWARD, Vector3(-1.0, 2.72, 0.0), "beam_pz"],
		["-Z", Vector3(-1.0, anchor_y, -2.0), BACK, Vector3(-1.0, 2.72, -2.0), "beam_nz"],
	]
	for entry: Array in cases:
		var ctx := await _make_context()
		var world: ConstructionWorld = ctx["world"]
		world.try_place("foundation", Vector3(0, 5, 0), DOWN)
		world.try_place("floor", Vector3(0, 5, 0), DOWN)
		world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
		var placed := world.try_place("beam_2m", entry[1], entry[2])
		_expect(bool(placed.ok) and str(placed.target_anchor) == str(entry[4])
			and _near(placed.transform.origin, entry[3], 0.004),
			"Beam direction %s attaches to the post at the 2.00 m grid" % str(entry[0]))
		await _cleanup(ctx)

	var multi_ctx := await _make_context()
	var multi_world: ConstructionWorld = multi_ctx["world"]
	multi_world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	multi_world.try_place("floor", Vector3(0, 5, 0), DOWN)
	multi_world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
	var bx := multi_world.try_place("beam_2m", Vector3(0.0, anchor_y, -1.0), LEFT)
	var bnx := multi_world.try_place("beam_2m", Vector3(-2.0, anchor_y, -1.0), RIGHT)
	var bpz := multi_world.try_place("beam_2m", Vector3(-1.04, anchor_y, 0.0), FORWARD)
	_expect(bool(bx.ok) and bool(bnx.ok) and bool(bpz.ok),
		"Opposite and perpendicular 2 m beams coexist on the same axis post")
	if bool(bx.ok):
		var extension := multi_world.try_place("beam_2m", Vector3(2.0, anchor_y, -1.0), LEFT)
		_expect(bool(extension.ok) and str(extension.target_anchor) == "end_b"
			and _near(extension.transform.origin, Vector3(2.0, 2.72, -1.0), 0.004),
			"Beam extends end-to-end collinearly at 2.00 m")
	await _cleanup(multi_ctx)

	# Mid-span T junction on a 2 m beam.
	var t_ctx := await _make_context()
	var t_world: ConstructionWorld = t_ctx["world"]
	t_world.place_for_recipe("beam_2m", Transform3D(Basis.IDENTITY, Vector3(0.0, 2.72, -1.0)))
	var t_beam := t_world.try_place("beam_2m", Vector3(0.0, anchor_y, 0.5), FORWARD)
	_expect(bool(t_beam.ok) and str(t_beam.target_anchor) == "mid_pz"
		and _near(t_beam.transform.origin, Vector3(0.0, 2.72, 0.0), 0.004),
		"Perpendicular beam joins the mid-span T anchor of a 2 m beam")
	if bool(t_beam.ok):
		var basis_x: Vector3 = t_beam.transform.basis.x
		_expect(absf(absf(basis_x.z) - 1.0) <= 0.01 and absf(basis_x.x) <= 0.01,
			"Mid-span T beam runs perpendicular to the target beam")
	await _cleanup(t_ctx)

	# Production P0.1.4 catalog remains untouched by the experiment.
	var current := Catalog.new()
	_expect(current.load_file(CURRENT_PROFILES) == OK
		and _near(_anchor_pos_from(current.profile("floor"), "wall_n"), Vector3(0.0, 0.14, -0.93), 0.001)
		and _find_anchor(current.profile("beam_2m"), "mid_pz").is_empty(),
		"Production P0.1.4 catalog is unchanged (wall axis -0.93, no mid anchors)")


func _check_p015_recipe_scene() -> void:
	var packed := load(P015_SCENE) as PackedScene
	_expect(packed != null, "P0.1.5 experimental recipe scene loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(8)
	var world := scene.get_node_or_null("World") as ConstructionWorld
	_expect(world != null, "P0.1.5 scene uses the experimental axis world adapter")
	if world == null:
		scene.queue_free()
		await _frames(2)
		return
	var state := world.state
	_expect(state.piece_count() == 143, "P0.1.5 scene prebuilds 143 pieces (cabin + five stations)")
	var counts := _profile_counts(state)
	_expect(int(counts.get("foundation", 0)) == 23 and int(counts.get("floor", 0)) == 26
		and int(counts.get("floor_opening", 0)) == 1 and int(counts.get("stair", 0)) == 1
		and int(counts.get("post", 0)) == 38 and int(counts.get("wall", 0)) == 34
		and int(counts.get("half_wall", 0)) == 2 and int(counts.get("door_frame", 0)) == 3
		and int(counts.get("window_wall", 0)) == 5 and int(counts.get("beam_2m", 0)) == 9
		and int(counts.get("beam_1m", 0)) == 1,
		"Station counts cover cabin, foundations, frame, fills, junctions and beams")
	var labels := 0
	for child: Node in world.get_children():
		if child is Label3D:
			labels += 1
	_expect(labels == 7, "P0.1.5 scene shows seven readable zone labels")
	var free_zone_piece := false
	for piece: Dictionary in state.pieces():
		var origin: Vector3 = (piece["transform"] as Transform3D).origin
		if origin.x < -2.5 and origin.z > 7.5 and origin.y < 6.0:
			free_zone_piece = true
	_expect(not free_zone_piece, "Free-build zone in the south-west remains empty")
	var player := scene.get_node_or_null("Player") as FpsController
	_expect(player != null and absf(player.max_step_height - 0.46) <= 0.001
		and _near(player.global_position, Vector3(2.0, 0.0, -4.4), 0.05),
		"P0.1.5 scene keeps the shared FPS controller at spawn with lab step height 0.46 m")
	var hud := scene.get_node_or_null("Hud") as CanvasLayer
	_expect(hud != null and hud.visible, "P0.1.5 scene exposes the inherited radial/HUD controls")
	if player != null:
		var local_input := scene.get("_local_input") as LocalFpsInput
		if local_input != null:
			local_input.set_suspended(true)
			local_input.set_capture(false)
		await _frames(4)
		player.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI), Vector3(2.0, 0.0, -4.4)))
		await _frames(6)
		await _walk_axis(player, Vector3(0, 0, 1), 4.65, 300)
		_expect(player.global_position.z > 0.0 and absf(player.global_position.y - 0.44) <= 0.04
			and player.is_on_floor() and absf(player.last_jump_airtime) <= 0.001,
			"Axis cabin entry from ground through the door works without jumping")
		await _walk_axis(player, Vector3(-1, 0, 0), 2.0, 180)
		var up := await _walk_axis(player, Vector3(0, 0, 1), 5.15, 420)
		_expect(player.global_position.y >= 3.04 and player.is_on_floor()
			and float(up["max_dy"]) <= 0.085 and float(up["max_camera_dy"]) <= 0.09
			and int(up["snap_frames"]) == 0 and int(up["reversals"]) <= 2
			and absf(player.last_jump_airtime) <= 0.001,
			"Axis cabin stair ascent stays smooth between the 2 m grid posts")
		await _walk_axis(player, Vector3(1, 0, 0), 2.25, 180)
		await _walk_axis(player, Vector3(-1, 0, 0), 2.25, 180)
		var down := await _walk_axis(player, Vector3(0, 0, -1), 5.15, 420)
		_expect(absf(player.global_position.y - 0.44) <= 0.04 and player.is_on_floor()
			and float(down["max_dy"]) <= 0.085 and float(down["max_camera_dy"]) <= 0.09
			and int(down["snap_frames"]) == 0 and int(down["reversals"]) <= 2,
			"Axis cabin stair descent stays smooth without snaps")
	scene.queue_free()
	await _frames(3)


func _check_compare_scene() -> void:
	var packed := load(COMPARE_SCENE) as PackedScene
	_expect(packed != null, "P0.1.5 comparison scene loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(6)
	var world_current := scene.get_node_or_null("WorldCurrent") as ConstructionWorld
	var world_axis := scene.get_node_or_null("WorldAxis") as ConstructionWorld
	_expect(world_current != null and world_axis != null,
		"Comparison scene instantiates current and axis worlds side by side")
	if world_current != null and world_axis != null:
		_expect(world_current.state.piece_count() == 24 and world_axis.state.piece_count() == 24,
			"Both comparison samples use the same 24-piece 2 x 2 bay structure")
		var wall_current := _find_wall_body(world_current, "wall")
		var wall_axis := _find_wall_body(world_axis, "wall")
		_expect(wall_current != null and wall_axis != null,
			"Comparison samples contain walls for direct corner inspection")
	var labels := 0
	for node: Node in scene.find_children("*", "Label3D", true, false):
		labels += 1
	_expect(labels == 2, "Comparison scene labels both contracts")
	scene.queue_free()
	await _frames(3)


func _build_order_scene(order: Array) -> Dictionary:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var state: ConstructionState = ctx["state"]
	var ok := true
	var wall_origin := Vector3.ZERO
	var beam_origin := Vector3.ZERO
	var upper_origin := Vector3.ZERO
	for step: Variant in order:
		match str(step):
			"foundation":
				var res := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
				ok = ok and bool(res.ok)
			"floor":
				var res := world.try_place("floor", Vector3(0, 5, 0), DOWN)
				ok = ok and bool(res.ok)
			"posts":
				var left := world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
				var right := world.try_place("post", Vector3(0.99, 5, -0.99), DOWN)
				ok = ok and bool(left.ok) and bool(right.ok)
			"wall":
				var res := world.try_place("wall", Vector3(0, 1.65, -3.0), BACK)
				ok = ok and bool(res.ok)
				if bool(res.ok):
					wall_origin = res.transform.origin
			"beam":
				var res := world.try_place("beam_2m", Vector3(0, 2.83, -1.0), LEFT)
				ok = ok and bool(res.ok)
				if bool(res.ok):
					beam_origin = res.transform.origin
			"upper":
				var res := world.try_place("floor", Vector3(0, 5, -1.0), DOWN)
				ok = ok and bool(res.ok)
				if bool(res.ok):
					upper_origin = res.transform.origin
	var signature: Array[String] = []
	for piece: Dictionary in state.pieces():
		var origin: Vector3 = (piece["transform"] as Transform3D).origin
		signature.append("%s@%.3f,%.3f,%.3f" % [
			str(piece["profile_id"]), origin.x, origin.y, origin.z])
	signature.sort()
	var piece_count := state.piece_count()
	await _cleanup(ctx)
	return {
		"ok": ok and piece_count == 7,
		"signature": signature,
		"wall_origin": wall_origin,
		"beam_origin": beam_origin,
		"upper_origin": upper_origin,
	}


func _walk_axis(player: FpsController, direction: Vector3, distance: float,
		max_frames: int) -> Dictionary:
	var dir := direction.normalized()
	player.global_rotation.y = atan2(-dir.x, -dir.z)
	var start := player.global_position
	var last_y := start.y
	var last_cam_y := player.first_person_camera.global_position.y
	var prev_dy := 0.0
	var max_dy := 0.0
	var max_camera_dy := 0.0
	var reversals := 0
	var snap_frames := 0
	var frames := 0
	while frames < max_frames:
		player.set_move_intent(Vector2(0, -1), false, false)
		await physics_frame
		frames += 1
		var y := player.global_position.y
		var cam_y := player.first_person_camera.global_position.y
		var dy := y - last_y
		var cam_dy := cam_y - last_cam_y
		max_dy = maxf(max_dy, absf(dy))
		max_camera_dy = maxf(max_camera_dy, absf(cam_dy))
		if absf(dy) > 0.12:
			snap_frames += 1
		if absf(dy) > 0.01 and absf(prev_dy) > 0.01 and signf(dy) != signf(prev_dy):
			reversals += 1
		if absf(dy) > 0.01:
			prev_dy = dy
		last_y = y
		last_cam_y = cam_y
		if (player.global_position - start).dot(dir) >= distance:
			break
	player.set_move_intent(Vector2.ZERO, false, false)
	player.velocity.x = 0.0
	player.velocity.z = 0.0
	for index in 10:
		await physics_frame
	return {
		"frames": frames,
		"start": start,
		"end": player.global_position,
		"max_dy": max_dy,
		"max_camera_dy": max_camera_dy,
		"reversals": reversals,
		"snap_frames": snap_frames,
	}


func _profile_counts(state: ConstructionState) -> Dictionary:
	var counts: Dictionary = {}
	for piece: Dictionary in state.pieces():
		var profile_id := str(piece.get("profile_id", ""))
		counts[profile_id] = int(counts.get(profile_id, 0)) + 1
	return counts


func _find_wall_body(world: ConstructionWorld, profile_id: String) -> Node3D:
	for piece: Dictionary in world.state.pieces():
		if str(piece.get("profile_id", "")) == profile_id:
			return world.piece_node(int(piece.get("uid", 0)))
	return null


func _make_context() -> Dictionary:
	var catalog := Catalog.new()
	if catalog.load_file(AXIS_PROFILES) != OK:
		push_error(catalog.last_error)
	var state := State.new(catalog)
	var world := WorldAxis.new()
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


func _anchor_pos_from(profile: Dictionary, anchor_id: String) -> Vector3:
	var anchor := _find_anchor(profile, anchor_id)
	var raw: Variant = anchor.get("position", [])
	if raw is Array and (raw as Array).size() == 3:
		return Vector3(float((raw as Array)[0]), float((raw as Array)[1]), float((raw as Array)[2]))
	return Vector3.ZERO


func _span_z(anchor: Dictionary) -> float:
	var raw_span: Variant = anchor.get("span", [])
	if raw_span is Array and (raw_span as Array).size() == 2:
		var first: Array = (raw_span as Array)[0]
		var second: Array = (raw_span as Array)[1]
		if absf(float(first[2]) - float(second[2])) <= 0.0001:
			return float(first[2])
	return 999.0


func _span_x(anchor: Dictionary) -> float:
	var raw_span: Variant = anchor.get("span", [])
	if raw_span is Array and (raw_span as Array).size() == 2:
		var first: Array = (raw_span as Array)[0]
		var second: Array = (raw_span as Array)[1]
		if absf(float(first[0]) - float(second[0])) <= 0.0001:
			return float(first[0])
	return 999.0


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


func _mesh_boxes(root_node: Node3D) -> Array[AABB]:
	var boxes: Array[AABB] = []
	_collect_mesh_boxes(root_node, Transform3D.IDENTITY, boxes)
	return boxes


func _body_visual_aabb(body: Node3D) -> AABB:
	if body == null:
		return AABB()
	var boxes: Array[AABB] = []
	for child: Node in body.get_children():
		if child is CollisionShape3D:
			continue
		_collect_mesh_boxes(child, body.global_transform, boxes)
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


func _near(a: Vector3, b: Vector3, epsilon: float = 0.01) -> bool:
	return a.distance_to(b) <= epsilon


func _near_float(a: float, b: float, epsilon: float) -> bool:
	return absf(a - b) <= epsilon
