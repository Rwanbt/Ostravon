extends "res://tests/expedition_test_support.gd"

## Targeted Jalon A contracts: refusals and edge cases for the shared plank
## stock, the short-access repair, both views, walls, merchant prices at zero
## credit, persistence inside the session and the return to the main menu.
## Proof paths live in expedition_fps_path_test and expedition_tps_path_test.

const SUITE := "Expedition systems"
const WOOD := "lab_wood"
const STONE := "lab_stone"
const PLANK_COUNT := 8
const REPAIR_COST := 2
const FULL_BAG_STONES := 20


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void:
		push_error("Expedition systems test timed out")
		quit(1))
	if not await _open_valley_from_menu():
		_finish(SUITE)
		return
	await _session_stock_contracts()
	await _session_repair_after_withdrawal()
	await _session_views_walls_merchant_menu()
	_finish(SUITE)


# --- Session 1: stock unit contracts on the real scene ------------------------

func _session_stock_contracts() -> void:
	_check(_bag.weight_grams() == 0 and _count(WOOD) == 0 and _count(STONE) == 0,
		"Fresh session starts with an empty bag and zero credits")
	_check(_depot.stock_quantity() == PLANK_COUNT and _visible_plank_count() == PLANK_COUNT,
		"The Scierie stock starts at 8 planks and shows 8 planks")
	_check(_steps != null and not _steps.is_repaired(),
		"The short access starts broken before any repair")
	# Full bag: nothing transfers, stock stays intact.
	for index in range(FULL_BAG_STONES):
		_bag.grant_resource_unit(STONE, 810000 + index)
	_check(_bag.weight_grams() == _bag.max_weight_grams(), "A 20 kg bag is full")
	await _stand_by_depot()
	await _aim_at_world_point(_depot.global_position + Vector3(0.0, 0.38, 0.0))
	await _settle_frames(2)
	_check(_world.tool_hit(2.5).get("collider") == _depot, "The full-bag aim reaches the plank stock")
	await _key(KEY_E)
	_check(_depot.stock_quantity() == PLANK_COUNT and _visible_plank_count() == PLANK_COUNT
		and _count(WOOD) == 0, "Full bag transfers zero plank and leaves the stock untouched")
	_check(_status_text().to_lower().contains("sac plein"), "Full-bag refusal is reported explicitly")
	# Partial withdrawal with a real destination bag that can only hold part.
	_clear_item(STONE)
	_check(_bag.weight_grams() == 0, "Bag reset for the partial withdrawal check")
	_test_partial_withdrawal_with_bag_limit()
	# Reload a fresh session for the aimed double-press contract.
	_check(await _reopen_fresh_session(), "A second fresh session opens from the real menu")
	await _stand_by_depot()
	await _aim_at_world_point(_depot.global_position + Vector3(0.0, 0.38, 0.0))
	await _settle_frames(2)
	await _key(KEY_E)
	await _key(KEY_E)
	_check(_depot.stock_quantity() == 0 and _visible_plank_count() == 0 and _count(WOOD) == PLANK_COUNT,
		"Double E press withdraws exactly the 8 real planks once (no duplication)")
	await _key(KEY_E)
	_check(_depot.stock_quantity() == 0 and _count(WOOD) == PLANK_COUNT,
		"A third press on the empty stock transfers nothing")
	# The stock never refills inside the session, even after waiting and moving away.
	var wood_before := _count(WOOD)
	await _settle_frames(60)
	await _pose_aim_camera(_ground_point_xz(-550.0, 318.0), Vector3(-560.0, 67.0, 311.0))
	_check(_depot.stock_quantity() == 0 and _count(WOOD) == wood_before,
		"The emptied stock stays empty after waiting and walking away")
	# Bank exits: each bridge has gangways from the channel edge up to the bank.
	await _check_bank_exit_walkable("bridge_vallon_scierie_bank_exit_west", "bridge 1 west bank exit")
	await _check_bank_exit_walkable("bridge_scierie_refuge_bank_exit_east", "bridge 2 east bank exit")


