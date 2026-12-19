extends "res://tests/expedition_test_support.gd"

## Jalon A — FPS autonomous proof path (fresh session from the real menu).
## Vallon -> Scierie: break a bush, gather, craft an axe, fell and buck two
## pines, repair the broken short access with own production, climb, take the
## shared reserve, walk back across bridge 1, place and use a workbench at a
## Vallon camp footprint, then return to the steps to confirm state and stock.
## No teleport, no item injection: every move, aim, pickup, craft, chop and
## interaction is a real keyboard/mouse event on gathered world stock.

const SUITE := "Expedition FPS path"
const WOOD := "lab_wood"
const STONE := "lab_stone"
const BRANCH := "primitive_branch"
const FIBER := "primitive_fiber"
const ROPE := "primitive_rope"
const AXE := "primitive_axe"
const BENCH := "primitive_bench"
const HAMMER := "primitive_hammer"
const TARGET_BRANCHES := 3
const TARGET_FIBERS := 12
const TARGET_STONES := 7
const BRIDGE1_APPROACH_S := 174.0
const BRIDGE1_PASSED_S := 245.0
const BRIDGE_Z := 477.0
const BRIDGE_DECK_Y := 55.0
const CAMP_ID := "camp_est"
const CAMP_PLACE_RADIUS := 4.6

var _spawn := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void:
		push_error("Expedition FPS path test timed out")
		quit(1))
	if not await _open_valley_from_menu():
		_finish(SUITE)
		return
	_check(await _ensure_view(false), "The proof starts in first-person view")
	_check(_player.active_aim_camera() == _player.first_person_camera,
		"Active camera is the first-person camera")
	_spawn = _vec3((_manifest.get("spawn", {}) as Dictionary).get("position", []))
	_check(_player.global_position.distance_to(_spawn) < 1.5,
		"The player starts on foot at the Vallon spawn")
	_check(_bag.weight_grams() == 0 and _equipment.active_tool().is_empty()
		and _count(WOOD) == 0 and _count(STONE) == 0,
		"The session starts empty-handed with zero equipment and zero stock")
	_check(_merchant.economy().player_credits() == 0, "The session starts with zero credits")

	_mark("start_vallon")
	await _gather_opening_stock()
	_mark("stock_gathered")
	await _craft_axe_and_ropes()
	_mark("axe_crafted")
	await _fell_two_pines_on_foot()
	_mark("pines_felled")
	await _walk_vallon_to_scierie()
	_mark("arrived_scierie")
	await _repair_climb_and_take_reserve()
	_mark("repaired_and_reserve_taken")
	await _return_to_vallon_place_and_use_bench()
	_mark("bench_used")
	await _return_to_steps_and_confirm()
	_mark("steps_confirmed")
	_finish(SUITE)


# --- Vallon: bush, gathering, axe ----------------------------------------------

func _gather_opening_stock() -> void:
	var bushes: Array = _survival.call("bushes")
	var bush_index := _nearest_bush_index(bushes)
	_check(bush_index >= 0, "A woody bush grows near the Vallon start")
	if bush_index >= 0:
		var drops_before := _world_drop_count(BRANCH)
		await _punch_bush(bush_index, 4)
		for frame in range(900):
			if _world_drop_count(BRANCH) >= drops_before + 3:
				break
			await physics_frame
		_check(_world_drop_count(BRANCH) >= drops_before + 3,
			"Four real bare-hand punches break the bush into three falling branches")
		var state: int = int((bushes[bush_index] as Node).call("state_id"))
		_check(state >= 2, "The punched bush reaches its exhausted visual state")
		var walked_branch := await _collect_drop_item(BRANCH, 1)
		_check(walked_branch and _player.global_position.distance_to(_spawn) > 3.0,
			"A fallen branch is picked up on foot with E")
		_check(await _collect_drop_item(BRANCH, TARGET_BRANCHES),
			"Three branches are held for the axe and the hammer")
	_check(await _collect_fiber(TARGET_FIBERS), "Twelve fibers are gathered with real E presses")
	_check(await _collect_drop_item(STONE, TARGET_STONES),
		"Seven stones are picked up on foot with E")
	_check(_count(BRANCH) == TARGET_BRANCHES and _count(FIBER) == TARGET_FIBERS
		and _count(STONE) == TARGET_STONES, "Gathered stock matches the real world pickups")


