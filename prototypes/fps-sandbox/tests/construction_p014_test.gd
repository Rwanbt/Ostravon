extends SceneTree

## P0.1.4 checks: root-cause fixes for human P0.1.3 defects. Measures real
## positions, visual bounds, clearances, placement orders, FPS motion and UI
## consistency. Human feelings/validation remain separate.

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const State = preload("res://systems/construction/construction_state.gd")
const Placement = preload("res://systems/construction/construction_placement.gd")
const Factory = preload("res://systems/construction/construction_piece_factory.gd")
const Layers = preload("res://systems/construction/construction_layers.gd")
const World = preload("res://labs/construction_lab/construction_world.gd")

const PROFILES_PATH := "res://systems/construction/construction_profiles.json"
const DOWN := Vector3.DOWN
const LEFT := Vector3.LEFT
const RIGHT := Vector3.RIGHT
const FORWARD := Vector3.FORWARD
const BACK := Vector3.BACK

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
	create_timer(150.0).timeout.connect(func(): quit(1))
	_check_profiles_and_visual_kit()
	await _check_foundations_and_orders()
	await _check_beam_post_matrix()
	await _check_wall_fill_slots_and_rotations()
	await _check_recipe_fps_entry_stairs_and_debug()
	await _check_lab_hover_debug_and_p014_scene()
	print("Construction P0.1.4: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_profiles_and_visual_kit() -> void:
	var catalog := Catalog.new()
	_expect(catalog.load_file(PROFILES_PATH) == OK, "P0.1.4 profiles load")
	_expect(catalog.size() == 13, "Profile count remains 13 (no new profile introduced)")
	var foundation := catalog.profile("foundation")
	var top := _find_anchor(foundation, "top_center")
	var base := _find_anchor(foundation, "base")
	_expect(_accepts_all(top, ["foundation", "floor", "workbench", "stair"])
		and _accepts_all(base, ["foundation"]),
		"Foundation exposes vertical top_center -> base stacking anchors")
	for bid: String in ["beam_1m", "beam_2m"]:
		_expect(_accepts_all(_find_anchor(catalog.profile(bid), "end_a"), ["beam"])
			and _accepts_all(_find_anchor(catalog.profile(bid), "end_b"), ["beam"]),
			"%s ends accept beam-to-beam extension/corner junctions" % bid)
	# Floor visual must close its perimeter down to the underside.
	var floor_visual := Factory.build_visual(catalog.profile("floor"))
	var rim_boxes: Array[AABB] = []
	for child: Node in floor_visual.get_children():
		if child is MeshInstance3D and str(child.get_meta("kit_part", "")) == "floor_rim":
			var mesh := child as MeshInstance3D
			var local_box := mesh.get_aabb()
			rim_boxes.append(AABB(local_box.position + mesh.position, local_box.size))
	_expect(rim_boxes.size() == 4, "Floor visual kit has four perimeter rim joists")
	var covers_north := false
	var covers_south := false
	var covers_west := false
	var covers_east := false
	for box: AABB in rim_boxes:
		var min_corner := box.position
		var max_corner := box.position + box.size
		_expect(min_corner.y <= 0.001 and absf(min_corner.y) <= 0.002,
			"Floor rim reaches the floor underside without a levitation gap")
		if min_corner.z <= -0.999 and max_corner.x >= 0.999 and min_corner.x <= -0.999:
			covers_north = true
		if max_corner.z >= 0.999 and min_corner.x <= -0.999:
			covers_south = true
		if min_corner.x <= -0.999 and min_corner.z <= -0.999:
			covers_west = true
		if max_corner.x >= 0.999 and max_corner.z >= 0.999:
			covers_east = true
	_expect(covers_north and covers_south and covers_west and covers_east,
		"Floor rim covers all four outer edges from y=0 to the plank underside")
	floor_visual.free()
	# Stair body uses the solid sloped wedge, not 12 discrete step boxes.
	var stair := catalog.profile("stair")
	var stair_body := Factory.build_body(stair)
	var shape_nodes: Array[CollisionShape3D] = []
	for child: Node in stair_body.get_children():
		if child is CollisionShape3D:
			shape_nodes.append(child as CollisionShape3D)
	_expect(shape_nodes.size() == 1 and shape_nodes[0].shape is ConvexPolygonShape3D
		and (shape_nodes[0].shape as ConvexPolygonShape3D).points.size() == 6,
		"Stair body exposes one convex 6-point solid walk ramp instead of step boxes")
	if shape_nodes.size() == 1 and shape_nodes[0].shape is ConvexPolygonShape3D:
		var points := (shape_nodes[0].shape as ConvexPolygonShape3D).points
		var top_min := INF
		var top_max := -INF
		var bottom_min := INF
		for point: Vector3 in points:
			if point.z > 1.99 and point.y > 2.5:
				top_min = minf(top_min, point.y)
				top_max = maxf(top_max, point.y)
			bottom_min = minf(bottom_min, point.y)
		_expect(absf(bottom_min) <= 0.001 and top_min >= 2.53 and absf(top_max - 2.64) <= 0.001,
			"Stair ramp is solid from floor level to the 2.64 m landing edge")
	stair_body.free()
	_expect(Factory.HIGHLIGHT_COLOR.a >= 0.5, "Dismantle highlight stays strong")


func _check_foundations_and_orders() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var state: ConstructionState = ctx["state"]
	var first := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	var side := world.try_place("foundation", Vector3(0.9, 5, -0.8), DOWN)
	_expect(bool(first.ok) and bool(side.ok)
		and _near(side.transform.origin, Vector3(2, 0, 0), 0.001)
		and str(side.target_anchor) == "side_px" and str(side.piece_anchor) == "side_nx",
		"Horizontal foundation-to-foundation remains edge-to-edge at 2.00 m")
	var stack1 := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	_expect(bool(stack1.ok) and _near(stack1.transform.origin, Vector3(0, 0.30, 0), 0.002)
		and str(stack1.target_anchor) == "top_center" and str(stack1.piece_anchor) == "base",
		"Foundation stacks vertically by top_center -> base at exactly +0.30 m")
	var stack2 := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	_expect(bool(stack2.ok) and _near(stack2.transform.origin, Vector3(0, 0.60, 0), 0.002),
		"Second vertical foundation layer stacks at +0.60 m without drift")
	var floor_on_stack := world.try_place("floor", Vector3(0, 5, 0), DOWN)
	_expect(bool(floor_on_stack.ok)
		and _near(floor_on_stack.transform.origin, Vector3(0, 0.90, 0), 0.002)
		and str(floor_on_stack.target_anchor) == "top_center",
		"Floor rests on the two-high stacked foundation top at +0.90 m")
	# Free mode 1 cm horizontal foundation overlap must now be refused.
	var overlap := world.evaluate("foundation", Vector3(-1.99, 5, 0), DOWN, 0, 100.0,
		Placement.MODE_FREE)
	_expect(not bool(overlap.ok) and str(overlap.reason) == Placement.COLLISION,
		"Free-mode foundation overlap of 0.01 m is refused (shrink tolerance 0.002 m)")
	_expect(state.piece_count() == 5, "Foundation order tests keep coherent state")
	await _cleanup(ctx)

	# Same representative single-bay structure in three reasonable orders.
	var order_a := await _build_order_scene(["foundation", "floor", "posts", "wall", "beam", "upper"])
	var order_b := await _build_order_scene(["foundation", "floor", "wall", "posts", "beam", "upper"])
	var order_c := await _build_order_scene(["foundation", "floor", "posts", "beam", "wall", "upper"])
	_expect(order_a["ok"] and order_b["ok"] and order_c["ok"],
		"Representative bay builds in three different piece orders (posts/wall/beam/upper floor)")
	if order_a["ok"] and order_b["ok"] and order_c["ok"]:
		_expect(_same_signature(order_a["signature"], order_b["signature"])
			and _same_signature(order_a["signature"], order_c["signature"]),
			"All three placement orders converge to identical piece profiles/origins")
	_expect(absf((order_b["wall_origin"] as Vector3).z + 0.93) <= 0.002
		and absf((order_b["beam_origin"] as Vector3).y - 2.72) <= 0.002
		and float(order_b["wall_visual_trim_x"]) <= 0.001
		and float(order_b["wall_visual_trim_z"]) <= 0.001,
		"Single north wall keeps full visual width without spurious trim")
	pass


func _check_beam_post_matrix() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
	var anchor_y := 0.44 + 2.39
	var dirs := [
		["+X", Vector3(0.0, anchor_y, -1.0), Vector3(-1, 0, 0), "beam_px"],
		["-X", Vector3(-2.0, anchor_y, -1.0), Vector3(1, 0, 0), "beam_nx"],
		["+Z", Vector3(-1.0, anchor_y, 0.0), FORWARD, "beam_pz"],
		["-Z", Vector3(-1.0, anchor_y, -2.0), BACK, "beam_nz"],
	]
	var placed_directions := 0
	for probe: Array in dirs:
		var solution := world.evaluate("beam_2m", probe[1], probe[2])
		_expect(bool(solution.ok) and str(solution.target_anchor) == str(probe[3]),
			"Post beam anchor %s accepts a beam from its face" % probe[3])
		if bool(solution.ok):
			placed_directions += 1
	_expect(placed_directions == 4,
		"All four horizontal post-to-beam directions are reachable")
	# Multiple beams at the same post, including perpendicular + opposite.
	var beam_x := world.try_place("beam_2m", Vector3(0.0, anchor_y, -1.0), Vector3(-1, 0, 0))
	var beam_nx := world.try_place("beam_2m", Vector3(-2.0, anchor_y, -1.0), Vector3(1, 0, 0))
	var beam_pz := world.try_place("beam_2m", Vector3(-1.06, anchor_y, 0.0), FORWARD)
	_expect(bool(beam_x.ok) and bool(beam_nx.ok) and bool(beam_pz.ok)
		and _near(beam_x.transform.origin, Vector3(0, 2.72, -1), 0.002)
		and _near(beam_nx.transform.origin, Vector3(-2, 2.72, -1), 0.002)
		and _near(beam_pz.transform.origin, Vector3(-1, 2.72, 0), 0.002),
		"Opposite and perpendicular beams can be added to the same existing post")
	# Beam-to-beam collinear extension and perpendicular rotated corner.
	var extension := world.try_place("beam_2m", Vector3(2.0, anchor_y, -1.0), LEFT)
	_expect(bool(extension.ok)
		and _near(extension.transform.origin, Vector3(2.0, 2.72, -1.0), 0.002)
		and str(extension.target_anchor) == "end_b" and str(extension.piece_anchor) == "end_a",
		"Beam ends connect end-to-end in collinear extension")
	var corner_solution := world.evaluate("beam_2m", Vector3(4.0, anchor_y, -1.0), LEFT, 1)
	_expect(bool(corner_solution.ok)
		and str(corner_solution.target_anchor) == "end_b"
		and str(corner_solution.piece_anchor) == "end_a",
		"Beam-to-beam corner with 90 degree rotation joins at the existing beam end")
	if bool(corner_solution.ok):
		var rotated_basis: Basis = (corner_solution.transform as Transform3D).basis
		var joined_end := (corner_solution.transform as Transform3D) \
			* _anchor_pos(_profile(ctx, "beam_2m"), "end_a")
		_expect(absf(rotated_basis.x.dot(Vector3.RIGHT)) <= 0.01
			and absf(rotated_basis.x.dot(Vector3.BACK)) >= 0.99
			and _near(joined_end, Vector3(3.0, anchor_y, -1.0), 0.003),
			"Rotated corner beam extends perpendicular from the joined end point")
	# A beam buried through the middle of a wall is still refused.
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	world.try_place("wall", Vector3(0, 5, -0.9), DOWN)
	var buried := world.placement_block_reason(_profile(ctx, "beam_2m"),
		Transform3D(Basis.IDENTITY, Vector3(0, 1.50, -0.93)))
	var top_plate := world.placement_block_reason(_profile(ctx, "beam_2m"),
		Transform3D(Basis.IDENTITY, Vector3(0, 2.72, -0.93)))
	_expect(buried == Placement.COLLISION and top_plate.is_empty(),
		"Beam-wall joint allows top plate band but refuses a beam buried mid-wall")
	await _cleanup(ctx)


func _check_wall_fill_slots_and_rotations() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var state: ConstructionState = ctx["state"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
	world.try_place("post", Vector3(0.99, 5, -0.99), DOWN)
	# Aim horizontally through the gap between the two posts at wall height.
	var wall := world.try_place("wall", Vector3(0, 1.65, -3.0), BACK)
	_expect(bool(wall.ok) and _near(wall.transform.origin, Vector3(0, 0.44, -0.93), 0.002)
		and str(wall.target_anchor) == "wall_n" and bool(wall.get("slot_aim", false))
		and str(wall.piece_anchor) == "base",
		"Aiming the wall slot between two posts places a wall with no precision floor aim")
	_expect(state.piece_count() == 5, "Wall between posts is accepted without disabling collisions")
	await _cleanup(ctx)

	for profile_id: String in ["door_frame", "window_wall"]:
		ctx = await _make_context()
		world = ctx["world"]
		world.try_place("foundation", Vector3(0, 5, 0), DOWN)
		world.try_place("floor", Vector3(0, 5, 0), DOWN)
		world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
		world.try_place("post", Vector3(0.99, 5, -0.99), DOWN)
		var fill := world.try_place(profile_id, Vector3(0, 1.65, -3.0), BACK)
		_expect(bool(fill.ok) and _near(fill.transform.origin, Vector3(0, 0.44, -0.93), 0.002)
			and bool(fill.get("slot_aim", false))
			and str(fill.target_anchor) == "wall_n",
			"%s can be placed between two posts via its wall slot" % profile_id)
		if profile_id == "door_frame" and bool(fill.ok):
			var door_clear: Dictionary = _profile(ctx, "door_frame").get("opening", {})
			_expect(absf(float(door_clear.get("width", 0.0)) - 0.9) <= 0.001
				and absf(float(door_clear.get("height", 0.0)) - 2.1) <= 0.001,
				"Door between posts keeps its 0.90 x 2.10 m clear opening")
		if profile_id == "window_wall" and bool(fill.ok):
			var window_clear: Dictionary = _profile(ctx, "window_wall").get("opening", {})
			_expect(absf(float(window_clear.get("width", 0.0)) - 1.0) <= 0.001
				and absf(float(window_clear.get("height", 0.0)) - 1.0) <= 0.001
				and absf(float(window_clear.get("sill", 0.0)) - 0.9) <= 0.001,
				"Window wall between posts keeps its 1.00 m clear opening and 0.90 m sill")
		await _cleanup(ctx)

	# Closing the west wall beside a stair whose body hides the floor edge.
	ctx = await _make_context()
	world = ctx["world"]
	state = ctx["state"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var stair := world.try_place("stair", Vector3(0, 5, 0), DOWN)
	_expect(bool(stair.ok) and _near(stair.transform.origin, Vector3(0, 0.44, -1.0), 0.002),
		"Stair is present on the tile before closing the wall beside it")
	var side_wall := world.try_place("wall", Vector3(-2.0, 1.8, 0.0), RIGHT)
	_expect(bool(side_wall.ok) and _near(side_wall.transform.origin, Vector3(-0.93, 0.44, 0.0), 0.002)
		and bool(side_wall.get("slot_aim", false))
		and str(side_wall.target_anchor) == "wall_w",
		"West wall can be closed beside/behind the stair via its vertical slot")
	_expect(state.piece_count() == 4, "Stair perimeter closure keeps all four pieces")
	await _cleanup(ctx)

	# Rotated frame: 90 degree floor inherits orientation and wall slot still works.
	ctx = await _make_context()
	world = ctx["world"]
	state = ctx["state"]
	var rotated_foundation := world.try_place("foundation", Vector3(0, 5, 0), DOWN, 1)
	var rotated_floor := world.try_place("floor", Vector3(0, 5, 0), DOWN)
	_expect(bool(rotated_foundation.ok) and bool(rotated_floor.ok),
		"Rotated foundation and child floor place for orientation checks")
	if bool(rotated_floor.ok):
		var floor_transform: Transform3D = rotated_floor.transform
		var floor_profile := _profile(ctx, "floor")
		var north_anchor_local := _anchor_pos(floor_profile, "wall_n")
		var anchor_world := floor_transform * north_anchor_local
		var local_outside := floor_transform * Vector3(0.0, 1.65 - 0.30, -3.0)
		var local_dir := (floor_transform.basis * Vector3(0.0, 0.0, 1.0)).normalized()
		var rotated_wall := world.try_place("wall", local_outside, local_dir)
		_expect(bool(rotated_wall.ok) and bool(rotated_wall.get("slot_aim", false))
			and _near(rotated_wall.transform.origin, anchor_world, 0.003)
			and _near(rotated_wall.transform * _anchor_pos(_profile(ctx, "wall"), "base"),
				anchor_world, 0.003),
			"Rotated floor receives a wall on its rotated north slot with inherited orientation")
		if bool(rotated_wall.ok):
			var wall_basis: Basis = rotated_wall.transform.basis
			_expect(absf(wall_basis.x.dot(floor_transform.basis.x)) >= 0.99,
				"Rotated wall width axis follows the rotated floor frame")
	_expect(state.piece_count() >= 3, "Rotated slot assembly updates state coherently")
	await _cleanup(ctx)

	# Vertical wall-to-wall stack: wall, door and window modules continue upward.
	ctx = await _make_context()
	world = ctx["world"]
	state = ctx["state"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var base_wall := world.try_place("wall", Vector3(0, 5, -0.9), DOWN)
	var stacked_door := world.try_place("door_frame", Vector3(0, 6, -0.93), DOWN)
	var stacked_window := world.try_place("window_wall", Vector3(0, 7, -0.93), DOWN)
	_expect(bool(base_wall.ok) and _near(base_wall.transform.origin, Vector3(0, 0.44, -0.93), 0.002)
		and bool(stacked_door.ok)
		and _near(stacked_door.transform.origin, Vector3(0, 2.94, -0.93), 0.002)
		and str(stacked_door.target_anchor) == "top_center"
		and bool(stacked_window.ok)
		and _near(stacked_window.transform.origin, Vector3(0, 5.44, -0.93), 0.002)
		and str(stacked_window.target_anchor) == "top_center",
		"Wall modules stack vertically (wall -> door -> window) at exact 2.50 m increments")
	_expect(state.piece_count() == 5, "Vertical wall stack keeps one piece per placement")
	await _cleanup(ctx)

	# Visual wall joint trims: order-independent, collisions untouched.
	ctx = await _make_context()
	world = ctx["world"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	world.place_for_recipe("wall", Transform3D(Basis.IDENTITY, Vector3(0, 0.44, -0.93)))
	world.place_for_recipe("wall", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-0.93, 0.44, 0)))
	var north_body := world.piece_node(3)
	var west_body := world.piece_node(4)
	_expect(north_body != null and west_body != null
		and is_zero_approx(float(north_body.get_meta("_wall_trim_minus", 0.0)))
		and is_zero_approx(float(north_body.get_meta("_wall_trim_plus", 0.0)))
		and (absf(float(west_body.get_meta("_wall_trim_minus", 0.0)) - 0.14) <= 0.001
			or absf(float(west_body.get_meta("_wall_trim_plus", 0.0)) - 0.14) <= 0.001),
		"Perpendicular wall gets visually trimmed by 0.14 m at the corner, X wall stays full")
	await _cleanup(ctx)


func _check_recipe_fps_entry_stairs_and_debug() -> void:
	var packed := load("res://labs/construction_lab/construction_recette.tscn") as PackedScene
	_expect(packed != null, "P0.1.3 recipe loads with P0.1.4 fixes")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(8)
	var player: FpsController = scene.get("_player") as FpsController
	var local_input: LocalFpsInput = scene.get("_local_input") as LocalFpsInput
	var world: ConstructionWorld = scene.get("_world") as ConstructionWorld
	_expect(player != null and local_input != null and world != null
		and absf(player.max_step_height - 0.46) <= 0.001,
		"Lab configures the shared FPS controller step height to 0.46 m for elevated decks")
	_expect(world.state.piece_count() == 48 and world.get_node_or_null("RecipeStep_1") == null,
		"Recipe cabin has 48 pieces and no cabin-specific porch step box")
	local_input.set_suspended(true)
	local_input.set_capture(false)
	await _frames(6)
	# Direct entry from terrain onto the 0.44 m ground floor without jumping.
	player.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI), Vector3(2.0, 0.0, -4.4)))
	await _frames(6)
	var entry := await _walk_axis(player, Vector3(0, 0, 1), 4.65, 300)
	_expect(player.global_position.z > 0.0 and absf(player.global_position.y - 0.44) <= 0.04
		and player.is_on_floor() and absf(player.last_jump_airtime) <= 0.001,
		"Player enters the cabin directly from ground without jumping")
	await _walk_axis(player, Vector3(-1, 0, 0), 2.0, 180)
	var up := await _walk_axis(player, Vector3(0, 0, 1), 5.15, 420)
	_expect(player.global_position.y >= 3.04 and player.is_on_floor()
		and up["max_dy"] <= 0.085 and up["max_camera_dy"] <= 0.09
		and up["snap_frames"] == 0 and up["reversals"] <= 2,
		"Stair ascent is smooth (player/camera per-frame delta under 0.09 m, no snaps/jumps)")
	_expect(absf(player.last_jump_airtime) <= 0.001 and player.last_jump_height <= 0.001,
		"Stair ascent uses the ramp/step motion, never a jump")
	await _walk_axis(player, Vector3(1, 0, 0), 2.25, 180)
	await _walk_axis(player, Vector3(-1, 0, 0), 2.25, 180)
	var down := await _walk_axis(player, Vector3(0, 0, -1), 5.15, 420)
	_expect(absf(player.global_position.y - 0.44) <= 0.04 and player.is_on_floor()
		and down["max_dy"] <= 0.085 and down["max_camera_dy"] <= 0.09
		and down["snap_frames"] == 0 and down["reversals"] <= 2,
		"Stair descent is smooth (per-frame player/camera delta under 0.09 m, no snaps)")
	# Debug overlay off by default in lab; covered in lab check below.
	scene.queue_free()
	await _frames(2)