func _check_bank_exit_walkable(node_name: String, label: String) -> void:
	var body := _lab.get_node_or_null("ValleyBridges/" + node_name) as StaticBody3D
	if body == null:
		_check(false, "Bank exit %s exists" % label)
		return
	var ramp := body.get_node_or_null("Ramp") as MeshInstance3D
	var landing := body.get_node_or_null("Landing") as MeshInstance3D
	var gangway := body.get_node_or_null("Gangway") as MeshInstance3D
	var missing_mesh := ramp == null or ramp.mesh == null or landing == null or landing.mesh == null
	if missing_mesh or gangway == null or gangway.mesh == null:
		_check(false, "Bank exit %s has ramp, landing and gangway meshes" % label)
		return
	var ramp_box := ramp.mesh as BoxMesh
	var landing_box := landing.mesh as BoxMesh
	var gangway_box := gangway.mesh as BoxMesh
	var low_top := ramp.global_transform * Vector3(-ramp_box.size.x * 0.5 + 0.35, ramp_box.size.y * 0.5, 0.0)
	var ramp_top := ramp.global_transform * Vector3(ramp_box.size.x * 0.5 - 0.2, ramp_box.size.y * 0.5, 0.0)
	var landing_top := landing.global_transform * Vector3(0.0, landing_box.size.y * 0.5, 0.0)
	var gangway_start := gangway.global_transform * Vector3(0.6, gangway_box.size.y * 0.5, 0.0)
	var high_top := gangway.global_transform * Vector3(gangway_box.size.x * 0.5 - 0.35,
		gangway_box.size.y * 0.5, 0.0)
	# The low end must sit near the water and the high end on the bank top.
	_check(low_top.y < high_top.y - 10.0,
		"Bank exit %s rises from near the water to the bank top (%.1f -> %.1f m)" % [
			label, low_top.y, high_top.y])
	# Terrain3D swaps its coarse collision for full-resolution chunks around the
	# camera asynchronously: hold the walker still above the bank top while the
	# collision around this exit settles, then pose it on the ramp foot.
	_player.set_physics_process(false)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, high_top + Vector3.UP * 2.0))
	for frame in range(3):
		await physics_frame
	await _wait_for_ground(high_top.x, high_top.z)
	await _wait_for_ground(low_top.x, low_top.z - 1.9)
	_player.set_physics_process(true)
	await _pose_aim_camera(high_top + Vector3.UP * 0.6, low_top)
	await _settle_frames(24)
	await _pose_aim_camera(low_top + Vector3.UP * 0.1, ramp_top)
	await _settle_frames(12)
	var arrived := _player.is_on_floor() and absf(_player.global_position.y - low_top.y) < 1.2
	if arrived:
		arrived = await _walk_to(ramp_top, 0.5, 900)
	if arrived:
		arrived = await _walk_to(landing_top, 0.45, 400)
	if arrived:
		arrived = await _walk_to(gangway_start, 0.6, 400)
	if arrived:
		arrived = await _walk_to(high_top, 0.5, 1500)
	_check(arrived and absf(_player.global_position.y - high_top.y) < 1.0,
		"The player walks up %s from the channel edge to the bank top" % label)


# Terrain3D swaps its coarse background collision for full-resolution chunks
# asynchronously around the active camera. Wait until the collision at the
# wanted spot matches the reloaded heightmap, as a player walking there sees.
func _wait_for_ground(x: float, z: float) -> void:
	var terrain := _lab.get_node_or_null("Terrain3D") as Node
	for attempt in range(500):
		var ready := true
		for offset: Vector2 in [Vector2.ZERO, Vector2(1.5, 1.5), Vector2(-1.5, -1.5)]:
			var sample_x := x + offset.x
			var sample_z := z + offset.y
			var ground := _terrain_height(sample_x, sample_z)
			var query := PhysicsRayQueryParameters3D.create(Vector3(sample_x, ground + 6.0, sample_z),
				Vector3(sample_x, ground - 6.0, sample_z), 1, [_player.get_rid()])
			var hit: Dictionary = _lab.get_world_3d().direct_space_state.intersect_ray(query)
			if hit.get("collider") != terrain:
				ready = false
				break
			if absf(float((hit["position"] as Vector3).y) - ground) > 0.3:
				ready = false
				break
		if ready:
			return
		OS.delay_msec(15)
		await physics_frame


func _test_partial_withdrawal_with_bag_limit() -> void:
	# Real player bag loaded to 16 kg: 4 kg of room accepts at most 8 planks.
	for index in range(16):
		_bag.grant_resource_unit(STONE, 820000 + index)
	_check(_bag.weight_grams() == 16000, "Bag holds 16 kg before partial withdrawal")
	var accepted_a: int = _depot.withdraw_quantity(_bag, 3, 650100)
	_check(accepted_a == 3 and _depot.stock_quantity() == 5 and _visible_plank_count() == 5,
		"Partial withdrawal accepts exactly 3 planks and hides 3 planks")
	var accepted_b: int = _depot.withdraw_quantity(_bag, 2, 650110)
	_check(accepted_b == 2 and _depot.stock_quantity() == 3 and _visible_plank_count() == 3
		and _count(WOOD) == 5, "Second withdrawal decrements the stock and visible pile by exactly 2")
	# Only 1.5 kg remains: requesting 5 must accept at most 3, never overdraw.
	var accepted_c: int = _depot.withdraw_quantity(_bag, 5, 650120)
	_check(accepted_c == 3 and _depot.stock_quantity() == 0 and _visible_plank_count() == 0
		and _count(WOOD) == 8, "Over-request accepts only the room left (3) and drains the stock strictly")
	_check(accepted_a + accepted_b + accepted_c == PLANK_COUNT,
		"Total transferred planks equal the initial 8 (no duplication, no negative stock)")
	var accepted_d: int = _depot.withdraw_quantity(_bag, 1, 650130)
	_check(accepted_d == 0 and _depot.stock_quantity() == 0, "Withdrawing from an empty stock returns zero")