func _nearest_bush_index(bushes: Array) -> int:
	var best := -1
	var best_distance := INF
	for index in range(bushes.size()):
		var bush := bushes[index] as Node3D
		if bush == null or bool(bush.call("is_exhausted")):
			continue
		var distance := bush.global_position.distance_to(_player.global_position)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


func _craft_axe_and_ropes() -> void:
	_check(await _open_crafting_panel(), "K opens hand crafting at Vallon")
	_check(await _craft_in_panel(ROPE, 4, ROPE), "Four ropes are crafted from twelve fibers")
	_check(await _craft_in_panel(AXE, 1, AXE), "The primitive axe is crafted from branches, stone and rope")
	_check(await _close_crafting_panel(), "K closes crafting and restores controls")
	_check(_count(ROPE) == 3 and _count(AXE) == 1 and _count(FIBER) == 0
		and _count(BRANCH) == 1 and _count(STONE) == 6,
		"Axe and ropes consume exactly their gathered ingredients")
	_check(await _equip_tool(4, KEY_AXE_SLOT, AXE), "The crafted axe equips through shortcut key 5")


# --- Felling own production -----------------------------------------------------

func _fell_two_pines_on_foot() -> void:
	var felled := 0
	var attempts := 0
	while _count(WOOD) < 2 and attempts < 5:
		attempts += 1
		var tree := _nearest_unharvested_timber(140.0)
		if tree == null:
			break
		var before := _count(WOOD)
		print("EXPEDITION_FPS felling tree=", tree.name, " stock_id=", tree.stock_instance_id,
			" at ", tree.global_position)
		var ok := await _fell_tree_on_foot(tree)
		if ok and _count(WOOD) > before:
			felled += 1
			_check(true, "Pine %s (stock %d) is felled, bucked and its log recovered on foot" % [
				tree.name, tree.stock_instance_id])
		else:
			print("EXPEDITION_FPS felling attempt failed tree=", tree.name)
	_check(_count(WOOD) == 2,
		"Own production yields exactly 2 wood from two felled pines (no injection)")
	_check(felled >= 2, "Both wood units come from real axe work")


# --- Vallon -> Scierie on foot ---------------------------------------------------

func _walk_vallon_to_scierie() -> void:
	_check(await _walk_route("vallon_scierie", "Vallon to bridge 1", 0.0, BRIDGE1_APPROACH_S),
		"The player walks from Vallon to the first bridge approach")
	_check(await _walk_route("vallon_scierie", "bridge 1 crossing", BRIDGE1_APPROACH_S,
		BRIDGE1_PASSED_S), "The player walks across the 60 m bridge 1 on foot")
	var pos := _player.global_position
	_check(pos.x < -404.0 and absf(pos.z - BRIDGE_Z) < 1.5
		and pos.y > BRIDGE_DECK_Y - 0.8 and pos.y < BRIDGE_DECK_Y + 1.2,
		"After bridge 1 the player stands on the Scierie side at deck height")
	_check(await _walk_route("vallon_scierie", "bridge 1 to Scierie", BRIDGE1_PASSED_S, -1.0),
		"The player finishes the road to the Scierie site")
	_check(await _walk_waypoints([_ground_point_xz(-550.0, 304.0), _ground_point_xz(-552.0, 310.0),
		_stairs_front_stand()], "Scierie stairs approach", 0.8),
		"The player reaches the broken short access on foot")


func _stairs_front_stand() -> Vector3:
	var front := _structure_local_to_world(_steps, Vector3(-3.25, 0.0, 11.1))
	return _ground_point_xz(front.x, front.z)


func _stairs_aim_target() -> Vector3:
	return _structure_local_to_world(_steps, Vector3(-3.25, -0.72, 9.3))


func _platform_target(local_z := 5.0) -> Vector3:
	return _structure_local_to_world(_steps, Vector3(-3.25, 0.0, local_z))


func _depot_stand() -> Vector3:
	var depot_pos := _depot.global_position
	return Vector3(depot_pos.x + 0.9, depot_pos.y + 0.05, depot_pos.z + 1.15)


# --- Scierie: repair with own wood, climb, reserve -------------------------------

