extends "res://tests/expedition_test_support.gd"

## Jalon A — TPS recovery proof path (fresh session from the real menu).
## Vallon -> Refuge in third person: see the merchant prices with zero credit.
## Then Refuge -> Scierie through the other bridge (bridge 2), bypass the broken
## steps by the bare-handed dock ramp, take the 8-plank reserve, walk back to the
## merchant, sell 2 wood for 8 credits and buy 1 stone for 6 (2 credits left).
## With the 6 remaining wood, 5 gathered stones (6 with the bought one), 2 ropes
## from 6 fibers, a loose branch and 3 extra fibers, place a workbench at the
## Vallon camp and use it to craft a hammer — without felling any tree.

const SUITE := "Expedition TPS path"
const WOOD := "lab_wood"
const STONE := "lab_stone"
const BRANCH := "primitive_branch"
const FIBER := "primitive_fiber"
const ROPE := "primitive_rope"
const BENCH := "primitive_bench"
const HAMMER := "primitive_hammer"
const BRIDGE2_EAST_S := 164.0
const BRIDGE2_WEST_S := 92.0
const BRIDGE2_Z := 249.0
const BRIDGE2_DECK_Y := 67.0
const RAMP_FOOT_X := -560.3
const RAMP_FOOT_Z := 326.5
const RAMP_LINE_Z := 313.0
const CAMP_ID := "camp_est"
const CAMP_PLACE_RADIUS := 4.6
const BAG_CAPACITY_GRAMS := 20000

var _spawn := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void:
		push_error("Expedition TPS path test timed out")
		quit(1))
	if not await _open_valley_from_menu():
		_finish(SUITE)
		return
	_check(await _ensure_view(true), "F2 switches the fresh session to third-person view")
	_check(_player.active_aim_camera() != _player.first_person_camera,
		"The displaced third-person camera is the active aim camera")
	_spawn = _vec3((_manifest.get("spawn", {}) as Dictionary).get("position", []))
	_check(_player.global_position.distance_to(_spawn) < 1.5,
		"The player starts on foot at the Vallon spawn in third person")
	_check(_bag.weight_grams() == 0 and _equipment.active_tool().is_empty()
		and _bag.max_weight_grams() == BAG_CAPACITY_GRAMS,
		"The session starts empty-handed with the preserved 20 kg bag")
	_check(_merchant.economy().player_credits() == 0, "The session starts with zero credits")

	_mark("start_vallon_tps")
	await _valley_to_refuge_first_visit()
	_mark("refuge_prices_seen")
	await _refuge_to_scierie_via_bridge2()
	_mark("scierie_via_bridge2")
	await _scierie_dock_bypass_and_take_reserve()
	_mark("dock_reserve_taken")
	await _back_to_merchant_sell_and_buy()
	_mark("merchant_trade_done")
	await _return_to_vallon_and_build_without_felling()
	_mark("vallon_bench_used")
	_finish(SUITE)


# --- Vallon -> Refuge, merchant at zero credit ------------------------------------