# --- Session 2: repair after withdrawal, real aiming and E presses ------------

func _session_repair_after_withdrawal() -> void:
	_check(await _reopen_fresh_session(), "Fresh session opens for repair-after-withdrawal")
	_check(_bag.weight_grams() == 0 and _depot.stock_quantity() == PLANK_COUNT,
		"Repair session starts empty with its own 8-plank stock")
	# Repair without stock is refused with an explicit cost prompt.
	await _stand_before_steps()
	var prompt_before := _prompt_text()
	_check(prompt_before.contains("Marches cassées") and prompt_before.contains("Bois ×2"),
		"The broken steps prompt states the explicit 2-wood cost and destination")
	_check(_world.tool_hit(2.5).get("collider") != null and _steps.owns_collider(_world.tool_hit(2.5).get("collider")),
		"Aiming at the broken flight reaches its interaction body")
	await _key(KEY_E)
	_check(not _steps.is_repaired() and _bag.weight_grams() == 0,
		"Repair without wood is refused and changes nothing")
	_check(_status_text().contains("Bois ×2"), "Refusal message repeats the missing cost")
	# Withdraw the whole stock with a real aimed E press, then repair with those planks.
	await _stand_by_depot()
	await _aim_at_world_point(_depot.global_position + Vector3(0.0, 0.38, 0.0))
	await _settle_frames(2)
	await _key(KEY_E)
	_check(_count(WOOD) == PLANK_COUNT and _depot.stock_quantity() == 0,
		"Real aimed E takes all 8 planks from the shared stock")
	await _stand_before_steps()
	await _key(KEY_E)
	_check(_steps.is_repaired(), "E on the broken steps repairs them using 2 withdrawn planks")
	_check(_count(WOOD) == PLANK_COUNT - REPAIR_COST and _depot.stock_quantity() == 0
		and _visible_plank_count() == 0,
		"Repair spends exactly 2 planks once and never refills or refunds the stock")
	# Second press / double debit attempt changes nothing.
	await _key(KEY_E)
	await _key(KEY_E)
	_check(_count(WOOD) == PLANK_COUNT - REPAIR_COST and _steps.is_repaired(),
		"Repeated E presses after repair never charge wood again")
	# Repair cannot be dismantled for a refund: it is not a construction ledger entry.
	_check(_construction.ledger().paid_piece_count() == 0,
		"The repaired access is not registered as a refundable construction piece")
	# Collision body flips: broken volume off, repaired steps on and walkable.
	await _settle_frames(4)
	var interaction := _steps.get_node_or_null("StepsInteraction") as StaticBody3D
	var repaired_body := _steps.get_node_or_null("RepairedVisual/RepairedSteps") as StaticBody3D
	_check(interaction != null and interaction.collision_layer == 0,
		"The broken-flight interaction blocker is disabled after repair")
	_check(repaired_body != null and repaired_body.collision_layer == 1
		and repaired_body.get_child_count() >= 16,
		"The repaired steps expose enabled step collisions")
	# Walk up the repaired stairs for real (crossing from yard to the dock).
	var stair_bottom := _structure_local_to_world(_steps, Vector3(-3.25, 0.0, 10.7))
	var stair_top := _structure_local_to_world(_steps, Vector3(-3.25, 0.0, 5.6))
	var stand_bottom := _ground_point_xz(stair_bottom.x, stair_bottom.z)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand_bottom + Vector3.UP * 0.05))
	await _settle_frames(8)
	var climbed := await _walk_to(stair_top, 0.55, 500)
	_check(climbed and _player.global_position.y > _steps.global_position.y - 0.25,
		"The repaired flight is climbable on foot from the yard to the dock")
	# State and stock persist after moving away into the building/yard and waiting.
	await _pose_aim_camera(_ground_point_xz(-548.0, 304.0), Vector3(-560.0, 67.0, 311.0))
	await _settle_frames(40)
	_check(_steps.is_repaired() and _depot.stock_quantity() == 0 and _count(WOOD) == PLANK_COUNT - REPAIR_COST,
		"Repaired state and emptied stock persist later in the session")