func _repair_climb_and_take_reserve() -> void:
	await _aim_at_world_point(_stairs_aim_target())
	await _settle_frames(3)
	var prompt := _prompt_text()
	_check(prompt.contains("Marches cassées") and prompt.contains("Bois ×2"),
		"The broken steps prompt announces the destination and the exact 2-wood cost")
	_check(_steps.owns_collider(_world.tool_hit(2.5).get("collider")),
		"First-person aim reaches the broken flight from the yard")
	_check(not _steps.is_repaired(), "The short access is still broken before paying")
	_mark("repair_prompt")
	await _key(KEY_E)
	_check(_steps.is_repaired(), "E repairs the short access without any tool")
	_mark("repair_done")
	_check(_count(WOOD) == 0 and _depot.stock_quantity() == 8 and _visible_plank_count() == 8,
		"Repair spends own 2 wood once and leaves the 8-plank reserve untouched")
	await _key(KEY_E)
	_check(_count(WOOD) == 0 and _steps.is_repaired(), "A repeated E press never charges wood again")
	# Climb the repaired flight on foot.
	_check(await _walk_to(_platform_target(5.0), 0.55, 700),
		"The repaired flight is climbed on foot to the loading dock")
	var floor_top := float((_manifest.get("scierie", {}) as Dictionary).get("floor_top", 66.2))
	_check(_player.global_position.y > floor_top - 0.25,
		"Player stands on the dock at floor height (y %.2f)" % _player.global_position.y)
	# Walk to the shared reserve and take it with a real E press.
	await _walk_to(_depot_stand(), 0.4, 700)
	await _aim_at_world_point(_depot.global_position + Vector3(0.0, 0.38, 0.0))
	await _settle_frames(3)
	_check(_prompt_text().contains("Stock de planches — 8/8 bois"),
		"The plank pile shows its 8 visible planks and the take prompt")
	_mark("reserve_prompt")
	await _key(KEY_E)
	_check(_count(WOOD) == 8 and _depot.stock_quantity() == 0 and _visible_plank_count() == 0,
		"One E press transfers all 8 planks and hides the pile")
	_mark("reserve_taken")
	await _key(KEY_E)
	_check(_count(WOOD) == 8 and _depot.stock_quantity() == 0,
		"A second press on the empty pile transfers nothing")


# --- Return to Vallon, bench at camp, hammer -------------------------------------

func _return_to_vallon_place_and_use_bench() -> void:
	# Walk down the repaired flight to the yard and back to the Scierie site.
	_check(await _walk_to(_platform_target(5.2), 0.45, 500), "The player walks to the stair head")
	_check(await _walk_to(_stairs_front_stand(), 0.6, 700),
		"The repaired flight is descended on foot back to the yard")
	_check(await _walk_waypoints([_ground_point_xz(-552.0, 310.0), _ground_point_xz(-550.0, 304.0)],
		"Scierie yard exit", 0.9), "The player leaves the dock area to the yard")
	_check(await _walk_route("vallon_scierie", "Scierie to bridge 1", BRIDGE1_APPROACH_S, -1.0, true),
		"The player walks back to bridge 1")
	var pos := _player.global_position
	_check(pos.x > -346.0 and absf(pos.z - BRIDGE_Z) < 1.5
		and pos.y > BRIDGE_DECK_Y - 0.8 and pos.y < BRIDGE_DECK_Y + 1.2,
		"Bridge 1 is crossed in the return direction to the Vallon side")
	_check(await _walk_route("vallon_scierie", "bridge 1 to Vallon", 0.0, BRIDGE1_APPROACH_S, true),
		"The player walks the road back to Vallon")
	var camp := _camp_center(CAMP_ID)
	_check(await _walk_waypoints([_ground_point_xz(-174.0, 534.0), _ground_point_xz(camp.x, camp.z)],
		"Vallon camp footprint", 0.8), "The player reaches the off-axis Vallon camp footprint on foot")
	_check(_count(WOOD) == 8 and _count(STONE) == 6 and _count(ROPE) == 3 and _count(BRANCH) == 1,
		"Carried stock after the round trip is intact")
	# Craft the workbench in the hand panel.
	_check(await _open_crafting_panel(), "K opens hand crafting back at Vallon")
	_check(await _craft_in_panel(BENCH, 1, BENCH), "The workbench is crafted from the recovered stock")
	_check(await _close_crafting_panel(), "K closes crafting before placing")
	_check(_count(BENCH) == 1 and _count(WOOD) == 2 and _count(STONE) == 2 and _count(ROPE) == 1,
		"Workbench crafting consumes 6 wood, 4 stones and 2 ropes exactly")
	# Place it inside the camp footprint with real B / Enter / left click inputs.
	_mark("camp_bench_craft")
	_check(await _place_piece_through_inputs("workbench", camp, CAMP_PLACE_RADIUS),
		"The workbench is placed with real B, Enter and left click on the camp footprint")
	var bench := _placed_piece_of("workbench")
	_check(bench != null, "The placed workbench exists in the construction state")
	if bench == null:
		return
	var bench_origin: Vector3 = (bench["transform"] as Transform3D).origin
	_check(Vector2(bench_origin.x - camp.x, bench_origin.z - camp.z).length() <= CAMP_PLACE_RADIUS,
		"The workbench stands inside the Vallon camp footprint, off the axes")
	var bench_node := _construction.world().piece_node(int(bench["uid"])) as Node3D
	if bench_node == null:
		_check(false, "The workbench has a world node")
		return
	# Walk to the bench, open its station with E, craft the hammer there.
	var approach := _ground_point_xz(bench_origin.x + 1.5, bench_origin.z + 0.6)
	await _walk_to(approach, 0.5, 700)
	await _aim_at_world_point(bench_node.global_position + Vector3.UP * 0.45)
	await _settle_frames(3)
	_check(_prompt_text().to_lower().contains("tabli"), "Aiming at the placed workbench prompts E")
	await _key(KEY_E)
	_check(_crafting.is_open() and not _local.is_captured(), "E opens the bench crafting station")
	_check(await _craft_in_panel(HAMMER, 1, HAMMER), "The hammer is crafted at the bench station")
	_check(await _close_crafting_panel(), "K closes the bench station")
	_check(_count(HAMMER) == 1 and _count(BRANCH) == 0 and _count(STONE) == 0 and _count(ROPE) == 0,
		"Bench crafting consumes the hammer ingredients from the real bag")
	_check(await _equip_tool(6, KEY_HAMMER_SLOT, HAMMER), "The crafted hammer equips through shortcut key 7")


