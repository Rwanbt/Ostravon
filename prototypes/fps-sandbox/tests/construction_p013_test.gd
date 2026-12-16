extends SceneTree

## P0.1.3 checks: gap-free modular junctions (half-walls, 1 m beams, centre
## posts, opening alignment), revised stair and floor opening, existing FPS
## controller integration/collisions, walkable recipe cabin, radial labels and
## targeting readability. Human observations stay separate from these checks.

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const State = preload("res://systems/construction/construction_state.gd")
const Placement = preload("res://systems/construction/construction_placement.gd")
const Factory = preload("res://systems/construction/construction_piece_factory.gd")
const Layers = preload("res://systems/construction/construction_layers.gd")
const World = preload("res://labs/construction_lab/construction_world.gd")
const Radial = preload("res://ui/construction/construction_radial.gd")
const Palette = preload("res://ui/inventory/inventory_theme.gd")

const PROFILES_PATH := "res://systems/construction/construction_profiles.json"
const DOWN := Vector3.DOWN
const WALL_LIKE_ACCEPTS: Array[String] = ["wall", "half_wall", "door_frame", "window_wall"]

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
	create_timer(120.0).timeout.connect(func(): quit(1))
	_check_profiles_and_kit()
	await _check_modular_junctions()
	await _check_recipe_and_fps_walk()
	await _check_lab_control_modes_and_ergonomics()
	print("Construction P0.1.3: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_profiles_and_kit() -> void:
	var catalog := Catalog.new()
	_expect(catalog.load_file(PROFILES_PATH) == OK, "P0.1.3 profiles load")
	_expect(catalog.size() == 13, "Thirteen construction profiles load")
	var prefix := ["foundation", "floor", "small_floor", "wall", "half_wall",
		"post", "beam_1m", "beam_2m", "workbench"]
	_expect(catalog.ids().slice(0, 9) == prefix, "P0.1.1 shortcut order is preserved")
	_expect(catalog.ids().slice(9) == ["door_frame", "window_wall", "stair", "floor_opening"],
		"P0.1.2 pieces and the P0.1.3 floor opening follow the legacy prefix")
	var floor := catalog.profile("floor")
	for anchor_id: String in ["support_half_n_w", "support_half_n_e", "support_half_s_w",
			"support_half_s_e", "support_half_e_n", "support_half_e_s",
			"support_half_w_n", "support_half_w_s", "support_beam_half_n_w",
			"support_beam_half_n_e", "support_beam_half_s_w", "support_beam_half_s_e",
			"support_beam_half_e_n", "support_beam_half_e_s", "support_beam_half_w_n",
			"support_beam_half_w_s", "support_post_center"]:
		_expect(not _find_anchor(floor, anchor_id).is_empty(),
			"Floor exposes the aligned support anchor %s" % anchor_id)
	var stair := catalog.profile("stair")
	var stair_size := Factory.profile_size(stair)
	_expect(_near(stair_size, Vector3(2.0, 2.64, 4.0), 0.001)
		and not bool(stair["ground_allowed"]) and int(stair["collision_boxes"].size()) == 12,
		"Revised stair is a supported 2 m x 2.64 m x 4 m module with 12 steps")
	var rise := 2.64 / 12.0
	var tread := 4.0 / 12.0
	var slope_degrees := rad_to_deg(atan2(2.64, 4.0))
	_expect(rise <= 0.26 and tread >= 0.30 and slope_degrees <= 35.0
		and is_equal_approx(float(stair["collision_boxes"][0]["size"][0]), 1.6),
		"Stair geometry improves rise (0.22 m), tread (0.333 m), width (1.60 m) and slope (33.4 deg)")
	var steps_ok := true
	for index in range(12):
		var box: Dictionary = stair["collision_boxes"][index]
		var expected_height := float(index + 1) * rise
		var expected_z := -2.0 + (float(index) + 0.5) * tread
		steps_ok = steps_ok and absf(float(box["size"][1]) - expected_height) <= 0.001 \
			and absf(float(box["center"][1]) - expected_height * 0.5) <= 0.001 \
			and absf(float(box["center"][2]) - expected_z) <= 0.001 \
			and absf(float(box["size"][2]) - tread) <= 0.001
	_expect(steps_ok, "Every stair step follows the 12-riser, 4 m-run modular contract")
	var opening := catalog.profile("floor_opening")
	_expect(str(opening["role"]) == "floor_opening" and str(opening["category"]) == "floors"
		and _near(Factory.profile_size(opening), Vector3(2.0, 0.14, 4.0), 0.001),
		"Floor opening is a 2 m x 4 m floor-category module matching the stair footprint")
	_expect(_clear_of_colliders(opening, Vector3(0.0, 0.07, 0.0))
		and _inside_a_collider(opening, Vector3(-0.975, 0.07, 0.0))
		and _inside_a_collider(opening, Vector3(0.975, 0.07, 0.0))
		and Factory.collision_boxes(opening).size() == 2,
		"Floor opening keeps a clear 1.90 m x 4 m hole framed by two side trims")
	for pid: String in ["wall", "half_wall", "door_frame", "window_wall"]:
		var base_anchor := _find_anchor(catalog.profile(pid), "base")
		_expect(_accepts_all(base_anchor, ["floor_opening"]),
			"%s can continue on a floor-opening edge trim" % pid)
	for aid: String in ["wall_w_n", "wall_w_s", "wall_e_n", "wall_e_s"]:
		var anchor := _find_anchor(opening, aid)
		_expect(_accepts_all(anchor, WALL_LIKE_ACCEPTS) and anchor.has("span"),
			"Floor opening exposes wall-like continuation anchor %s" % aid)
	for aid: String in ["side_px_n", "side_px_s", "side_nx_n", "side_nx_s"]:
		_expect(_accepts_all(_find_anchor(opening, aid), ["floor", "small_floor"]),
			"Floor opening exposes adjacent-floor alignment anchor %s" % aid)
	var stair_visual := Factory.build_visual(stair)
	var stair_meshes := _mesh_instances(stair_visual)
	_expect(stair_meshes.size() == 12, "Stair visual kit still builds its 12 visible steps")
	var stair_textured := not stair_meshes.is_empty() and stair_meshes[0].material_override != null \
		and (stair_meshes[0].material_override as StandardMaterial3D).albedo_texture != null
	stair_visual.free()
	_expect(stair_textured, "Stair procedural step boxes reuse the existing wood texture")
	var opening_visual := Factory.build_visual(opening)
	var opening_meshes := _mesh_instances(opening_visual)
	_expect(opening_meshes.size() == 2, "Floor opening visual kit builds two edge trims")
	opening_visual.free()
	_expect(Factory.HIGHLIGHT_COLOR.a >= 0.5, "Dismantle highlight remains strong and readable")


func _check_modular_junctions() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var half_wall := world.try_place("half_wall", Vector3(-0.6, 5, -0.9), DOWN)
	_expect(bool(half_wall.get("ok", false))
		and _near(half_wall["transform"].origin, Vector3(-0.5, 0.44, -0.93))
		and str(half_wall.get("target_anchor", "")) == "wall_n_a",
		"Half-wall still snaps on the aimed half-edge of a floor")
	var upper_on_half := world.try_place("floor", Vector3(-0.5, 7, -0.93), DOWN)
	_expect(bool(upper_on_half.get("ok", false))
		and _near(upper_on_half["transform"].origin, Vector3(0, 2.94, 0), 0.002)
		and str(upper_on_half.get("target_anchor", "")) == "top_center"
		and str(upper_on_half.get("piece_anchor", "")) == "support_half_n_w",
		"Upper floor on a north half-wall stays aligned on the floor grid without 0.5 m gap")
	if bool(half_wall.get("ok", false)) and bool(upper_on_half.get("ok", false)):
		var half_transform: Transform3D = half_wall["transform"]
		var upper_transform: Transform3D = upper_on_half["transform"]
		var wall_outer_z := (half_transform * Vector3(0, 0, -0.07)).z
		var floor_outer_z := (upper_transform * Vector3(0, 0, -1.0)).z
		_expect(absf(wall_outer_z - floor_outer_z) <= 0.001,
			"Half-wall exterior face and upper floor edge are flush (zero seam gap)")
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var half_east := world.try_place("half_wall", Vector3(0.9, 5, 0.5), DOWN)
	var upper_on_east := world.try_place("floor", Vector3(0.93, 7, 0.5), DOWN)
	_expect(bool(half_east.get("ok", false)) and bool(upper_on_east.get("ok", false))
		and _near(upper_on_east["transform"].origin, Vector3(0, 2.94, 0), 0.002)
		and str(upper_on_east.get("piece_anchor", "")) == "support_half_e_s",
		"Upper floor on an east half-wall also stays grid-aligned")
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
	world.try_place("post", Vector3(0.01, 5, -0.99), DOWN)
	var short_beam := world.try_place("beam_1m", Vector3(-0.5, 2.83, -1.0), Vector3.RIGHT)
	_expect(bool(short_beam.get("ok", false))
		and _near(short_beam["transform"].origin, Vector3(-0.5, 2.72, -1.0), 0.002),
		"A 1 m beam still spans two 1 m-adjacent posts")
	var upper_on_beam := world.try_place("floor", Vector3(-0.5, 7, -1.0), DOWN)
	_expect(bool(upper_on_beam.get("ok", false))
		and _near(upper_on_beam["transform"].origin, Vector3(0, 2.94, 0), 0.002)
		and str(upper_on_beam.get("piece_anchor", "")) == "support_beam_half_n_w",
		"Upper floor on a 1 m beam aligns on the tile grid instead of shifting 0.5 m")
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	world.try_place("floor", Vector3(0, 5, 0), DOWN)
	var center_post := world.try_place("post", Vector3(0, 5, 0), DOWN)
	_expect(bool(center_post.get("ok", false))
		and _near(center_post["transform"].origin, Vector3(0, 0.44, 0), 0.002),
		"Post still snaps on the floor centre intersection")
	var upper_on_post := world.try_place("floor", Vector3(0, 7, 0), DOWN)
	_expect(bool(upper_on_post.get("ok", false))
		and _near(upper_on_post["transform"].origin, Vector3(0, 2.94, 0), 0.002)
		and str(upper_on_post.get("piece_anchor", "")) == "support_post_center",
		"Upper floor on a centre post stays centred instead of shifting a full corner")
	await _cleanup(ctx)

	ctx = await _make_context()
	world = ctx["world"]
	# Lightweight floors reproduce the two rows under stair/opening and the
	# adjacent upper tile needed to aim the opening side anchor.
	world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(0, 0.3, 2)))
	world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(0, 0.3, 4)))
	world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(2, 0.3, 2)))
	world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(2, 0.3, 4)))
	world.place_for_recipe("floor", Transform3D(Basis.IDENTITY, Vector3(2, 2.94, 4)))
	var stair := world.try_place("stair", Vector3(0, 5, 4), DOWN)
	_expect(bool(stair.get("ok", false))
		and _near(stair["transform"].origin, Vector3(0, 0.44, 3), 0.002)
		and str(stair.get("target_anchor", "")) == "top_center"
		and str(stair.get("piece_anchor", "")) == "base",
		"Stair snaps on the aimed floor centre with its 2 x 4 m footprint on two floor modules")
	var opening := world.try_place("floor_opening", Vector3(0.5, 3.01, 4), Vector3.RIGHT)
	_expect(bool(opening.get("ok", false))
		and _near(opening["transform"].origin, Vector3(0, 2.94, 3), 0.002)
		and str(opening.get("target_anchor", "")) == "side_nx"
		and str(opening.get("piece_anchor", "")) == "side_px_s",
		"Floor opening placed from an adjacent upper floor aligns over the existing stair")
	var upper_edge_wall := world.try_place("wall", Vector3(-0.975, 6, 2), DOWN)
	_expect(bool(upper_edge_wall.get("ok", false))
		and _near(upper_edge_wall["transform"].origin, Vector3(-0.93, 3.08, 2), 0.002)
		and str(upper_edge_wall.get("target_anchor", "")) == "wall_w_n"
		and str(upper_edge_wall.get("piece_anchor", "")) == "base",
		"Second-level wall continues on a floor-opening edge trim with a flush outer face")
	if bool(upper_edge_wall.get("ok", false)) and bool(opening.get("ok", false)):
		var wall_transform: Transform3D = upper_edge_wall["transform"]
		var opening_transform: Transform3D = opening["transform"]
		var wall_outer_x := (wall_transform * Vector3(0, 0, 0.07)).x
		var opening_outer_x := (opening_transform * Vector3(-1.0, 0, 0)).x
		_expect(absf(wall_outer_x - opening_outer_x) <= 0.002,
			"Opening-trim upper wall exterior face is flush with the opening boundary")
	await _cleanup(ctx)