func _valley_to_refuge_first_visit() -> void:
	_check(await _walk_route("vallon_refuge", "Vallon to Refuge", 0.0, -1.0),
		"The player walks the 288 m Vallon-Refuge road in third person")
	_check(await _walk_to_refuge_merchant_from_yard(),
		"The player walks through the Refuge doorway to the merchant counter")
	var merchant_position := _merchant.global_position
	_check(_player.global_position.distance_to(merchant_position) < 3.2,
		"The player stands at the merchant counter inside the Refuge")
	_check(await _open_merchant(), "E opens the merchant shop in third person at zero credits")
	var economy := _merchant.economy()
	_check(economy.player_credits() == 0, "The merchant balance shows 0 credits")
	var wood_offer: Dictionary = economy._book.offer(WOOD)
	var stone_offer: Dictionary = economy._book.offer(STONE)
	_check(int(wood_offer.get("buy", 0)) == 8 and int(wood_offer.get("sell", 0)) == 4
		and int(stone_offer.get("buy", 0)) == 6 and int(stone_offer.get("sell", 0)) == 3,
		"The merchant shows wood 8/4 and stone 6/3 credits")
	var stone_quote: Dictionary = economy.quote({"item_id": STONE, "quantity": 1, "buying": true})
	_check(not bool(stone_quote["accepted"])
		and int(stone_quote["reason"]) == MerchantEconomy.Result.INSUFFICIENT_CREDITS
		and int(stone_quote["unit_price"]) == 6,
		"Stone price 6 is readable and refused for insufficient credits at zero balance")
	var panel := _lab.find_child("MerchantPanel", true, false)
	var stone_button: Button = (panel.get("_stock_buttons") as Dictionary).get(STONE)
	if stone_button != null:
		stone_button.pressed.emit()
		await process_frame
		var selection := panel.get("_selection") as Label
		_check(selection != null and selection.text.contains("6 cr"),
			"The shop panel displays the 6-credit stone price without buying")
		await _merchant_trade(true, STONE, 1)
		_check(economy.player_credits() == 0 and _count(STONE) == 0,
			"Buying with zero credit is refused and changes nothing")
	_check(await _close_merchant(), "Escape closes the shop and restores third-person controls")


# --- Refuge -> Scierie via bridge 2 ------------------------------------------------

func _refuge_to_scierie_via_bridge2() -> void:
	_check(await _walk_out_of_refuge(), "The player walks out of the Refuge to the yard")
	_check(await _walk_route("scierie_refuge", "Refuge to bridge 2", BRIDGE2_EAST_S, -1.0, true),
		"The player walks the old transport road from the Refuge to bridge 2")
	_check(await _walk_route("scierie_refuge", "bridge 2 crossing to Scierie",
		BRIDGE2_WEST_S, BRIDGE2_EAST_S, true), "The player crosses the 60 m bridge 2 toward Scierie")
	var pos := _player.global_position
	_check(pos.x < -464.0 and pos.y > BRIDGE2_DECK_Y - 0.8 and pos.y < BRIDGE2_DECK_Y + 1.2,
		"After bridge 2 the player stands on the Scierie side at bank height")
	_check(await _walk_route("scierie_refuge", "bridge 2 to Scierie site", 0.0, BRIDGE2_WEST_S, true),
		"The player reaches the Scierie site by the other bridge")


# --- Scierie: bare-handed dock, reserve ---------------------------------------------

func _scierie_dock_bypass_and_take_reserve() -> void:
	var floor_top := float((_manifest.get("scierie", {}) as Dictionary).get("floor_top", 66.2))
	# Walk from the site centre to the foot of the quai ramp.
	_check(await _walk_waypoints([_ground_point_xz(-547.0, 309.0), _ground_point_xz(-552.0, 319.0),
		_ground_point_xz(RAMP_FOOT_X, RAMP_FOOT_Z)], "Scierie quai approach", 0.8),
		"The player walks around the yard to the foot of the quai ramp")
	_check(not _steps.is_repaired(), "The broken steps are still unrepaired before the dock bypass")
	_check(await _walk_to(Vector3(RAMP_FOOT_X, 0.0, RAMP_LINE_Z), 0.45, 1800),
		"The player climbs the long bare-handed quai ramp to the dock")
	_check(not _steps.is_repaired(), "The dock ramp works while the short access stays broken")
	_check(_player.global_position.y > floor_top - 0.25
		and _player.global_position.x > -562.2 and _player.global_position.x < -558.4
		and _player.global_position.z > 305.8 and _player.global_position.z < 316.2,
		"The player stands on the dock platform at floor height (%.2f)" % _player.global_position.y)
	await _walk_to(_depot_stand(), 0.4, 700)
	await _aim_at_world_point(_depot.global_position + Vector3(0.0, 0.38, 0.0))
	await _settle_frames(3)
	_check(_prompt_text().contains("Stock de planches — 8/8 bois"),
		"Third-person aim on the plank pile shows the 8-plank stock prompt")
	_check(_depot.stock_quantity() == 8 and _visible_plank_count() == 8,
		"The shared stock holds and shows 8 planks before withdrawal")
	_mark("dock_prompt")
	await _key(KEY_E)
	_check(_count(WOOD) == 8 and _depot.stock_quantity() == 0 and _visible_plank_count() == 0,
		"TPS E takes all 8 planks; the stock and visible pile drop to zero")
	_mark("dock_taken")
	await _key(KEY_E)
	_check(_count(WOOD) == 8 and _depot.stock_quantity() == 0,
		"A second E press on the emptied stock transfers nothing")
	# Walk back down the same quai ramp, still bare-handed.
	_check(await _walk_to(Vector3(RAMP_FOOT_X, 0.0, 314.0), 0.45, 700),
		"The player walks back along the dock to the ramp head")
	_check(await _walk_to(_ground_point_xz(RAMP_FOOT_X, RAMP_FOOT_Z), 0.7, 1500),
		"The player descends the quai ramp to the yard")
	_check(absf(_player.global_position.y - _terrain_height(RAMP_FOOT_X, RAMP_FOOT_Z)) < 0.45,
		"The dock ramp stays usable in the emptied-stock state")
	_check(await _walk_waypoints([_ground_point_xz(-552.0, 321.0), _ground_point_xz(-547.0, 310.0),
		_ground_point_xz(-550.0, 301.0)], "Scierie yard return", 0.9),
		"The player returns from the dock to the Scierie site centre")


