extends SceneTree

## P0.1.2 checks: direct edge/end snapping, post intersections, multi-level
## floors and second-storey construction, door frame/window wall/stairs,
## bounded collision junctions, radial construction menu and reused wood kit.

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const State = preload("res://systems/construction/construction_state.gd")
const Placement = preload("res://systems/construction/construction_placement.gd")
const Factory = preload("res://systems/construction/construction_piece_factory.gd")
const Layers = preload("res://systems/construction/construction_layers.gd")
const World = preload("res://labs/construction_lab/construction_world.gd")
const Radial = preload("res://ui/construction/construction_radial.gd")

const PROFILES_PATH := "res://systems/construction/construction_profiles.json"
const DOWN := Vector3.DOWN
const WALL_LIKE_ACCEPTS: Array[String] = ["wall", "half_wall", "door_frame", "window_wall"]

var _checks: int = 0
var _failures: int = 0
var _radial_selected: String = ""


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
	create_timer(90.0).timeout.connect(func(): quit(1))
	_check_profiles_kit_and_validation()
	await _check_edge_end_and_post_snapping()
	await _check_two_level_structure()
	await _check_openings_and_stair()
	await _check_collisions_and_joints()
	await _check_radial_and_lab()
	print("Construction P0.1.2: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_profiles_kit_and_validation() -> void:
	var catalog := Catalog.new()
	_expect(catalog.load_file(PROFILES_PATH) == OK, "P0.1.2 profiles load")
	_expect(catalog.size() == 13, "Thirteen construction profiles load after P0.1.3")
	var expected_prefix := ["foundation", "floor", "small_floor", "wall", "half_wall",
		"post", "beam_1m", "beam_2m", "workbench"]
	_expect(catalog.ids().slice(0, 9) == expected_prefix,
		"P0.1.1 shortcuts 1-9 keep their profile order")
	_expect(catalog.ids().slice(9) == ["door_frame", "window_wall", "stair", "floor_opening"],
		"P0.1.2 pieces remain and P0.1.3 appends the floor opening")
	var expected_category_counts := {
		"foundations": 1, "structure": 3, "walls": 2, "openings": 2,
		"floors": 3, "access": 1, "furniture": 1,
	}
	_expect(Catalog.CATEGORIES.size() == 7, "Seven construction categories are declared")
	for category_id: String in Catalog.CATEGORIES:
		_expect(catalog.profiles_in_category(category_id).size() == int(expected_category_counts[category_id]),
			"Category %s exposes its expected profiles" % category_id)
	var expected_sizes := {
		"door_frame": Vector3(2.0, 2.5, 0.14),
		"window_wall": Vector3(2.0, 2.5, 0.14),
		"stair": Vector3(2.0, 2.64, 4.0),
		"floor_opening": Vector3(2.0, 0.14, 4.0),
	}
	for profile_id: String in expected_sizes:
		_expect(_near(Factory.profile_size(catalog.profile(profile_id)), expected_sizes[profile_id], 0.001),
			"P0.1.2 dimension matches for %s" % profile_id)
	var door := catalog.profile("door_frame")
	var window := catalog.profile("window_wall")
	_expect(_near(Vector3(float(door["opening"]["width"]), float(door["opening"]["height"]),
		float(door["opening"]["sill"])), Vector3(0.9, 2.1, 0.0), 0.001),
		"Door clear opening is 0.90 x 2.10 m at floor level")
	_expect(_near(Vector3(float(window["opening"]["width"]), float(window["opening"]["height"]),
		float(window["opening"]["sill"])), Vector3(1.0, 1.0, 0.9), 0.001),
		"Window clear opening is 1.00 x 1.00 m with a 0.90 m sill")
	_expect(_clear_of_colliders(door, Vector3(0.0, 1.0, 0.0))
		and _inside_a_collider(door, Vector3(-0.7, 1.0, 0.0))
		and _inside_a_collider(door, Vector3(0.0, 2.3, 0.0))
		and Factory.collision_boxes(door).size() == 3,
		"Door frame colliders leave its central opening clear")
	_expect(_clear_of_colliders(window, Vector3(0.0, 1.4, 0.0))
		and _inside_a_collider(window, Vector3(0.0, 0.45, 0.0))
		and _inside_a_collider(window, Vector3(0.0, 2.25, 0.0))
		and _inside_a_collider(window, Vector3(-0.8, 1.4, 0.0))
		and _inside_a_collider(window, Vector3(0.8, 1.4, 0.0))
		and Factory.collision_boxes(window).size() == 4,
		"Window wall colliders preserve the clear window and surrounding wall")
	var stair := catalog.profile("stair")
	var stair_boxes := Factory.collision_boxes(stair)
	var stair_steps_ok := stair_boxes.size() == 12
	var stair_rise := 2.64 / 12.0
	var stair_tread := 4.0 / 12.0
	for index in range(stair_boxes.size()):
		var expected_height := float(index + 1) * stair_rise
		var expected_z := -2.0 + (float(index) + 0.5) * stair_tread
		stair_steps_ok = stair_steps_ok \
			and _near(Vector3(float(stair_boxes[index]["size"].x), float(stair_boxes[index]["size"].y),
				float(stair_boxes[index]["size"].z)), Vector3(1.6, expected_height, stair_tread), 0.001) \
			and absf(float(stair_boxes[index]["center"].z) - expected_z) <= 0.001
	_expect(stair_steps_ok, "P0.1.3 stair has twelve 0.22 m rises and 0.333 m treads over 4 m")
	_expect(str(stair["role"]) == "stair" and not bool(stair["ground_allowed"])
		and int(stair["collision_boxes"].size()) == 12,
		"P0.1.3 stair is a 2 m x 2.64 m x 4 m access profile supported by a floor")
	var opening_profile := catalog.profile("floor_opening")
	_expect(str(opening_profile["role"]) == "floor_opening"
		and Factory.collision_boxes(opening_profile).size() == 2
		and _clear_of_colliders(opening_profile, Vector3(0.0, 0.07, 0.0))
		and _inside_a_collider(opening_profile, Vector3(-0.975, 0.07, 0.0)),
		"Floor opening keeps a clear 1.90 m x 4 m hole between two edge trims")
	for pid: String in ["wall", "half_wall", "door_frame", "window_wall"]:
		var base_anchor := _find_anchor(catalog.profile(pid), "side_px")
		var top_anchor := _find_anchor(catalog.profile(pid), "top_center")
		_expect(_accepts_all(base_anchor, WALL_LIKE_ACCEPTS) and _accepts_all(top_anchor, ["floor"])
			and base_anchor.has("span"),
			"%s joins every wall-like role and supports an upper floor" % pid)
	_expect(_find_anchor(catalog.profile("foundation"), "side_px").has("span")
		and _find_anchor(catalog.profile("floor"), "wall_n").has("span")
		and _find_anchor(catalog.profile("floor"), "support_beam_n") != {}
		and _find_anchor(catalog.profile("floor"), "support_post_nw") != {}
		and _accepts_all(_find_anchor(catalog.profile("post"), "top"), ["post", "floor"]),
		"Direct edge/end spans and multi-level support anchors are declared")
	_expect(ResourceLoader.exists(Factory.WOOD_PLANK_MODEL)
		and ResourceLoader.exists(Factory.WOOD_LOG_MODEL)
		and ResourceLoader.exists(Factory.WOOD_TEXTURE_PATH),
		"Reused pine plank, pine log and existing wood texture are available")
	_expect(_kit_count(catalog, "floor", "ostravon-pine-plank") >= 11
		and _kit_count(catalog, "wall", "ostravon-pine-plank") >= 24
		and _kit_count(catalog, "post", "ostravon-pine-log") == 1
		and _kit_count(catalog, "beam_2m", "ostravon-pine-log") == 1,
		"Wood kit reuses pine planks for floors/walls and pine logs for posts/beams")
	var opening_visual := Factory.build_visual(window)
	var opening_meshes := _mesh_instances(opening_visual)
	_expect(not opening_meshes.is_empty()
		and opening_meshes[0].material_override != null
		and (opening_meshes[0].material_override as StandardMaterial3D).albedo_texture != null,
		"Opening kit reuses the existing wood texture on its procedural boxes")
	opening_visual.free()
	_expect(Factory.uses_model(catalog.profile("workbench"))
		and _kit_count(catalog, "workbench", "ostravon-pine-log") == 0,
		"Workbench keeps its existing GLB binding and is not replaced by the plank kit")
	for profile_id: String in catalog.ids():
		var preview := Factory.build_preview(catalog.profile(profile_id))
		root.add_child(preview)
		if profile_id == "foundation" or profile_id == "stair":
			_expect(_collision_objects(preview).is_empty(),
				"Preview of %s stays non-blocking" % profile_id)
		root.remove_child(preview)
		preview.free()
	_expect(Factory.PIECES_COLLISION_LAYER == Layers.CONSTRUCTIONS
		and Factory.PREVIEW_COLLISION_LAYER == Layers.PREVIEW,
		"Construction and preview layers follow OST-DEC-012")
	var invalid := Catalog.new()
	_expect(invalid.load_json('{"schema_version":1,"profiles":[{"id":"x","display_name":"X","role":"post","base_size":[1,1,1],"ground_allowed":true,"primitive":"box","anchors":[{"id":"base","position":[0,0,0],"normal":[0,-1,0],"accepts":["foundation"]}]}]}') != OK,
		"Profile without a category is rejected")
	_expect(invalid.load_json('{"schema_version":1,"profiles":[{"id":"x","display_name":"X","role":"post","category":"structure","base_size":[1,1,1],"ground_allowed":true,"primitive":"box","anchors":[{"id":"base","position":[0,0,0],"normal":[0,-1,0],"accepts":["foundation"],"span":[[0,0,0],[0,0,0]]}]}]}') != OK,
		"Zero-length anchor span is rejected")
	_expect(invalid.load_json('{"schema_version":1,"profiles":[{"id":"x","display_name":"X","role":"window_wall","category":"openings","base_size":[2,2.5,0.14],"ground_allowed":false,"primitive":"box","opening":{"width":3,"height":1,"sill":0},"anchors":[{"id":"base","position":[0,0,0],"normal":[0,-1,0],"accepts":["foundation"]}]}]}') != OK,
		"Opening larger than the profile is rejected")


func _check_edge_end_and_post_snapping() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var foundation := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	var edge_foundation := world.try_place("foundation", Vector3(0.9, 5, -0.8), DOWN)
	_expect(bool(foundation.get("ok", false)) and bool(edge_foundation.get("ok", false))
		and _near(edge_foundation["transform"].origin, Vector3(2, 0, 0))
		and str(edge_foundation.get("target_anchor", "")) == "side_px"
		and str(edge_foundation.get("piece_anchor", "")) == "side_nx"
		and float(edge_foundation.get("snap_distance", 9.0)) <= 0.15,
		"Aiming near the top rim directly snaps the adjacent foundation edge-to-edge")
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var first_wall := world.try_place("wall", Vector3(0, 5, -0.9), DOWN)
	var next_wall := world.try_place("wall", Vector3(0.94, 5, -0.93), DOWN)
	_expect(bool(first_wall.get("ok", false)) and _near(first_wall["transform"].origin,
		Vector3(0, 0.44, -0.93)) and str(first_wall.get("target_anchor", "")) == "wall_n",
		"A wall snaps directly when aiming the floor edge rim")
	_expect(bool(next_wall.get("ok", false)) and bool(first_wall.get("ok", false))
		and _near(next_wall["transform"].origin, Vector3(2, 0.44, -0.93))
		and str(next_wall.get("target_anchor", "")) == "side_px"
		and str(next_wall.get("piece_anchor", "")) == "side_nx"
		and float(next_wall.get("snap_distance", 9.0)) <= 0.1,
		"Aiming the top end of a wall extends it without aiming its centre")
	if bool(first_wall.get("ok", false)) and bool(next_wall.get("ok", false)):
		var first_width := (first_wall["transform"] as Transform3D).basis.x
		var next_width := (next_wall["transform"] as Transform3D).basis.x
		var end_a := (first_wall["transform"] as Transform3D).origin + first_width * 1.0
		var end_b := (next_wall["transform"] as Transform3D).origin - next_width * 1.0
		_expect(_near(end_a, end_b, 0.001), "Extended wall ends meet exactly without gap or overhang")
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	var state: ConstructionState = ctx["state"]
	var platform_ok := await _build_two_by_two_platform(world)
	_expect(platform_ok, "2 x 2 platform foundations and floors are ready for post tests")
	var central_post := world.try_place("post", Vector3(0.95, 5, 0.95), DOWN)
	_expect(bool(central_post.get("ok", false))
		and _near(central_post["transform"].origin, Vector3(1, 0.44, 1))
		and str(central_post.get("piece_anchor", "")) == "base",
		"Aiming near a four-floor intersection snaps the post to the exact grid intersection")
	var edge_post := world.try_place("post", Vector3(-1, 5, 1), DOWN)
	_expect(bool(edge_post.get("ok", false))
		and _near(edge_post["transform"].origin, Vector3(-1, 0.44, 1)),
		"A post snaps exactly on a shared edge intersection between two floors")
	var north_wall := world.try_place("wall", Vector3(0, 5, -0.9), DOWN)
	_expect(bool(north_wall.get("ok", false))
		and _near(north_wall["transform"].origin, Vector3(0, 0.44, -0.93)),
		"North wall is placed on the platform before wall-end post aiming")
	var wall_end_post := world.try_place("post", Vector3(0.94, 5, -0.93), DOWN)
	_expect(bool(wall_end_post.get("ok", false))
		and _near(wall_end_post["transform"].origin, Vector3(1, 0.44, -1), 0.002)
		and bool(wall_end_post.get("fallback_anchor", false))
		and str(wall_end_post.get("piece_anchor", "")) == "base",
		"Aiming a wall end snaps a post to the underlying floor grid intersection")
	_expect(state.piece_count() == 12 and world.piece_node_count() == 12,
		"Platform, wall and three posts coexist without phantom pieces")
	await _cleanup(ctx)


func _check_two_level_structure() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var state: ConstructionState = ctx["state"]
	_expect(await _build_two_by_two_platform(world), "Two-level test starts from a 2 x 2 ground platform")
	var wall_origins: Array[Vector3] = []
	for x: float in [0.0, 2.0]:
		var north := world.try_place("wall", Vector3(x, 5, -0.9), DOWN)
		var south := world.try_place("wall", Vector3(x, 5, 2.9), DOWN)
		wall_origins.append(north.get("transform", Transform3D.IDENTITY).origin)
		wall_origins.append(south.get("transform", Transform3D.IDENTITY).origin)
	for z: float in [0.0, 2.0]:
		var west := world.try_place("wall", Vector3(-0.9, 5, z), DOWN)
		var east := world.try_place("wall", Vector3(2.9, 5, z), DOWN)
		wall_origins.append(west.get("transform", Transform3D.IDENTITY).origin)
		wall_origins.append(east.get("transform", Transform3D.IDENTITY).origin)
	var perimeter_ok := state.piece_count() == 16
	for origin: Vector3 in wall_origins:
		perimeter_ok = perimeter_ok and absf(origin.y - 0.44) <= 0.002
	_expect(perimeter_ok, "Eight 2.5 m perimeter walls close the ground storey with corner joints")
	var upper_tile_centers: Array[Vector2] = [Vector2(0, 0), Vector2(2, 0), Vector2(0, 2), Vector2(2, 2)]
	var upper_floor_ok := true
	for tile: Vector2 in upper_tile_centers:
		var north_row := is_zero_approx(tile.y)
		var wall_top_z := tile.y - 0.93 if north_row else tile.y + 0.93
		var expected_piece_anchor := "support_n" if north_row else "support_s"
		var solution := world.try_place("floor", Vector3(tile.x, 7, wall_top_z), DOWN)
		upper_floor_ok = upper_floor_ok and bool(solution.get("ok", false)) \
			and _near(solution["transform"].origin, Vector3(tile.x, 2.94, tile.y), 0.002) \
			and str(solution.get("target_anchor", "")) == "top_center" \
			and str(solution.get("piece_anchor", "")) == expected_piece_anchor
	_expect(upper_floor_ok and state.piece_count() == 20,
		"Four upper floors rest at 2.94 m on wall tops over their matching ground tiles")
	var second_wall := world.try_place("wall", Vector3(0, 7, -0.9), DOWN)
	_expect(bool(second_wall.get("ok", false))
		and _near(second_wall["transform"].origin, Vector3(0, 3.08, -0.93))
		and absf(float(second_wall["transform"].origin.y) - 3.08) <= 0.002,
		"Second-storey walls continue on the upper floor top at 3.08 m")
	var second_window := world.try_place("window_wall", Vector3(2, 7, -0.9), DOWN)
	_expect(bool(second_window.get("ok", false))
		and _near(second_window["transform"].origin, Vector3(2, 3.08, -0.93)),
		"A window wall also builds normally on the second storey")
	var second_floor_record := state.piece(17)
	_expect(str(second_floor_record.get("profile_id", "")) == "floor"
		and _near((second_floor_record["transform"] as Transform3D).origin, Vector3(0, 2.94, 0), 0.002),
		"Upper floor state stores the exact second-level height")
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	state = ctx["state"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
	var posts_ok := true
	for corner: Vector2 in corners:
		var post := world.try_place("post", Vector3(corner.x * 0.98, 5, corner.y * 0.98), DOWN)
		posts_ok = posts_ok and bool(post.get("ok", false)) \
			and _near(post["transform"].origin, Vector3(corner.x, 0.44, corner.y), 0.002)
	_expect(posts_ok and state.piece_count() == 6, "Four corner posts stand on the ground floor corners")
	var beam := world.try_place("beam_2m", Vector3(0, 2.83, -1), Vector3.RIGHT)
	_expect(bool(beam.get("ok", false)) and _near(beam["transform"].origin, Vector3(0, 2.72, -1), 0.002)
		and str(beam.get("target_anchor", "")) == "beam_nx" and str(beam.get("piece_anchor", "")) == "end_b",
		"A 2 m beam joins the north post pair at beam level")
	var floor_on_beam := world.try_place("floor", Vector3(0, 6, -1), DOWN)
	_expect(bool(floor_on_beam.get("ok", false))
		and _near(floor_on_beam["transform"].origin, Vector3(0, 2.94, 0), 0.002)
		and str(floor_on_beam.get("target_anchor", "")) == "top_center"
		and str(floor_on_beam.get("piece_anchor", "")) == "support_beam_n",
		"An upper floor snaps at 2.94 m on a beam top and aligns over the ground tile")
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	world.try_place("post", Vector3(-0.98, 5, -0.98), DOWN)
	var floor_on_post := world.try_place("floor", Vector3(-1, 5, -1), DOWN)
	_expect(bool(floor_on_post.get("ok", false))
		and _near(floor_on_post["transform"].origin, Vector3(0, 2.94, 0), 0.002)
		and str(floor_on_post.get("target_anchor", "")) == "top"
		and str(floor_on_post.get("piece_anchor", "")) == "support_post_nw",
		"An upper floor snaps on a post top and picks the corner anchor matching the floor below")
	await _cleanup(ctx)


func _check_openings_and_stair() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var state: ConstructionState = ctx["state"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("foundation", Vector3(4, 0.15, 0), Vector3.LEFT)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(2, 5, 0), DOWN)
	var door := world.try_place("door_frame", Vector3(0, 5, -0.9), DOWN)
	_expect(bool(door.get("ok", false)) and _near(door["transform"].origin, Vector3(0, 0.44, -0.93))
		and str(door.get("target_anchor", "")) == "wall_n",
		"A door frame snaps directly on a floor edge like a wall module")
	var window := world.try_place("window_wall", Vector3(2, 1.69, -0.93), Vector3.LEFT)
	_expect(bool(window.get("ok", false)) and bool(door.get("ok", false))
		and _near(window["transform"].origin, Vector3(2, 0.44, -0.93))
		and str(window.get("target_anchor", "")) == "side_px"
		and str(window.get("piece_anchor", "")) == "side_nx"
		and int(window.get("target_uid", 0)) == int(door.get("uid", -1)),
		"A window wall joins a door frame end-to-end through wall-like side anchors")
	if bool(door.get("ok", false)) and bool(window.get("ok", false)):
		var door_body := world.piece_node(int(door["uid"]))
		var window_body := world.piece_node(int(window["uid"]))
		_expect(door_body != null and window_body != null
			and door_body.collision_layer == Layers.CONSTRUCTIONS
			and window_body.collision_layer == Layers.CONSTRUCTIONS
			and _collision_shape_count(door_body) == 3
			and _collision_shape_count(window_body) == 4,
			"Placed opening bodies use layer 16 and compound opening colliders")
		_expect(_near(window["transform"].origin - door["transform"].origin, Vector3(2, 0, 0), 0.002),
			"Door and window modules abut exactly on the 2 m grid without gap or overhang")
		var window_profile := _profile(ctx, "window_wall")
		var beam_clear := world.placement_block_reason(_profile(ctx, "beam_1m"),
			Transform3D(Basis.IDENTITY, Vector3(2, 1.5, -0.93)))
		var beam_blocked := world.placement_block_reason(_profile(ctx, "beam_1m"),
			Transform3D(Basis.IDENTITY, Vector3(2, 2.2, -0.93)))
		_expect(beam_clear.is_empty() and beam_blocked == Placement.COLLISION,
			"Window clearance lets a 1 m beam pass through the opening and blocks the lintel")
		var door_clear := _clear_of_colliders(_profile(ctx, "door_frame"), Vector3(0.0, 1.0, 0.0))
		_expect(door_clear and beam_clear.is_empty(), "Door and window clearances match their collision boxes")
		_expect(str(window_profile.get("role", "")) == "window_wall",
			"Window profile keeps its opening role")
	_expect(state.piece_count() == 6 and world.piece_node_count() == 6,
		"Openings join the modular building state one piece per placement")
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	state = ctx["state"]
	world.try_place("foundation", Vector3(0, 5, -2), DOWN)
	world.try_place("floor", Vector3(0, 5, -2), DOWN)
	var stair := world.try_place("stair", Vector3(0, 5, -2), DOWN)
	_expect(bool(stair.get("ok", false))
		and _near(stair["transform"].origin, Vector3(0, 0.44, -3), 0.002)
		and str(stair.get("target_anchor", "")) == "top_center"
		and str(stair.get("piece_anchor", "")) == "base",
		"P0.1.3 stair snaps on a floor module centre with its 2 x 4 m footprint offset to the frame")
	if bool(stair.get("ok", false)):
		var stair_body := world.piece_node(int(stair["uid"]))
		_expect(stair_body != null and stair_body.collision_layer == Layers.CONSTRUCTIONS
			and _collision_shape_count(stair_body) == 1
			and _stair_has_walk_ramp(stair_body),
			"Placed stair uses layer 16 with the P0.1.4 smooth walk-ramp collider")
		var landing := (stair["transform"] as Transform3D) * Vector3(0.0, 2.64, 2.0)
		_expect(_near(landing, Vector3(0, 3.08, -1), 0.002),
			"Stair top landing reaches 3.08 m exactly at the top edge z = -1")
		var solid_floor_blocked := world.placement_block_reason(_profile(ctx, "floor"),
			Transform3D(Basis.IDENTITY, Vector3(0, 2.94, -2)))
		_expect(solid_floor_blocked == Placement.COLLISION,
			"A solid floor cannot be placed through the stair volume")
		var opening_clear := world.placement_block_reason(_profile(ctx, "floor_opening"),
			Transform3D(Basis.IDENTITY, Vector3(0, 2.94, -3)))
		_expect(opening_clear.is_empty(),
			"The adapted floor opening lets the stair pass without collision")
		var buried_floor := world.placement_block_reason(_profile(ctx, "floor"),
			Transform3D(Basis.IDENTITY, Vector3(0, 0.44, -2)))
		_expect(buried_floor == Placement.COLLISION,
			"A floor cannot be buried inside the stair volume")
	_expect(state.piece_count() == 3, "Stair placement keeps one authoritative piece record")
	await _cleanup(ctx)


func _check_collisions_and_joints() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var wall_profile := _profile(ctx, "wall")
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var north := world.try_place("wall", Vector3(0, 5, -0.9), DOWN)
	var north_origin := (north.get("transform", Transform3D.IDENTITY) as Transform3D).origin
	var duplicate := world.placement_block_reason(wall_profile, Transform3D(Basis.IDENTITY, north_origin))
	var collinear := world.placement_block_reason(wall_profile,
		Transform3D(Basis.IDENTITY, north_origin + Vector3(0.5, 0, 0)))
	var corner := world.placement_block_reason(wall_profile,
		Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.93, 0.44, 0.0)))
	_expect(duplicate == Placement.COLLISION, "An identical wall overlap is refused")
	_expect(collinear == Placement.COLLISION,
		"Two collinear walls overlapping 1.5 m are refused despite the joint tolerance")
	_expect(corner.is_empty(), "A right-angle wall corner overlap stays allowed as a bounded modular joint")
	var post_profile := _profile(ctx, "post")
	var buried_post := world.placement_block_reason(post_profile,
		Transform3D(Basis.IDENTITY, Vector3(0, 0.3, 0)))
	_expect(buried_post == Placement.COLLISION,
		"A post buried in the middle of a floor support is refused")
	var stair_blocked := world.placement_block_reason(_profile(ctx, "stair"),
		Transform3D(Basis.IDENTITY, Vector3(0, 0.44, 0)))
	_expect(stair_blocked == Placement.COLLISION,
		"A full stair volume overlapping the room wall is refused")
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	var beam_profile := _profile(ctx, "beam_2m")
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	world.try_place("post", Vector3(-0.98, 5, -0.98), DOWN)
	world.try_place("post", Vector3(0.98, 5, -0.98), DOWN)
	var beam := world.try_place("beam_2m", Vector3(0, 2.83, -1), Vector3.RIGHT)
	var beam_origin := (beam.get("transform", Transform3D.IDENTITY) as Transform3D).origin
	var beam_overlap := world.placement_block_reason(beam_profile,
		Transform3D(Basis.IDENTITY, beam_origin + Vector3(0.5, 0, 0)))
	_expect(beam_overlap == Placement.COLLISION,
		"Two collinear beams overlapping along their length are refused")
	var beam_cross := world.placement_block_reason(_profile(ctx, "beam_1m"),
		Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-1, 2.83 - 0.11, -1)))
	_expect(beam_cross.is_empty(),
		"A perpendicular beam crossing a post at beam level remains a valid joint")
	await _cleanup(ctx)