func _check_lab_hover_debug_and_p014_scene() -> void:
	var packed := load("res://labs/construction_lab/construction_lab.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(4)
	var world: ConstructionWorld = scene.get("_world") as ConstructionWorld
	var state: ConstructionState = scene.get("_state") as ConstructionState
	var debug_overlay: ConstructionDebugOverlay = scene.get("_debug_overlay") as ConstructionDebugOverlay
	_expect(not bool(scene.get("_debug_enabled")) and debug_overlay != null
		and not debug_overlay.visible,
		"Debug anchor/pivot/collision overlay is disabled by default")
	# Visible wall for hover/dismantle consistency.
	var wall_uid := world.place_for_recipe("wall",
		Transform3D(Basis.IDENTITY, Vector3(0, 0.44, 0)))
	# Move free camera in front of the wall at eye height.
	var rig: Node3D = scene.get("_rig") as Node3D
	rig.position = Vector3(0.0, 1.6, 3.0)
	scene.set("_yaw", 0.0)
	scene.set("_pitch", 0.0)
	scene.call("_apply_look")
	await _frames(3)
	var hud := scene.get("_hud") as RichTextLabel
	var hovered_before := int(scene.get("_hovered_uid"))
	_expect(hovered_before == wall_uid and world.hovered_piece_uid() == wall_uid
		and hud.text.contains("Démontage visé : [color=#ffd27f][b]uid %d" % wall_uid),
		"Displayed dismantle target matches the highlighted aimed piece")
	scene.call("_dismantle_aimed")
	await _frames(2)
	_expect(not state.contains(wall_uid) and world.piece_node(wall_uid) == null
		and int(scene.get("_hovered_uid")) == 0,
		"Right-click dismantling removes exactly the displayed target uid")
	# Re-place a piece then release the mouse: target must disappear, not stay displayed.
	var second_uid := world.place_for_recipe("wall",
		Transform3D(Basis.IDENTITY, Vector3(0, 0.44, 0)))
	await _frames(3)
	_expect(int(scene.get("_hovered_uid")) == second_uid,
		"Newly placed wall is highlighted while the build pointer is captured")
	scene.call("_set_mouse_captured", false)
	await _frames(3)
	_expect(int(scene.get("_hovered_uid")) == 0 and world.hovered_piece_uid() == 0
		and not hud.text.contains("uid %d" % second_uid),
		"Releasing the mouse clears the highlight and displayed dismantle target")
	scene.call("_set_mouse_captured", true)
	await _frames(2)
	# Debug mode toggle: stats and detailed refusal HUD.
	scene.call("_toggle_debug")
	await _frames(2)
	var stats := debug_overlay.get_stats()
	_expect(bool(scene.get("_debug_enabled")) and debug_overlay.visible
		and int(stats.get("pieces", 0)) == state.piece_count()
		and int(stats.get("pivots", 0)) == state.piece_count()
		and int(stats.get("anchors", 0)) > 0
		and int(stats.get("collision_volumes", 0)) > 0,
		"F3 debug overlay shows pivots, anchors and logical collision volumes")
	_expect(hud.text.contains("DEBUG F3") and hud.text.contains("motif=")
		and hud.text.contains("cible uid=") and hud.text.contains("candidats="),
		"Debug HUD exposes the raw refusal reason, target anchors and candidate counts")
	scene.call("_toggle_debug")
	await _frames(2)
	_expect(not bool(scene.get("_debug_enabled")) and not debug_overlay.visible
		and not hud.text.contains("DEBUG F3"),
		"Debug mode turns off cleanly and stays out of the normal HUD")
	scene.queue_free()
	await _frames(2)

	var p014_packed := load("res://labs/construction_lab/construction_recette_p014.tscn") as PackedScene
	_expect(p014_packed != null, "New P0.1.4 audit recipe scene loads")
	if p014_packed == null:
		return
	var audit_scene := p014_packed.instantiate()
	root.add_child(audit_scene)
	await _frames(8)
	var audit_world: ConstructionWorld = audit_scene.get("_world") as ConstructionWorld
	var audit_state: ConstructionState = audit_scene.get("_state") as ConstructionState
	_expect(bool(audit_scene.get("audit_scene")) and audit_state.piece_count() == 112,
		"P0.1.4 scene prebuilds cabin (48) and five stations (64) = 112 pieces")
	var profile_counts: Dictionary = {}
	for piece: Dictionary in audit_state.pieces():
		var pid := str(piece.get("profile_id", ""))
		profile_counts[pid] = int(profile_counts.get(pid, 0)) + 1
	_expect(int(profile_counts.get("foundation", 0)) == 29
		and int(profile_counts.get("floor", 0)) == 31
		and int(profile_counts.get("wall", 0)) == 25
		and int(profile_counts.get("post", 0)) == 14
		and int(profile_counts.get("beam_2m", 0)) == 3
		and int(profile_counts.get("door_frame", 0)) == 2
		and int(profile_counts.get("window_wall", 0)) == 4
		and int(profile_counts.get("stair", 0)) == 2
		and int(profile_counts.get("floor_opening", 0)) == 2,
		"Audit scene covers foundations, frame, fills, junctions, stair station and cabin")
	var labels := audit_scene.find_children("ZoneLabel_*", "Label3D", true, false)
	_expect(labels.size() == 7, "Audit scene shows seven readable zone labels")
	var free_zone_empty := true
	for piece: Dictionary in audit_state.pieces():
		var origin: Vector3 = (piece["transform"] as Transform3D).origin
		if origin.x > -13.0 and origin.x < -3.0 and origin.z > 7.0 and origin.z < 13.0:
			free_zone_empty = false
	_expect(free_zone_empty, "Free-build zone contains no prebuilt pieces")
	var audit_player: FpsController = audit_scene.get("_player") as FpsController
	_expect(audit_player != null and str(audit_scene.get("_control_mode")) == "FPS"
		and absf(audit_player.max_step_height - 0.46) <= 0.001,
		"Audit scene starts in FPS mode on the shared controller with lab step height")
	audit_scene.queue_free()
	await _frames(2)


func _build_order_scene(steps: Array) -> Dictionary:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var state: ConstructionState = ctx["state"]
	var ok := true
	var wall_origin := Vector3.ZERO
	var beam_origin := Vector3.ZERO
	for step: Variant in steps:
		var name := str(step)
		match name:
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
				var res := world.try_place("floor", Vector3(0, 6, -1.0), DOWN)
				ok = ok and bool(res.ok)
	var signature: Array[String] = []
	for piece: Dictionary in state.pieces():
		var origin: Vector3 = (piece["transform"] as Transform3D).origin
		signature.append("%s@%.3f,%.3f,%.3f" % [
			str(piece["profile_id"]), origin.x, origin.y, origin.z])
	signature.sort()
	var wall_trim_x := 0.0
	var wall_trim_z := 0.0
	for piece: Dictionary in state.pieces():
		if str(piece["profile_id"]) == "wall":
			var body := world.piece_node(int(piece["uid"]))
			if body != null:
				wall_trim_x = float(body.get_meta("_wall_trim_minus", 0.0))
				wall_trim_z = float(body.get_meta("_wall_trim_plus", 0.0))
	await _cleanup(ctx)
	return {
		"ok": ok and state.piece_count() == 7,
		"signature": signature,
		"wall_origin": wall_origin,
		"beam_origin": beam_origin,
		"wall_visual_trim_x": wall_trim_x,
		"wall_visual_trim_z": wall_trim_z,
	}


func _same_signature(first: Array[String], second: Array[String]) -> bool:
	if first.size() != second.size():
		return false
	for index in range(first.size()):
		if first[index] != second[index]:
			return false
	return true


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


func _anchor_pos(profile: Dictionary, anchor_id: String) -> Vector3:
	var anchor := _find_anchor(profile, anchor_id)
	var raw: Variant = anchor.get("position", [])
	if raw is Array and (raw as Array).size() == 3:
		return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	return Vector3.ZERO


func _accepts_all(anchor: Dictionary, roles: Array[String]) -> bool:
	if anchor.is_empty():
		return false
	var accepts: Array = anchor.get("accepts", [])
	for role: String in roles:
		if not accepts.has(role):
			return false
	return true


func _near(a: Vector3, b: Vector3, epsilon: float = 0.01) -> bool:
	return a.distance_to(b) <= epsilon