# --- Session 3: refusals, views, walls, merchant, menu -------------------------

func _session_views_walls_merchant_menu() -> void:
	_check(await _reopen_fresh_session(), "Fresh session opens for refusal, view, wall and merchant checks")
	# Out of reach: aiming from the yard far below the dock transfers zero.
	await _pose_aim_camera(_ground_point_xz(-551.5, 309.0), _depot.global_position + Vector3(0.0, 0.38, 0.0))
	_check(not _depot_owns_hit(), "Aim from the yard 9 m away is out of reach of the plank stock")
	await _key(KEY_E)
	_check(_depot.stock_quantity() == PLANK_COUNT and _count(WOOD) == 0,
		"Out-of-reach E press transfers zero plank")
	# Obstacle: aiming through the mill wall from inside the building transfers zero.
	var frame := _lab.get_node("ValleyScierie") as Node3D
	await _pose_aim_camera(frame.global_transform * Vector3(2.2, 0.06, 0.5),
		_depot.global_position + Vector3(0.0, 0.38, 0.0))
	var blocked_hit := _world.tool_hit(2.5)
	_check(blocked_hit.get("collider") != _depot and not _depot_owns_hit(),
		"The mill wall blocks the eye-to-stock line (aim hits an obstacle)")
	await _key(KEY_E)
	_check(_depot.stock_quantity() == PLANK_COUNT and _count(WOOD) == 0,
		"Obstacle E press transfers zero plank")
	# Third-person view: real F2 toggle, TPS depot prompt and transfer.
	_check(await _ensure_view(false), "The first-person view is active before the toggle check")
	var view_before := _presentation.get_camera_view()
	var camera_before := _player.active_aim_camera()
	await _toggle_view()
	_check(_presentation.get_camera_view() != view_before
		and _player.active_aim_camera() != camera_before,
		"F2 switches the active camera to the other view")
	_check(await _ensure_view(true), "The displaced third-person camera is active (F2)")
	var camera := _player.active_aim_camera()
	_check(camera != _player.first_person_camera, "Third-person aim uses the displaced camera")
	await _stand_by_depot()
	await _aim_at_world_point(_depot.global_position + Vector3(0.0, 0.38, 0.0))
	await _settle_frames(3)
	_check(_world.tool_hit(2.5).get("collider") == _depot and _prompt_text().contains("Stock de planches"),
		"TPS aim from the active camera reaches the depot with its prompt")
	await _key(KEY_E)
	await _key(KEY_E)
	_check(_count(WOOD) == PLANK_COUNT and _depot.stock_quantity() == 0 and _visible_plank_count() == 0,
		"TPS double press withdraws exactly 8 planks once")
	# TPS loose-item pickup keeps the existing world field path.
	var drop := _nearest_drop("primitive_branch")
	if not drop.is_empty():
		var drop_pos: Vector3 = drop["position"]
		var stand := _ground_point_xz(drop_pos.x, drop_pos.z + 1.0)
		await _pose_aim_camera(stand, drop_pos + Vector3.UP * 0.05)
		await _key(KEY_E)
		await _settle_frames(2)
		_check(_count("primitive_branch") == 1, "TPS E still picks a loose branch from the world field")
	else:
		_check(false, "A loose branch exists for the TPS pickup check")
	# Toggle back to first person for wall checks.
	_check(await _ensure_view(false), "F2 returns to the first-person camera")
	_check(_player.active_aim_camera() == _player.first_person_camera, "First-person camera is current again")
	# Wall collision: walking into the Refuge back wall from inside never crosses it.
	await _pose_aim_camera((_lab.get_node("ValleyRefuge") as Node3D).global_transform * Vector3(0.0, 0.06, -2.2),
		(_lab.get_node("ValleyRefuge") as Node3D).global_transform * Vector3(0.0, 1.4, -4.0))
	await _hold_forward(90)
	var refuge_local := (_lab.get_node("ValleyRefuge") as Node3D).to_local(_player.global_position)
	_check(refuge_local.z > -3.8 and absf(refuge_local.x) < 6.2,
		"Refuge wall stops the player (local z %.2f stays inside)" % refuge_local.z)
	# Wall collision: walking into the Scierie back wall from inside never crosses it.
	await _pose_aim_camera(frame.global_transform * Vector3(-1.5, 0.06, -1.2),
		frame.global_transform * Vector3(-1.5, 1.5, -4.0))
	await _hold_forward(90)
	var scierie_local := frame.to_local(_player.global_position)
	_check(scierie_local.z > -3.8 and scierie_local.y > -0.5,
		"Scierie wall stops the player (local z %.2f stays inside)" % scierie_local.z)
	# Merchant at zero credits: opens, shows prices, refuses a purchase, leaves balances intact.
	var refuge_frame := _lab.get_node("ValleyRefuge") as Node3D
	await _pose_aim_camera(_porch_point(refuge_frame, Vector3(0.0, 0.0, 8.2)),
		refuge_frame.global_transform * Vector3(0.0, 1.5, 2.0))
	await _walk_into_refuge_to_merchant()
	_check(await _open_merchant(), "E opens the Refuge merchant with zero credits")
	var economy: MerchantEconomy = _merchant.economy()
	_check(economy.player_credits() == 0, "The merchant session starts at 0 credits")
	var wood_offer := economy._book.offer(WOOD)
	var stone_offer := economy._book.offer(STONE)
	_check(int(wood_offer.get("buy", 0)) == 8 and int(wood_offer.get("sell", 0)) == 4
		and int(stone_offer.get("buy", 0)) == 6 and int(stone_offer.get("sell", 0)) == 3,
		"Wood (buy 8 / sell 4) and stone (buy 6 / sell 3) prices are unchanged")
	var quote_stone := economy.quote({"item_id": STONE, "quantity": 1, "buying": true})
	_check(not bool(quote_stone["accepted"]) and int(quote_stone["reason"]) == MerchantEconomy.Result.INSUFFICIENT_CREDITS
		and int(quote_stone["unit_price"]) == 6,
		"At zero credit the stone quote shows price 6 and refuses for insufficient credits")
	var panel := _lab.find_child("MerchantPanel", true, false)
	var stone_button: Button = (panel.get("_stock_buttons") as Dictionary).get(STONE)
	_check(stone_button != null, "The merchant panel lists stone to buy")
	if stone_button != null:
		stone_button.pressed.emit()
		await process_frame
		var selection := panel.get("_selection") as Label
		_check(selection != null and selection.text.contains("6 cr"),
			"The merchant panel shows the 6-credit stone price without any credit")
		await _merchant_trade(true, STONE, 1)
		_check(economy.player_credits() == 0 and _count(STONE) == 0,
			"A zero-credit purchase is refused and leaves balance and bag unchanged")
	_check(await _close_merchant(), "Escape closes the merchant shop and restores controls")
	# Return to the main menu through the real pause menu button.
	await _key(KEY_ESCAPE)
	await _settle_frames(2)
	var menu_button := _find_button_in(_lab, "Menu principal")
	_check(menu_button != null, "The pause menu exposes its main-menu action")
	if menu_button != null:
		menu_button.pressed.emit()
		await scene_changed
		await process_frame
		_check(current_scene != null and current_scene.name == "MainMenu",
			"The session returns to the real main menu")
		_check(_find_button(current_scene, MENU_LABEL) != null,
			"The main menu is interactive again after the return")