func _check_radial_and_lab() -> void:
	var catalog := Catalog.new()
	catalog.load_file(PROFILES_PATH)
	var radial := Radial.new()
	root.add_child(radial)
	_expect(radial.configure(catalog) == OK, "Construction radial configures from the catalog")
	await _frames(1)
	var snapshot := radial.snapshot()
	_expect(snapshot.size() == 7, "Radial exposes seven category segments")
	var category_ids: Array[String] = []
	var flattened: Array[String] = []
	for category: Dictionary in snapshot:
		category_ids.append(str(category["id"]))
		for profile_id: Variant in category["entries"]:
			flattened.append(str(profile_id))
	_expect(category_ids == Catalog.CATEGORIES,
		"Radial categories follow foundations, structure, walls, openings, floors, access, furniture order")
	_expect(flattened.size() == 13 and flattened.has("stair") and flattened.has("door_frame")
		and flattened.has("window_wall") and flattened.has("floor_opening")
		and flattened.has("workbench"),
		"Radial lists every construction piece including openings, stair and floor opening")
	_expect(radial.has_method("_draw_piece_glyph") and radial.has_method("handle_input"),
		"Radial provides visual piece previews and input handling")
	_radial_selected = ""
	radial.piece_selected.connect(func(profile_id: String) -> void: _radial_selected = profile_id)
	radial.open_menu("wall")
	_expect(radial.is_open() and radial.visible
		and radial.selected_category_id() == "walls" and radial.selected_profile_id() == "wall",
		"Opening the radial highlights the category of the current piece")
	radial.cycle_entry(1)
	_expect(radial.selected_profile_id() == "half_wall",
		"Wheel cycling changes the previewed piece inside the aimed category")
	radial.select_category("openings")
	_expect(radial.selected_category_id() == "openings"
		and radial.selected_profile_id() == "door_frame",
		"Moving to the openings category previews its first piece")
	radial.select_profile("window_wall")
	radial.confirm_current()
	_expect(not radial.is_open() and not radial.visible
		and _radial_selected == "window_wall",
		"Confirming closes the radial and emits the chosen piece")
	radial.open_menu("stair")
	radial.cancel_menu()
	_expect(not radial.is_open() and _radial_selected == "window_wall",
		"Cancelling closes the radial without changing the selected piece")
	radial.open_menu("foundation")
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(4, 0)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	_expect(radial.handle_input(motion) and radial.handle_input(wheel),
		"Open radial consumes aimed mouse motion and wheel input")
	radial.cancel_menu()
	radial.queue_free()
	await _frames(1)

	var packed := load("res://labs/construction_lab/construction_lab.tscn") as PackedScene
	_expect(packed != null, "Construction Lab scene still loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(3)
	var labels := scene.find_children("*", "RichTextLabel", true, false)
	var hud_text := "" if labels.is_empty() else (labels[0] as RichTextLabel).text
	_expect(hud_text.contains("P0.1.4") and hud_text.contains("Accrochage intelligent")
		and hud_text.contains("Rotation") and hud_text.contains("Démontage visé")
		and hud_text.contains("B radial") and not hud_text.contains("Ressources disponibles"),
		"Compact P0.1.4 HUD keeps mode, rotation, dismantle target and radial shortcut without resource UI")
	_expect(hud_text.length() < 700 and not hud_text.contains("Choix :"),
		"HUD drops the long piece list in favour of the radial menu")
	var lab_radial: ConstructionRadial = scene.get("_radial") as ConstructionRadial
	_expect(lab_radial != null and not lab_radial.is_open() and not lab_radial.visible,
		"Lab embeds the construction radial closed by default")
	scene.call("_toggle_radial")
	_expect(lab_radial != null and lab_radial.is_open() and lab_radial.visible,
		"Radial shortcut opens the construction menu in the lab")
	lab_radial.select_profile("stair")
	lab_radial.confirm_current()
	await _frames(1)
	_expect(not lab_radial.is_open() and str(scene.call("_current_profile_id")) == "stair",
		"Confirming from the lab radial selects the stair piece for placement")
	scene.call("_select_profile", 8)
	_expect(str(scene.call("_current_profile_id")) == "workbench",
		"Legacy shortcut index 9 still selects the workbench")
	scene.call("_select_profile", 10)
	_expect(str(scene.call("_current_profile_id")) == "window_wall",
		"Profile indices beyond 9 remain selectable programmatically")
	scene.queue_free()
	await _frames(1)


func _build_two_by_two_platform(world: ConstructionWorld) -> bool:
	var first := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	var east := world.try_place("foundation", Vector3(4, 0.15, 0), Vector3.LEFT)
	var south := world.try_place("foundation", Vector3(0, 0.15, 4), Vector3.FORWARD)
	var south_east := world.try_place("foundation", Vector3(2, 0.15, 4), Vector3.FORWARD)
	var ok := bool(first.get("ok", false)) and bool(east.get("ok", false)) \
		and bool(south.get("ok", false)) and bool(south_east.get("ok", false))
	var tiles: Array[Vector2] = [Vector2(0, 0), Vector2(2, 0), Vector2(0, 2), Vector2(2, 2)]
	for tile: Vector2 in tiles:
		var floor_solution := world.try_place("floor", Vector3(tile.x, 5, tile.y), DOWN)
		ok = ok and bool(floor_solution.get("ok", false)) \
			and _near(floor_solution.get("transform", Transform3D.IDENTITY).origin,
				Vector3(tile.x, 0.3, tile.y), 0.002)
	return ok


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


func _find_anchor(profile: Dictionary, anchor_id: String) -> Dictionary:
	for anchor: Dictionary in profile.get("anchors", []):
		if str(anchor.get("id", "")) == anchor_id:
			return anchor
	return {}


func _accepts_all(anchor: Dictionary, roles: Array[String]) -> bool:
	if anchor.is_empty():
		return false
	var accepts: Array = anchor.get("accepts", [])
	for role: String in roles:
		if not accepts.has(role):
			return false
	return true


func _clear_of_colliders(profile: Dictionary, point: Vector3) -> bool:
	for box: Dictionary in Factory.collision_boxes(profile):
		var center: Vector3 = box["center"]
		var size: Vector3 = box["size"]
		if absf(point.x - center.x) < size.x * 0.5 \
				and absf(point.y - center.y) < size.y * 0.5 \
				and absf(point.z - center.z) < size.z * 0.5:
			return false
	return true


func _inside_a_collider(profile: Dictionary, point: Vector3) -> bool:
	return not _clear_of_colliders(profile, point)


func _kit_count(catalog: ConstructionCatalog, profile_id: String, asset_tag: String) -> int:
	var visual := Factory.build_visual(catalog.profile(profile_id))
	var count := _kit_asset_count(visual, asset_tag)
	visual.free()
	return count


func _kit_asset_count(node: Node, asset_tag: String) -> int:
	var count := 0
	if str(node.get_meta("kit_asset", "")) == asset_tag:
		count += 1
	for child: Node in node.get_children():
		count += _kit_asset_count(child, asset_tag)
	return count


func _stair_has_walk_ramp(body: Node) -> bool:
	for child: Node in body.get_children():
		if child is CollisionShape3D:
			var shape := (child as CollisionShape3D).shape
			if shape is ConvexPolygonShape3D \
					and (shape as ConvexPolygonShape3D).points.size() == 6:
				return true
	return false


func _collision_shape_count(node: Node) -> int:
	if node == null:
		return 0
	var count := 0
	for child: Node in node.get_children():
		if child is CollisionShape3D:
			count += 1
	return count


func _collision_objects(node: Node) -> Array[CollisionObject3D]:
	var result: Array[CollisionObject3D] = []
	if node is CollisionObject3D:
		result.append(node as CollisionObject3D)
	for child: Node in node.get_children():
		result.append_array(_collision_objects(child))
	return result


func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		result.append_array(_mesh_instances(child))
	return result


func _near(a: Vector3, b: Vector3, epsilon: float = 0.01) -> bool:
	return a.distance_to(b) <= epsilon