func _check_recipe_and_fps_walk() -> void:
	var packed := load("res://labs/construction_lab/construction_recette.tscn") as PackedScene
	_expect(packed != null, "Two-level recipe scene loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(8)
	var world: ConstructionWorld = scene.get("_world") as ConstructionWorld
	var state: ConstructionState = scene.get("_state") as ConstructionState
	var player: FpsController = scene.get("_player") as FpsController
	var local_input: LocalFpsInput = scene.get("_local_input") as LocalFpsInput
	_expect(world != null and state != null and player != null and local_input != null,
		"Recipe scene wires the existing FPS player and construction world")
	if player == null or local_input == null or world == null or state == null:
		scene.queue_free()
		await _frames(1)
		return
	var profile_counts: Dictionary = {}
	for piece: Dictionary in state.pieces():
		var pid := str(piece.get("profile_id", ""))
		profile_counts[pid] = int(profile_counts.get(pid, 0)) + 1
	_expect(state.piece_count() == 48 and world.piece_node_count() == 48,
		"Recipe scene prebuilds 48 cabin pieces in state and scene")
	_expect(int(profile_counts.get("foundation", 0)) == 8
		and int(profile_counts.get("floor", 0)) == 14
		and int(profile_counts.get("wall", 0)) == 20
		and int(profile_counts.get("door_frame", 0)) == 1
		and int(profile_counts.get("window_wall", 0)) == 3
		and int(profile_counts.get("stair", 0)) == 1
		and int(profile_counts.get("floor_opening", 0)) == 1,
		"Recipe contains a two-level cabin with door, windows, stair and floor opening")
	_expect(str(scene.get("_control_mode")) == "FPS" and player.first_person_camera.current
		and player.collision_layer == Layers.PLAYER
		and player.collision_mask == (Layers.WORLD | Layers.CONSTRUCTIONS),
		"Recipe starts in FPS mode with player layer 8 and world/construction mask 17")
	var stair_uid := 0
	for piece: Dictionary in state.pieces():
		if str(piece.get("profile_id", "")) == "stair":
			stair_uid = int(piece["uid"])
			break
	var headroom_ok := stair_uid > 0
	for z: float in [1.5, 2.5, 3.5, 4.5]:
		var hit := world.raycast(Vector3(0, 10, z), DOWN, 20.0)
		var collider := hit.get("collider") as Node
		headroom_ok = headroom_ok and bool(hit.get("valid", false)) \
			and collider != null and int(collider.get_meta("piece_uid", 0)) == stair_uid
	_expect(headroom_ok, "Stair line remains open overhead through the floor opening")
	# Stop LocalFpsInput polling so the test drives the existing controller
	# directly, without creating a second controller or simulating jump input.
	local_input.set_suspended(true)
	local_input.set_capture(false)
	await _frames(6)
	_expect(player.is_on_floor() and absf(player.global_position.y) <= 0.02,
		"Player lands on the exterior ground before entering the cabin")
	# Solid wall collision: approach the north wall at x = 0.5, away from the door.
	var wall_spawn := Transform3D(Basis.IDENTITY, Vector3(0.5, 0.0, -3.0))
	player.set_spawn_transform(wall_spawn)
	await _frames(6)
	await _walk_axis(player, Vector3(0, 0, 1), 2.0, 120)
	var blocked_z := player.global_position.z
	_expect(blocked_z < -1.2 and blocked_z > -1.7 and absf(player.global_position.y) <= 0.05,
		"Existing FPS capsule is blocked by the construction wall instead of crossing it")
	# Reset to the recipe spawn and walk through the porch/door, up and down stairs.
	var recipe_spawn := Transform3D(Basis(Vector3.UP, PI), Vector3(2.0, 0.0, -3.8))
	player.set_spawn_transform(recipe_spawn)
	await _frames(6)
	await _walk_axis(player, Vector3(0, 0, 1), 4.25, 240)
	_expect(player.global_position.z > -0.2 and absf(player.global_position.y - 0.44) <= 0.04
		and player.is_on_floor(),
		"Walking forward passes the porch and door opening onto the ground floor")
	await _walk_axis(player, Vector3(-1, 0, 0), 2.0, 180)
	_expect(absf(player.global_position.x) <= 0.15 and absf(player.global_position.y - 0.44) <= 0.04,
		"Player reaches the stair foot on the ground floor without jumping")
	await _walk_axis(player, Vector3(0, 0, 1), 5.15, 360)
	_expect(player.global_position.y >= 3.04 and player.global_position.z >= 5.2
		and player.is_on_floor(),
		"Player climbs all 12 stair risers to the upper floor without jumping")
	var upper_y := player.global_position.y
	_expect(absf(player.last_jump_airtime) <= 0.001 and player.last_jump_height <= 0.001,
		"Stair ascent used the controller step-up, not a jump")
	await _walk_axis(player, Vector3(1, 0, 0), 2.25, 180)
	_expect(player.global_position.x >= 2.0 and absf(player.global_position.y - upper_y) <= 0.03
		and player.is_on_floor(),
		"Player crosses the loft floor above the ground floor")
	await _walk_axis(player, Vector3(-1, 0, 0), 2.25, 180)
	_expect(absf(player.global_position.x) <= 0.15
		and absf(player.global_position.y - upper_y) <= 0.03,
		"Player returns to the stair landing on the upper floor")
	await _walk_axis(player, Vector3(0, 0, -1), 5.15, 360)
	_expect(absf(player.global_position.y - 0.44) <= 0.04 and player.global_position.z <= 0.9
		and player.is_on_floor(),
		"Player descends all 12 stair risers back to the ground floor without falling through")
	scene.queue_free()
	await _frames(2)


func _check_lab_control_modes_and_ergonomics() -> void:
	var catalog := Catalog.new()
	catalog.load_file(PROFILES_PATH)
	var radial := Radial.new()
	root.add_child(radial)
	_expect(radial.configure(catalog) == OK, "Construction radial configures with 13 profiles")
	await _frames(1)
	var labels := radial.segment_labels()
	_expect(labels.size() == 7, "Radial shows one short category label per wedge")
	var labels_ok := labels.size() == 7
	var expected_labels := ["Fondations", "Structure", "Murs", "Ouvertures", "Planchers", "Accès", "Mobilier"]
	for index in range(mini(labels.size(), expected_labels.size())):
		labels_ok = labels_ok and labels[index].text == expected_labels[index]
	_expect(labels_ok, "Radial category labels stay concise and match the seven categories")
	radial.open_menu("wall")
	_expect(radial.is_open() and radial.selected_category_id() == "walls"
		and labels.size() == 7 and labels[2].text == "Murs"
		and labels[2].get_theme_color("font_color") == Palette.ACCENT
		and labels[0].get_theme_color("font_color") != Palette.ACCENT,
		"Opening the radial highlights its active category label")
	radial.select_category("floors")
	_expect(radial.selected_profile_id() == "floor"
		and labels[4].get_theme_color("font_color") == Palette.ACCENT,
		"Switching to floors moves the radial highlight to the floors label")
	radial.cycle_entry(2)
	_expect(radial.selected_profile_id() == "floor_opening",
		"Cycling floors reaches the new floor opening preview")
	radial.cancel_menu()
	radial.queue_free()
	await _frames(1)

	var packed := load("res://labs/construction_lab/construction_lab.tscn") as PackedScene
	_expect(packed != null, "Construction Lab scene loads with the FPS controller")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(4)
	var controllers := scene.find_children("*", "FpsController", true, false)
	_expect(controllers.size() == 1, "Construction Lab embeds exactly one existing FpsController")
	var player: FpsController = scene.get("_player") as FpsController
	var local_input: LocalFpsInput = scene.get("_local_input") as LocalFpsInput
	_expect(player != null and controllers.size() == 1 and controllers[0] == player
		and player.collision_layer == Layers.PLAYER
		and player.collision_mask == (Layers.WORLD | Layers.CONSTRUCTIONS)
		and local_input != null,
		"Lab reuses the shared player scene with layer 8 and mask 17")
	var weapon := player.get_node_or_null("GunplayWeapon") as GunplayWeapon
	_expect(weapon != null and not weapon.firearms_enabled and not weapon.is_physics_processing(),
		"Lab disables the shared weapon runtime without replacing the controller")
	_expect(str(scene.get("_control_mode")) == "FREE_CAMERA"
		and (scene.get("_camera") as Camera3D).current,
		"Build lab starts in the preserved free-camera construction mode")
	scene.call("_toggle_control_mode")
	await _frames(2)
	_expect(str(scene.get("_control_mode")) == "FPS" and player.is_physics_processing()
		and player.first_person_camera.current and local_input.is_captured(),
		"V switches to the existing FPS controller and its first-person camera")
	scene.call("_toggle_radial")
	_expect(bool(radial_is_open(scene)) and bool(local_input.get("_suspended")),
		"Radial B suspends FPS look/movement while open")
	var lab_radial: ConstructionRadial = scene.get("_radial") as ConstructionRadial
	lab_radial.select_profile("floor_opening")
	lab_radial.confirm_current()
	await _frames(2)
	_expect(not lab_radial.is_open() and not bool(local_input.get("_suspended"))
		and str(scene.call("_current_profile_id")) == "floor_opening",
		"Confirming floor opening closes the radial and restores FPS input")
	scene.call("_toggle_control_mode")
	await _frames(2)
	_expect(str(scene.get("_control_mode")) == "FREE_CAMERA"
		and not player.is_physics_processing()
		and (scene.get("_camera") as Camera3D).current,
		"V returns to free-camera construction without creating another controller")
	var bars: Array = scene.get("_reticle_bars")
	scene.set("_hovered_uid", 0)
	scene.call("_refresh_reticle_color", true)
	var valid_color: Color = (bars[0] as ColorRect).color if not bars.is_empty() else Color.BLACK
	scene.call("_refresh_reticle_color", false)
	var invalid_color: Color = (bars[0] as ColorRect).color if not bars.is_empty() else Color.BLACK
	scene.set("_hovered_uid", 7)
	scene.call("_refresh_reticle_color", true)
	var hover_color: Color = (bars[0] as ColorRect).color if not bars.is_empty() else Color.BLACK
	_expect(valid_color.g > valid_color.r and invalid_color.r > invalid_color.g
		and hover_color.r > hover_color.g and hover_color.g > hover_color.b,
		"Reticle shifts green valid, red invalid and amber for a dismantle target")
	scene.set("_hovered_uid", 0)
	_expect(scene.call("_placement_options") is Dictionary
		and str(scene.get("_mode")) == Placement.MODE_SMART,
		"Targeting feedback keeps the three-mode placement solver intact")
	scene.queue_free()
	await _frames(2)


func radial_is_open(scene: Node) -> bool:
	var radial := scene.get("_radial") as ConstructionRadial
	return radial != null and radial.is_open()


func _walk_axis(player: FpsController, direction: Vector3, distance: float, max_frames: int) -> void:
	var dir := direction.normalized()
	player.global_rotation.y = atan2(-dir.x, -dir.z)
	var start := player.global_position
	var frames := 0
	while frames < max_frames:
		player.set_move_intent(Vector2(0, -1), false, false)
		await physics_frame
		frames += 1
		if (player.global_position - start).dot(dir) >= distance:
			break
	player.set_move_intent(Vector2.ZERO, false, false)
	player.velocity.x = 0.0
	player.velocity.z = 0.0
	for index in 10:
		await physics_frame


func _build_two_by_two_platform(world: ConstructionWorld) -> bool:
	var first := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	var east := world.try_place("foundation", Vector3(4, 0.15, 0), Vector3.LEFT)
	var south := world.try_place("foundation", Vector3(0, 0.15, 4), Vector3.FORWARD)
	var south_east := world.try_place("foundation", Vector3(2, 0.15, 4), Vector3.FORWARD)
	var ok := bool(first.get("ok", false)) and bool(east.get("ok", false)) \
		and bool(south.get("ok", false)) and bool(south_east.get("ok", false))
	for tile: Vector2 in [Vector2(0, 0), Vector2(2, 0), Vector2(0, 2), Vector2(2, 2)]:
		var solution := world.try_place("floor", Vector3(tile.x, 5, tile.y), DOWN)
		ok = ok and bool(solution.get("ok", false))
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


func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		result.append_array(_mesh_instances(child))
	return result


func _near(a: Vector3, b: Vector3, epsilon: float = 0.01) -> bool:
	return a.distance_to(b) <= epsilon