# --- Local helpers --------------------------------------------------------------

func _reopen_fresh_session() -> bool:
	_release_move_keys()
	return await _open_valley_from_menu()


func _clear_item(item_id: String) -> void:
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			_bag.remove(index)


func _stand_by_depot() -> void:
	var depot_pos := _depot.global_position
	var stand := Vector3(depot_pos.x + 0.9, depot_pos.y + 0.08, depot_pos.z + 1.15)
	await _pose_aim_camera(stand, depot_pos + Vector3(0.0, 0.38, 0.0))


func _stand_before_steps() -> void:
	var local := Vector3(-3.25, 0.0, 11.2)
	var world := _structure_local_to_world(_steps, local)
	var stand := _ground_point_xz(world.x, world.z)
	var target := _structure_local_to_world(_steps, Vector3(-3.25, -0.6, 9.2))
	await _pose_aim_camera(stand, target)


func _depot_owns_hit() -> bool:
	var hit := _world.tool_hit(2.5)
	var node := hit.get("collider") as Node
	while node != null:
		if node == _depot:
			return true
		node = node.get_parent()
	return false


func _prompt_text() -> String:
	var prompt := _lab.get_node_or_null("Hud/DepositPrompt") as Label
	return prompt.text if prompt != null else ""


func _status_text() -> String:
	var status := _lab.get_node_or_null("Hud/Status") as Label
	return status.text if status != null else ""


func _hold_forward(frames: int) -> void:
	_set_action_key(&"move_forward", true)
	for frame in range(frames):
		await physics_frame
	_set_action_key(&"move_forward", false)
	await _settle_frames(4)
