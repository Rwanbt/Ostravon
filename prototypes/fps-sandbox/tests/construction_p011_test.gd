extends SceneTree

## P0.1.1 checks: modular dimensions/anchors, three placement modes, rotation,
## anchor stability, regular assemblies (foundations, floors, walls, posts,
## beams), collage of the four foundation edges, highlight/dismantle target,
## workbench preservation and scene ergonomics. No resource consumption.

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const State = preload("res://systems/construction/construction_state.gd")
const Placement = preload("res://systems/construction/construction_placement.gd")
const Factory = preload("res://systems/construction/construction_piece_factory.gd")
const Layers = preload("res://systems/construction/construction_layers.gd")
const World = preload("res://labs/construction_lab/construction_world.gd")

const PROFILES_PATH := "res://systems/construction/construction_profiles.json"
const DOWN := Vector3.DOWN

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
	create_timer(60.0).timeout.connect(func(): quit(1))
	_check_profiles_and_validation()
	await _check_foundation_platform_and_floors()
	await _check_walls_edges_and_angles()
	await _check_posts_and_beams()
	await _check_modes_rotation_and_anchor_stability()
	await _check_workbench_and_highlight()
	await _check_lab_scene()
	print("Construction P0.1.1: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_profiles_and_validation() -> void:
	var catalog := Catalog.new()
	_expect(catalog.load_file(PROFILES_PATH) == OK, "P0.1.1 profiles load")
	_expect(catalog.size() == 13, "P0.1.3 catalog keeps the nine P0.1.1 profiles and adds P0.1.2/P0.1.3 pieces")
	var expected_ids := ["foundation", "floor", "small_floor", "wall", "half_wall",
		"post", "beam_1m", "beam_2m", "workbench"]
	_expect(catalog.ids().slice(0, 9) == expected_ids,
		"P0.1.1 profile order is preserved as the catalog prefix")
	var expected_sizes := {
		"foundation": Vector3(2.0, 0.3, 2.0),
		"floor": Vector3(2.0, 0.14, 2.0),
		"small_floor": Vector3(1.0, 0.14, 1.0),
		"wall": Vector3(2.0, 2.5, 0.14),
		"half_wall": Vector3(1.0, 2.5, 0.14),
		"post": Vector3(0.22, 2.5, 0.22),
		"beam_1m": Vector3(1.0, 0.22, 0.22),
		"beam_2m": Vector3(2.0, 0.22, 0.22),
		"workbench": Vector3(1.4, 0.85, 0.7),
	}
	for profile_id: String in expected_sizes:
		var actual_size := Factory.profile_size(catalog.profile(profile_id))
		var expected_size: Vector3 = expected_sizes[profile_id]
		_expect(_near(actual_size, expected_size, 0.001),
			"Modular dimension matches for %s" % profile_id)
	var foundation_anchors := _anchor_ids(catalog.profile("foundation"))
	for anchor_id: String in ["side_px", "side_nx", "side_pz", "side_nz", "wall_n", "wall_e", "post_nw", "post_c", "sub_nw"]:
		_expect(foundation_anchors.has(anchor_id), "Foundation exposes modular anchor %s" % anchor_id)
	var floor_anchors := _anchor_ids(catalog.profile("floor"))
	for anchor_id: String in ["base", "top_center", "wall_n", "wall_e", "sub_nw", "post_c"]:
		_expect(floor_anchors.has(anchor_id), "Floor exposes modular anchor %s" % anchor_id)
	var wall_anchors := _anchor_ids(catalog.profile("wall"))
	_expect(wall_anchors.has("base") and wall_anchors.has("side_px") and wall_anchors.has("side_nx"),
		"Wall exposes base and lateral side anchors")
	var post_anchors := _anchor_ids(catalog.profile("post"))
	for anchor_id: String in ["base", "top", "beam_px", "beam_nx", "beam_pz", "beam_nz"]:
		_expect(post_anchors.has(anchor_id), "Post exposes anchor %s" % anchor_id)
	var beam_2m := catalog.profile("beam_2m")
	_expect(_anchor_position(beam_2m, "end_a") == Vector3(-1.0, 0.11, 0.0)
		and _anchor_position(beam_2m, "end_b") == Vector3(1.0, 0.11, 0.0),
		"2 m beam endpoints are exactly 2 m apart around its origin")
	var beam_1m := catalog.profile("beam_1m")
	_expect(_anchor_position(beam_1m, "end_a") == Vector3(-0.5, 0.11, 0.0)
		and _anchor_position(beam_1m, "end_b") == Vector3(0.5, 0.11, 0.0),
		"1 m beam endpoints are exactly 1 m apart around its origin")
	_expect(catalog.profile_rotation_steps(catalog.profile("wall"), false) == 4
		and catalog.profile_rotation_steps(catalog.profile("wall"), true) == 16,
		"Modular rotation uses 90 degree steps and free mode uses 22.5 degree steps")
	_expect(Factory.uses_model(catalog.profile("workbench")),
		"Workbench keeps its existing GLB binding")
	var invalid := Catalog.new()
	_expect(invalid.load_json("{") != OK and not invalid.last_error.is_empty(),
		"Malformed profile JSON is rejected")
	_expect(invalid.load_json('{"schema_version":1,"profiles":[]}') != OK,
		"Empty profile list is rejected")
	_expect(invalid.load_json('{"schema_version":1,"profiles":[{"id":"x","display_name":"X","role":"unknown","base_size":[1,1,1],"ground_allowed":true,"primitive":"box","anchors":[]}]}') != OK,
		"Unknown role is rejected")
	_expect(invalid.load_json('{"schema_version":1,"profiles":[{"id":"x","display_name":"X","role":"post","base_size":[1,1,1],"ground_allowed":true,"primitive":"box","rotation_step_degrees":7,"anchors":[{"id":"base","position":[0,0,0],"normal":[0,-1,0],"accepts":["foundation"]}]}]}') != OK,
		"Invalid per-profile rotation step is rejected")
	_expect(invalid.load_json('{"schema_version":1,"profiles":[{"id":"x","display_name":"X","role":"post","base_size":[1,1,1],"ground_allowed":true,"primitive":"box","grid_step_m":-1,"anchors":[{"id":"base","position":[0,0,0],"normal":[0,-1,0],"accepts":["foundation"]}]}]}') != OK,
		"Invalid grid step is rejected")


func _check_foundation_platform_and_floors() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var state: ConstructionState = ctx["state"]
	var foundation_a := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	_expect(bool(foundation_a.get("ok", false)) and int(foundation_a.get("uid", 0)) == 1
		and _near(foundation_a["transform"].origin, Vector3.ZERO),
		"Foundation A is placed at the origin on the ground")
	var foundation_b := world.try_place("foundation", Vector3(4, 0.15, 0), Vector3.LEFT)
	_expect(bool(foundation_b.get("ok", false)) and _near(foundation_b["transform"].origin, Vector3(2, 0, 0))
		and str(foundation_b.get("target_anchor", "")) == "side_px"
		and str(foundation_b.get("piece_anchor", "")) == "side_nx",
		"Foundation B snaps edge-to-edge to Foundation A side_px -> side_nx")
	var foundation_c := world.try_place("foundation", Vector3(0, 0.15, 4), Vector3.FORWARD)
	_expect(bool(foundation_c.get("ok", false)) and _near(foundation_c["transform"].origin, Vector3(0, 0, 2))
		and str(foundation_c.get("target_anchor", "")) == "side_pz",
		"Foundation C snaps edge-to-edge to Foundation A side_pz")
	var foundation_d := world.try_place("foundation", Vector3(2, 0.15, 4), Vector3.FORWARD)
	_expect(bool(foundation_d.get("ok", false)) and _near(foundation_d["transform"].origin, Vector3(2, 0, 2)),
		"Foundation D snaps edge-to-edge to Foundation B side_pz")
	_expect(state.piece_count() == 4 and world.piece_node_count() == 4,
		"Four foundations form a 2 x 2 platform")
	var bodies_ok := true
	for uid in range(1, 5):
		var body := world.piece_node(uid)
		if body == null or body.collision_layer != Layers.CONSTRUCTIONS:
			bodies_ok = false
	_expect(bodies_ok, "Placed construction bodies use OST-DEC-012 layer 16")
	var floor_uids: Array[int] = []
	for index in 4:
		var origin: Vector3 = (state.piece(index + 1)["transform"] as Transform3D).origin
		var floor_solution := world.try_place("floor", Vector3(origin.x, 5, origin.z), DOWN)
		_expect(bool(floor_solution.get("ok", false))
			and _near(floor_solution["transform"].origin, Vector3(origin.x, 0.3, origin.z))
			and str(floor_solution.get("target_anchor", "")) == "top_center"
			and str(floor_solution.get("piece_anchor", "")) == "base",
			"Floor %d aligns exactly on its foundation top_center" % index)
		floor_uids.append(int(floor_solution.get("uid", 0)))
	_expect(floor_uids == [5, 6, 7, 8], "Four floors cover the four foundations")
	var floor_profile := _profile(ctx, "floor")
	_expect(_near_size(Factory.profile_size(floor_profile), Vector2(2.0, 2.0)),
		"Floor footprint matches the 2 x 2 m foundation footprint")
	var small := world.try_place("small_floor", Vector3(0.5, 5, 0.5), DOWN)
	_expect(bool(small.get("ok", false))
		and _near(small["transform"].origin, Vector3(0.5, 0.44, 0.5))
		and str(small.get("target_anchor", "")) in ["sub_se", "sub_es"],
		"Small 1 x 1 m floor snaps to a 1 m sub-module on the floor top")
	_expect(_near_size(Factory.profile_size(_profile(ctx, "small_floor")), Vector2(1.0, 1.0)),
		"Small floor occupies a 1 m sub-module")
	await _cleanup(ctx)


func _check_walls_edges_and_angles() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var state: ConstructionState = ctx["state"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var north := world.try_place("wall", Vector3(0, 2, -0.93), DOWN)
	var south := world.try_place("wall", Vector3(0, 2, 0.93), DOWN)
	var east := world.try_place("wall", Vector3(0.93, 2, 0), DOWN)
	var west := world.try_place("wall", Vector3(-0.93, 2, 0), DOWN)
	_expect(bool(north.get("ok", false)) and _near(north["transform"].origin, Vector3(0, 0.44, -0.93))
		and _near_vec((north["transform"] as Transform3D).basis.x, Vector3.RIGHT),
		"North wall snaps to the floor edge with its width along X")
	_expect(bool(south.get("ok", false)) and _near(south["transform"].origin, Vector3(0, 0.44, 0.93))
		and _near_vec((south["transform"] as Transform3D).basis.x, Vector3.RIGHT),
		"South wall snaps to the floor edge with its width along X")
	_expect(bool(east.get("ok", false)) and _near(east["transform"].origin, Vector3(0.93, 0.44, 0))
		and _near_vec((east["transform"] as Transform3D).basis.x, Vector3.BACK),
		"East wall snaps to the floor edge rotated along Z")
	_expect(bool(west.get("ok", false)) and _near(west["transform"].origin, Vector3(-0.93, 0.44, 0))
		and _near_vec((west["transform"] as Transform3D).basis.x, Vector3.BACK),
		"West wall snaps to the floor edge rotated along Z")
	_expect(state.piece_count() == 6, "One wall is placed on each of the four floor edges")
	_expect(_near_vec((north["transform"] as Transform3D).basis.y, Vector3.UP)
		and _near_vec((east["transform"] as Transform3D).basis.y, Vector3.UP),
		"Wall rotations keep the up axis vertical")
	await _cleanup(ctx)

	var contiguous_ctx := await _make_context()
	var cworld: ConstructionWorld = contiguous_ctx["world"]
	cworld.try_place("foundation", Vector3(0, 5, 0), DOWN)
	cworld.try_place("floor", Vector3(0, 5, 0), DOWN)
	var first_wall := cworld.try_place("wall", Vector3(0, 2, -0.93), DOWN)
	var second_wall := cworld.try_place("wall", Vector3(3, 1.69, -0.93), Vector3.LEFT)
	_expect(bool(first_wall.get("ok", false)) and bool(second_wall.get("ok", false))
		and _near(second_wall["transform"].origin, Vector3(2, 0.44, -0.93))
		and str(second_wall.get("target_anchor", "")) == "side_px"
		and str(second_wall.get("piece_anchor", "")) == "side_nx",
		"Two contiguous walls join without gap through side_px -> side_nx")
	await _cleanup(contiguous_ctx)

	var angle_ctx := await _make_context()
	var aworld: ConstructionWorld = angle_ctx["world"]
	aworld.try_place("foundation", Vector3(0, 5, 0), DOWN)
	aworld.try_place("floor", Vector3(0, 5, 0), DOWN)
	var base_wall := aworld.try_place("wall", Vector3(0, 2, -0.93), DOWN)
	var corner := aworld.try_place("wall", Vector3(3, 1.69, -0.93), Vector3.LEFT, 1)
	_expect(bool(base_wall.get("ok", false)) and bool(corner.get("ok", false)),
		"A second wall with 90 degree rotation forms a right-angle corner")
	if bool(base_wall.get("ok", false)) and bool(corner.get("ok", false)):
		var corner_transform: Transform3D = corner["transform"]
		_expect(absf(corner_transform.basis.x.dot(Vector3.RIGHT)) < 0.01,
			"Corner wall width is perpendicular to the first wall width")
		var corner_anchor_world := corner_transform * _anchor_position(
			_profile(angle_ctx, "wall"), str(corner.get("piece_anchor", "side_nx")))
		_expect(_near(corner_anchor_world, Vector3(1.0, 1.69, -0.93), 0.02),
			"Corner wall keeps its connected anchor on the first wall side anchor")
	await _cleanup(angle_ctx)


func _check_posts_and_beams() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var state: ConstructionState = ctx["state"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	var corner_post := world.try_place("post", Vector3(0.99, 5, -0.99), DOWN)
	_expect(bool(corner_post.get("ok", false))
		and _near(corner_post["transform"].origin, Vector3(1, 0.3, -1))
		and str(corner_post.get("target_anchor", "")) == "post_ne",
		"Post snaps to a foundation corner")
	var center_post := world.try_place("post", Vector3(0, 5, 0), DOWN)
	_expect(bool(center_post.get("ok", false))
		and _near(center_post["transform"].origin, Vector3(0, 0.3, 0)),
		"Post snaps to the foundation centre intersection")
	var stacked := world.try_place("post", Vector3(0, 5, 0), DOWN)
	_expect(bool(stacked.get("ok", false))
		and _near(stacked["transform"].origin, Vector3(0, 2.8, 0))
		and str(stacked.get("target_anchor", "")) == "top"
		and str(stacked.get("piece_anchor", "")) == "base",
		"Posts stack vertically on their top/base anchors with exact height")
	_expect(state.piece_count() == 4, "Corner, centre and stacked posts coexist")
	await _cleanup(ctx)

	var beam_ctx := await _make_context()
	var bworld: ConstructionWorld = beam_ctx["world"]
	bworld.try_place("foundation", Vector3(0, 5, 0), DOWN)
	bworld.try_place("foundation", Vector3(4, 0.15, 0), Vector3.LEFT)
	bworld.try_place("post", Vector3(0, 5, 0), DOWN)
	bworld.try_place("post", Vector3(2, 5, 0), DOWN)
	var beam_2m := bworld.try_place("beam_2m", Vector3(1.0, 2.69, 0), Vector3.RIGHT)
	_expect(bool(beam_2m.get("ok", false))
		and _near(beam_2m["transform"].origin, Vector3(1.0, 2.58, 0))
		and str(beam_2m.get("target_anchor", "")) == "beam_nx"
		and str(beam_2m.get("piece_anchor", "")) == "end_b",
		"2 m beam connects two posts spaced 2 m center-to-center")
	if bool(beam_2m.get("ok", false)):
		var beam_transform: Transform3D = beam_2m["transform"]
		var end_a := beam_transform * _anchor_position(_profile(beam_ctx, "beam_2m"), "end_a")
		var end_b := beam_transform * _anchor_position(_profile(beam_ctx, "beam_2m"), "end_b")
		_expect(_near(end_a, Vector3(0, 2.69, 0), 0.02) and _near(end_b, Vector3(2, 2.69, 0), 0.02),
			"2 m beam endpoints reach both post centres without overhang or gap")
	await _cleanup(beam_ctx)

	var short_ctx := await _make_context()
	var sword: ConstructionWorld = short_ctx["world"]
	sword.try_place("foundation", Vector3(0, 5, 0), DOWN)
	sword.try_place("post", Vector3(0, 5, 0), DOWN)
	sword.try_place("post", Vector3(0.99, 5, 0), DOWN)
	var beam_1m := sword.try_place("beam_1m", Vector3(0.5, 2.69, 0), Vector3.RIGHT)
	_expect(bool(beam_1m.get("ok", false))
		and _near(beam_1m["transform"].origin, Vector3(0.5, 2.58, 0))
		and str(beam_1m.get("target_anchor", "")) == "beam_nx"
		and str(beam_1m.get("piece_anchor", "")) == "end_b",
		"1 m beam connects two posts spaced 1 m center-to-center")
	if bool(beam_1m.get("ok", false)):
		var beam_transform: Transform3D = beam_1m["transform"]
		var end_a := beam_transform * _anchor_position(_profile(short_ctx, "beam_1m"), "end_a")
		var end_b := beam_transform * _anchor_position(_profile(short_ctx, "beam_1m"), "end_b")
		_expect(_near(end_a, Vector3(0, 2.69, 0), 0.02) and _near(end_b, Vector3(1, 2.69, 0), 0.02),
			"1 m beam endpoints reach both post centres without overhang or gap")
	await _cleanup(short_ctx)


func _check_modes_rotation_and_anchor_stability() -> void:
	var ctx := await _make_context()
	var catalog: ConstructionCatalog = ctx["catalog"]
	var state: ConstructionState = ctx["state"]
	var world: ConstructionWorld = ctx["world"]
	var foundation := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	_expect(bool(foundation.get("ok", false))
		and str(foundation.get("mode", "")) == Placement.MODE_SMART,
		"Default smart mode places the foundation on the ground")
	var grid_solution := world.evaluate("foundation", Vector3(1.2, 5, 0.9), DOWN,
		0, 100.0, Placement.MODE_GRID)
	_expect(bool(grid_solution.get("ok", false))
		and str(grid_solution.get("target_kind", "")) == "grid"
		and _near(grid_solution["transform"].origin, Vector3(2, 0, 0)),
		"Grid mode snaps a 2 m foundation to the 2 m grid derived from the existing foundation")
	var free_ground := world.evaluate("foundation", Vector3(4.23, 5, 3.77), DOWN,
		0, 100.0, Placement.MODE_FREE)
	_expect(bool(free_ground.get("ok", false))
		and str(free_ground.get("target_kind", "")) == "free"
		and _near(free_ground["transform"].origin, Vector3(4.23, 0, 3.77)),
		"Free mode places the foundation exactly at the aimed ground point without grid snapping")
	var free_wall := world.evaluate("wall", Vector3(0.25, 2, -0.75), DOWN,
		1, 100.0, Placement.MODE_FREE)
	_expect(bool(free_wall.get("ok", false))
		and _near(free_wall["transform"].origin, Vector3(0.25, 0.3, -0.75))
		and absf((free_wall["transform"] as Transform3D).basis.x.dot(Vector3.RIGHT)) < 0.99,
		"Free mode places a wall manually with 22.5 degree rotation steps")
	var free_beam_ground := world.evaluate("beam_2m", Vector3(4, 5, 4), DOWN,
		0, 100.0, Placement.MODE_FREE)
	_expect(not bool(free_beam_ground.get("ok", false))
		and str(free_beam_ground.get("reason", "")) == Placement.UNSUPPORTED_SURFACE,
		"Free mode keeps the ground surface restriction for beams")
	var half_nearest := world.evaluate("half_wall", Vector3(-0.05, 2, -0.93), DOWN)
	var half_preferred := world.evaluate("half_wall", Vector3(-0.05, 2, -0.93), DOWN,
		0, 100.0, Placement.MODE_SMART,
		{"preferred_target_uid": 1, "preferred_anchor": "wall_n_b"})
	var half_cycled := world.evaluate("half_wall", Vector3(-0.05, 2, -0.93), DOWN,
		0, 100.0, Placement.MODE_SMART, {"anchor_cycle": 1})
	_expect(str(half_nearest.get("target_anchor", "")) in ["wall_n_a", "wall_n_b"]
		and int(half_nearest.get("candidate_count", 0)) >= 2,
		"Several compatible half-wall anchors are reported near the aimed edge")
	_expect(str(half_nearest.get("target_anchor", "")) == "wall_n_a"
		and str(half_preferred.get("target_anchor", "")) == "wall_n_b"
		and str(half_cycled.get("target_anchor", "")) == "wall_n_b",
		"Preferred anchor keeps the target stable and anchor cycling selects the other socket")
	_expect(int(half_preferred.get("candidate_index", -1)) == 1
		and int(half_cycled.get("candidate_index", -1)) == 1,
		"Selected candidate index is exposed for preview feedback")
	await _cleanup(ctx)

	var rotated_ctx := await _make_context()
	var rworld: ConstructionWorld = rotated_ctx["world"]
	var rstate: ConstructionState = rotated_ctx["state"]
	var rotated := rworld.try_place("foundation", Vector3(0, 5, 0), DOWN, 1)
	_expect(bool(rotated.get("ok", false))
		and absf((rotated["transform"] as Transform3D).basis.x.dot(Vector3.BACK)) > 0.99,
		"Foundation supports 90 degree yaw rotation on the ground")
	if bool(rotated.get("ok", false)):
		var frame := rworld.grid_frame(Vector3(0.1, 0, 0.1))
		_expect(absf(float(frame.get("yaw", 0.0))) > 1.5,
			"Magnetic grid orientation is derived from the rotated existing foundation")
		var rotated_floor := rworld.try_place("floor", Vector3(0, 5, 0), DOWN)
		_expect(bool(rotated_floor.get("ok", false))
			and _near_vec((rotated_floor["transform"] as Transform3D).basis.x,
				(rotated["transform"] as Transform3D).basis.x),
			"Child floor inherits the rotated foundation orientation")
		rworld.try_place("wall", Vector3(0, 5, 0), DOWN, 0)
		_expect(rstate.piece_count() >= 2, "Rotated modular structure keeps state coherent")
	await _cleanup(rotated_ctx)


func _check_workbench_and_highlight() -> void:
	var ctx := await _make_context()
	var catalog: ConstructionCatalog = ctx["catalog"]
	var state: ConstructionState = ctx["state"]
	var world: ConstructionWorld = ctx["world"]
	var foundation := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	var workbench := world.try_place("workbench", Vector3(-4, 5, 3), DOWN, 1)
	_expect(bool(foundation.get("ok", false)) and bool(workbench.get("ok", false))
		and int(workbench.get("uid", 0)) == 2
		and _near(workbench["transform"].origin, Vector3(-4, 0, 3)),
		"Workbench ground placement remains valid and keeps its rotation")
	_expect(Factory.uses_model(catalog.profile("workbench")),
		"Workbench keeps its model binding after P0.1.1")
	var workbench_on_top := world.try_place("workbench", Vector3(0, 5, 0), DOWN, 0)
	_expect(bool(workbench_on_top.get("ok", false))
		and _near(workbench_on_top["transform"].origin, Vector3(0, 0.3, 0))
		and str(workbench_on_top.get("target_anchor", "")) == "top_center",
		"Workbench still snaps on top of a foundation")
	_expect(state.piece_count() == 3, "Three pieces exist before dismantle target checks")
	var body_one := world.piece_node(1)
	var body_two := world.piece_node(2)
	world.set_hovered_piece(2)
	_expect(world.hovered_piece_uid() == 2
		and _has_highlight(body_two) and not _has_highlight(body_one),
		"Only the targeted piece receives the dismantle highlight overlay")
	var removed := world.try_dismantle(world.hovered_piece_uid())
	_expect(bool(removed.get("ok", false)) and int(removed.get("uid", 0)) == 2
		and not state.contains(2) and state.contains(1) and world.hovered_piece_uid() == 0,
		"Dismantling removes exactly the highlighted target and clears highlight")
	var preview := Factory.build_preview(catalog.profile("foundation"))
	root.add_child(preview)
	_expect(_collision_objects(preview).is_empty(),
		"Placement preview has no collision object and remains non-blocking")
	_expect(Factory.PIECES_COLLISION_LAYER == Layers.CONSTRUCTIONS
		and Factory.PREVIEW_COLLISION_LAYER == Layers.PREVIEW,
		"Construction and preview layers follow OST-DEC-012")
	preview.queue_free()
	await _cleanup(ctx)


func _check_lab_scene() -> void:
	var packed := load("res://labs/construction_lab/construction_lab.tscn") as PackedScene
	_expect(packed != null, "Construction Lab scene loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(3)
	var mode_before := str(scene.get("_mode"))
	_expect(mode_before == Placement.MODE_SMART, "Construction Lab starts in smart anchor mode")
	scene.call("_cycle_mode")
	await _frames(1)
	var grid_mode := str(scene.get("_mode"))
	var grid_mesh: MeshInstance3D = scene.get("_grid_mesh") as MeshInstance3D
	_expect(grid_mode == Placement.MODE_GRID and grid_mesh != null and grid_mesh.visible,
		"M key cycle selects Grid mode and shows the discreet grid")
	scene.call("_cycle_mode")
	await _frames(1)
	_expect(str(scene.get("_mode")) == Placement.MODE_FREE,
		"Second mode cycle selects Free mode")
	scene.call("_cycle_mode")
	await _frames(1)
	_expect(str(scene.get("_mode")) == Placement.MODE_SMART and not grid_mesh.visible,
		"Third cycle returns to Smart mode and hides the grid")
	var labels := scene.find_children("*", "RichTextLabel", true, false)
	var hud_text := ""
	if not labels.is_empty():
		hud_text = (labels[0] as RichTextLabel).text
	_expect(hud_text.contains("Accrochage intelligent") and hud_text.contains("Rotation")
		and hud_text.contains("Démontage visé"),
		"HUD exposes mode, rotation and dismantle target without resource costs")
	_expect(hud_text.contains("P0.1.3") and not hud_text.contains("Ressources disponibles"),
		"Construction HUD stays focused on assembly and contains no P0.2-A1 resource display")
	var rects := scene.find_children("*", "ColorRect", true, false)
	_expect(rects.size() >= 2, "Central reticle bars exist in the Construction Lab HUD")
	var snap_marker: MeshInstance3D = scene.get("_snap_marker") as MeshInstance3D
	_expect(snap_marker != null and snap_marker.mesh != null,
		"Snap point marker is available for the selected anchor")
	scene.queue_free()
	await _frames(1)


func _make_context() -> Dictionary:
	var catalog := Catalog.new()
	if catalog.load_file(PROFILES_PATH) != OK:
		push_error(catalog.last_error)
	var state := State.new(catalog)
	var world := World.new()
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


func _profile(ctx: Dictionary, profile_id: String) -> Dictionary:
	return (ctx["catalog"] as ConstructionCatalog).profile(profile_id)


func _anchor_ids(profile: Dictionary) -> Array:
	var ids: Array = []
	for anchor: Dictionary in profile.get("anchors", []):
		ids.append(str(anchor.get("id", "")))
	return ids


func _anchor_position(profile: Dictionary, anchor_id: String) -> Vector3:
	for anchor: Dictionary in profile.get("anchors", []):
		if str(anchor.get("id", "")) == anchor_id:
			var raw: Array = anchor["position"]
			return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	return Vector3.INF


func _vec_array(vector: Vector3) -> Array:
	return [vector.x, vector.y, vector.z]


func _near(a: Vector3, b: Vector3, epsilon: float = 0.01) -> bool:
	return a.distance_to(b) <= epsilon


func _near_vec(a: Vector3, b: Vector3, epsilon: float = 0.01) -> bool:
	return a.distance_to(b) <= epsilon


func _near_size(a: Vector3, expected_xz: Vector2) -> bool:
	return absf(a.x - expected_xz.x) <= 0.01 and absf(a.z - expected_xz.y) <= 0.01


func _has_highlight(node: Node) -> bool:
	if node == null:
		return false
	for mesh: MeshInstance3D in _mesh_instances(node):
		if mesh.material_overlay != null:
			return true
	return false


func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		result.append_array(_mesh_instances(child))
	return result


func _collision_objects(node: Node) -> Array[CollisionObject3D]:
	var result: Array[CollisionObject3D] = []
	if node is CollisionObject3D:
		result.append(node as CollisionObject3D)
	for child: Node in node.get_children():
		result.append_array(_collision_objects(child))
	return result