# --- Back to the merchant: sell 2 wood, buy 1 stone ----------------------------------

func _back_to_merchant_sell_and_buy() -> void:
	_check(await _walk_route("scierie_refuge", "Scierie to bridge 2", 0.0, BRIDGE2_WEST_S, false),
		"The player walks back from the Scierie to bridge 2")
	_check(await _walk_route("scierie_refuge", "bridge 2 crossing to Refuge",
		BRIDGE2_WEST_S, BRIDGE2_EAST_S, false), "Bridge 2 is crossed back toward the Refuge")
	var pos := _player.global_position
	_check(pos.x > -403.0 and absf(pos.z - BRIDGE2_Z) < 2.0
		and pos.y > BRIDGE2_DECK_Y - 0.8 and pos.y < BRIDGE2_DECK_Y + 1.2,
		"After the return crossing the player stands on the Refuge side at deck height")
	_check(await _walk_route("scierie_refuge", "bridge 2 to Refuge", BRIDGE2_EAST_S, -1.0, false),
		"The player walks the old road back to the Refuge")
	_check(await _walk_to_refuge_merchant_from_yard(),
		"The player returns inside the Refuge to the merchant counter")
	_check(await _open_merchant(), "The merchant shop opens again for the sale and purchase")
	var economy := _merchant.economy()
	_check(economy.player_credits() == 0 and _count(WOOD) == 8,
		"Before trading: 8 carried planks and 0 credits")
	_mark("merchant_panel_open")
	_check(await _merchant_trade(false, WOOD, 2), "The shop panel sells 2 wood through its real controls")
	await _settle_frames(2)
	_mark("wood_sold")
	_check(_count(WOOD) == 6 and economy.player_credits() == 8,
		"Selling 2 wood credits exactly 8 credits (balance 8, wood 6)")
	_check(await _merchant_trade(true, STONE, 1), "The shop panel buys 1 stone through its real controls")
	await _settle_frames(2)
	_check(_count(STONE) == 1 and economy.player_credits() == 2 and _count(WOOD) == 6,
		"Buying 1 stone costs 6 credits: 2 credits left, 6 wood and 1 stone carried")
	_check(await _close_merchant(), "Escape closes the merchant shop after trading")


# --- Back to Vallon: gather and build without felling ---------------------------------