# --- Back to the steps: state and stock confirmation ------------------------------

func _return_to_steps_and_confirm() -> void:
	_check(await _walk_waypoints([_ground_point_xz(-174.0, 534.0), _ground_point_xz(-182.0, 528.0)],
		"Vallon fork", 1.0), "The player leaves the camp back to the Vallon fork")
	_check(await _walk_route("vallon_scierie", "Vallon to bridge 1 again", 0.0, BRIDGE1_APPROACH_S),
		"The player walks again to bridge 1")
	_check(await _walk_route("vallon_scierie", "bridge 1 crossing again", BRIDGE1_APPROACH_S,
		BRIDGE1_PASSED_S), "Bridge 1 is crossed a third time on foot")
	_check(await _walk_route("vallon_scierie", "bridge 1 to Scierie again", BRIDGE1_PASSED_S, -1.0),
		"The player returns to the Scierie site")
	_check(await _walk_waypoints([_ground_point_xz(-550.0, 304.0), _ground_point_xz(-552.0, 310.0),
		_stairs_front_stand()], "Scierie stairs return", 0.8),
		"The player returns to the repaired steps")
	_check(_steps.is_repaired(), "The repaired steps are still repaired on return")
	await _aim_at_world_point(_stairs_aim_target())
	await _settle_frames(3)
	_check(not _prompt_text().contains("Marches cassées"),
		"The steps no longer prompt a repair cost when aimed at")
	_check(await _walk_to(_platform_target(5.0), 0.55, 700),
		"The repaired flight is still walkable on foot on return")
	await _walk_to(_depot_stand(), 0.4, 700)
	await _aim_at_world_point(_depot.global_position + Vector3(0.0, 0.38, 0.0))
	await _settle_frames(3)
	_check(_depot.stock_quantity() == 0 and _visible_plank_count() == 0
		and _prompt_text().to_lower().contains("vide"),
		"The shared reserve is still empty on return (no refill in session)")
	await _key(KEY_E)
	_check(_depot.stock_quantity() == 0 and _count(WOOD) == 2,
		"Pressing E on the empty reserve transfers nothing and keeps the carried stock")


# --- Helpers ---------------------------------------------------------------------

func _camp_center(camp_id: String) -> Vector3:
	for raw: Variant in _manifest.get("camps", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == camp_id:
			return _vec3((raw as Dictionary).get("center", []))
	return _vec3(((_manifest.get("camps", []) as Array)[0] as Dictionary).get("center", []))


func _placed_piece_of(profile_id: String) -> Dictionary:
	var pieces: Array = _construction.state().pieces()
	for index in range(pieces.size() - 1, -1, -1):
		var piece: Dictionary = pieces[index]
		if str(piece.get("profile_id", "")) == profile_id:
			return piece
	return {}