func _return_to_vallon_and_build_without_felling() -> void:
	_check(await _walk_out_of_refuge(), "The player leaves the Refuge for the Vallon road")
	_check(await _walk_route("vallon_refuge", "Refuge to Vallon", 0.0, -1.0, true),
		"The player walks the 288 m back to Vallon in third person")
	# Gather the remaining ingredients on foot around Vallon.
	_check(await _collect_drop_item(STONE, 6),
		"Five loose stones are gathered on foot (6 stones with the bought one)")
	_check(await _collect_fiber(9), "At least 9 fibers are gathered with real E presses")
	_check(await _collect_drop_item(BRANCH, 1), "One loose branch is gathered on foot")
	_check(_count(STONE) == 6 and _count(BRANCH) == 1 and _count(FIBER) >= 9,
		"Gathered ingredients on top of the trade stock match the real pickups")
	var camp := _camp_center(CAMP_ID)
	_check(await _walk_waypoints([_ground_point_xz(-174.0, 534.0), _ground_point_xz(camp.x, camp.z)],
		"Vallon camp footprint", 0.8), "The player walks to the Vallon camp footprint")
	# Craft ropes and the bench in the hand panel.
	_check(await _open_crafting_panel(), "K opens hand crafting at Vallon")
	_check(await _craft_in_panel(ROPE, 3, ROPE), "Three ropes are crafted from 9 gathered fibers")
	_check(await _craft_in_panel(BENCH, 1, BENCH),
		"The workbench is crafted from 6 wood, 4 stones and 2 ropes")
	_check(await _close_crafting_panel(), "K closes crafting")
	_check(_count(ROPE) == 1 and _count(BENCH) == 1 and _count(WOOD) == 0
		and _count(STONE) == 2 and _count(BRANCH) == 1,
		"Bench crafting consumes exactly 6 wood, 4 stones and 2 ropes")
	_check(await _place_piece_through_inputs("workbench", camp, CAMP_PLACE_RADIUS),
		"The workbench is placed with real B, Enter and left click on the Vallon camp footprint")
	var bench := _placed_piece_of("workbench")
	_check(bench != null, "The placed workbench exists in the construction state")
	if bench == null:
		return
	var bench_origin: Vector3 = (bench["transform"] as Transform3D).origin
	_check(Vector2(bench_origin.x - camp.x, bench_origin.z - camp.z).length() <= CAMP_PLACE_RADIUS,
		"The workbench stands inside the Vallon camp footprint, off the axes")
	var bench_node := _construction.world().piece_node(int(bench["uid"])) as Node3D
	if bench_node == null:
		_check(false, "The placed workbench has a world node")
		return
	await _walk_to(_ground_point_xz(bench_origin.x + 1.5, bench_origin.z + 0.6), 0.5, 700)
	await _aim_at_world_point(bench_node.global_position + Vector3.UP * 0.45)
	await _settle_frames(3)
	_check(_prompt_text().to_lower().contains("tabli"),
		"Third-person aim on the workbench prompts the E fabrication action")
	await _key(KEY_E)
	_check(_crafting.is_open() and not _local.is_captured(),
		"E opens the workbench crafting station in third person")
	_check(await _craft_in_panel(HAMMER, 1, HAMMER), "The hammer is crafted at the placed workbench")
	_check(await _close_crafting_panel(), "K closes the bench station")
	_check(_count(HAMMER) == 1 and _count(STONE) == 0 and _count(BRANCH) == 0 and _count(ROPE) == 0,
		"Bench crafting consumes the gathered hammer ingredients exactly")
	_check(_merchant.economy().player_credits() == 2,
		"Exactly 2 credits remain after the single sale and purchase")
	_check(_bag.max_weight_grams() == BAG_CAPACITY_GRAMS and _bag.weight_grams() <= BAG_CAPACITY_GRAMS,
		"The 20 kg bag is preserved and within capacity (%.2f kg)" % (_bag.weight_grams() / 1000.0))
	_check(not _steps.is_repaired() and _depot.stock_quantity() == 0,
		"This path never repaired the steps (covered separately) and left the stock empty")
	var standing := 0
	for child: Node in _lab.get_node("Resources").get_children():
		if child is PhysicalTimber and (child as PhysicalTimber).state == PhysicalTimber.State.STANDING:
			standing += 1
	_check(standing == 68, "No tree was felled or damaged on the no-felling recovery path")


# --- Helpers ------------------------------------------------------------------------

func _depot_stand() -> Vector3:
	var depot_pos := _depot.global_position
	return Vector3(depot_pos.x + 0.9, depot_pos.y + 0.05, depot_pos.z + 1.15)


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
