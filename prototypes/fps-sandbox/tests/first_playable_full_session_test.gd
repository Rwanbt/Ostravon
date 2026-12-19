extends SceneTree

## One continuous First Playable session driven from the real main menu.
## No resources, credits, tools or state are injected: every item comes from
## real world pickups, harvesting, crafting UI, mining, tree work or trade.
## The test only supplies player placement and real input events.

const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")
const TIMEOUT_SECONDS := 300.0
const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const KEY_AXE_SLOT := KEY_5
const KEY_PICKAXE_SLOT := KEY_6
const KEY_HAMMER_SLOT := KEY_7

var _lab: Node
var _player: FpsController
var _local: LocalFpsInput
var _world: WorldItemField
var _overlay: CanvasLayer
var _bag: InventoryContainer
var _equipment: InventoryToolEquipment
var _survival: Node
var _construction: Node
var _crafting: CraftingPanel
var _merchant: Node
var _terrain_data: Object
var _spawn_origin := Vector3.ZERO
var _bad_drops: Dictionary = {}
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void:
		push_error("First Playable full session test timed out.")
		quit(1))
	await _open_from_main_menu()
	if _lab == null:
		_finish()
		return
	await _bind_session()
	_check(_bag.weight_grams() == 0 and _equipment.active_tool().is_empty(),
		"Session starts empty-handed and without equipment")
	_check(_count("lab_wood") == 0 and _count("lab_stone") == 0,
		"No free resources are present in the bag")
	await _gather_basic_resources()
	await _craft_opening_tools()
	await _assign_and_equip_tools()
	await _gather_wood(10)
	await _mine_stone_and_iron()
	await _craft_and_place_bench()
	await _open_bench_with_e_and_check_recipes()
	await _gather_hammer_materials()
	await _craft_hammer_at_bench()
	await _place_and_dismantle_foundation()
	await _trade_with_merchant()
	_finish()


func _open_from_main_menu() -> void:
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var menu := current_scene
	var button := _find_button(menu, MENU_LABEL)
	_check(button != null, "The real main menu exposes the First Playable button")
	if button == null:
		return
	button.pressed.emit()
	await scene_changed
	for frame in range(4):
		await process_frame
	_lab = current_scene
	_check(_lab != null and _lab.name == "WorldLabV02FirstPlayable",
		"The main menu opens the First Playable scene")
	_check(_lab != null and str(_lab.get("starting_profile")) == "first_playable",
		"The menu entry starts the solo first_playable profile")


func _bind_session() -> void:
	_player = _lab.get_node("Player") as FpsController
	_local = _lab.get_node("Player/LocalInput") as LocalFpsInput
	_world = _lab.get_node("MiningFragments") as WorldItemField
	_overlay = _lab.get_node("MiningInventory")
	_bag = _overlay.inventory_bag()
	_equipment = _overlay.tool_equipment()
	_survival = _lab.get_node("PrimitiveSurvival")
	_construction = _lab.get_node("FirstPlayableConstruction")
	_crafting = _lab.get_node("CraftingPanel") as CraftingPanel
	_merchant = _lab.get_node("Merchant")
	_terrain_data = _lab.get_node("Terrain3D").get("data")
	_spawn_origin = _player.global_position
	_check(_local.is_captured(), "Player controls are captured at session start")
	for frame in range(25):
		await physics_frame


func _gather_basic_resources() -> void:
	var fibers_ok: bool = await _collect_fiber(12)
	_check(fibers_ok, "Twelve fibers are gathered with real E presses")
	var stones_ok: bool = await _collect_drop_item("lab_stone", 7)
	_check(stones_ok, "Seven stones are picked up from the world with E")
	var branches_ok: bool = await _collect_drop_item("primitive_branch", 3)
	_check(branches_ok, "Loose branches are picked up from the world with E")
	_check(await _punch_bush(0, 2), "A woody bush yields branches with real punches")
	var fifth_branch: bool = await _collect_drop_item("primitive_branch", 5)
	var next_bush := 1
	while not fifth_branch and next_bush < 5:
		await _punch_bush(next_bush, 2)
		fifth_branch = await _collect_drop_item("primitive_branch", 5)
		next_bush += 1
	_check(fifth_branch, "Five branches are held for tools and hammer")
	_check(_count("primitive_fiber") == 12 and _count("lab_stone") == 7
		and _count("primitive_branch") == 5, "Basic gathered stock matches the real pickups")


func _craft_opening_tools() -> void:
	await _open_crafting_panel()
	await _craft_in_panel("primitive_rope", 4, "primitive_rope")
	await _craft_in_panel("primitive_axe", 1, "primitive_axe")
	await _craft_in_panel("primitive_pickaxe", 1, "primitive_pickaxe")
	await _close_crafting_panel()
	_check(_count("primitive_rope") == 2 and _count("primitive_axe") == 1
		and _count("primitive_pickaxe") == 1 and _count("primitive_fiber") == 0,
		"Ropes, axe and pickaxe are crafted from gathered stock only")


func _assign_and_equip_tools() -> void:
	_check(_assign_to_quickbar(4, "primitive_axe"), "Crafted axe is moved to a shortcut")
	_check(_assign_to_quickbar(5, "primitive_pickaxe"), "Crafted pickaxe is moved to a shortcut")
	await _key(KEY_AXE_SLOT)
	_check(str(_equipment.active_tool().get("item_id", "")) == "primitive_axe",
		"The crafted axe equips through its real shortcut key")
	await _key(KEY_PICKAXE_SLOT)
	_check(str(_equipment.active_tool().get("item_id", "")) == "primitive_pickaxe",
		"The crafted pickaxe equips through its real shortcut key")


func _gather_wood(target: int) -> void:
	var trees: Array[PhysicalTimber] = []
	for child: Node in _lab.get_node("Resources").get_children():
		if child is PhysicalTimber:
			trees.append(child as PhysicalTimber)
	_check(trees.size() >= target, "Enough harvestable trees exist for the session")
	await _key(KEY_AXE_SLOT)
	var failures := 0
	for tree: PhysicalTimber in trees:
		if _count("lab_wood") >= target or failures >= 6:
			break
		await _pose_aim(_stand_point(tree.global_position + Vector3(0.0, 0.0, 1.9)),
			tree.global_position + Vector3.UP * 0.9)
		var hit: Dictionary = _world.tool_hit(2.5)
		if _tree_for_hit(hit) != tree:
			failures += 1
			continue
		if await _fell_cut_and_recover(tree):
			failures = 0
		else:
			failures += 1
	_check(_count("lab_wood") >= target, "Ten wood units are harvested from felled and cut trees")


func _mine_stone_and_iron() -> void:
	await _key(KEY_PICKAXE_SLOT)
	var stone: ResourceNode = _deposit("lab_stone")
	var iron: ResourceNode = _deposit("lab_iron_ore")
	_check(stone != null and iron != null, "Stone and iron deposits exist in the solo world")
	if stone == null or iron == null:
		return
	var stone_drops_before := _world_drop_count("lab_stone")
	var stone_target := await _aim_deposit(stone)
	_check(stone_target.get("collider") == stone, "The crafted pickaxe aims at a stone cell")
	var before_stone: int = stone.deposit.remaining()
	_click()
	await create_timer(0.75).timeout
	_check(stone.deposit.remaining() == before_stone - 1,
		"A real click with the crafted pickaxe mines stone")
	await _wait_for_world_drop("lab_stone", stone_drops_before + 1)
	_check(_world_drop_count("lab_stone") >= stone_drops_before + 1,
		"Stone mining yields a physical drop")
	var iron_target := await _aim_deposit(iron)
	_check(iron_target.get("collider") == iron, "The crafted pickaxe aims at an iron cell")
	var before_iron: int = iron.deposit.remaining()
	var iron_shape: int = int(iron_target.get("shape", -1))
	var iron_position: Vector3 = iron_target["position"]
	for click in range(3):
		if click > 0:
			await _pose_aim(_stand_point(iron_position + Vector3(0.0, 0.0, 1.9)),
				iron_position)
		_click()
		await create_timer(0.75).timeout
		if click < 2:
			_check(iron.deposit.remaining() == before_iron, "Iron resists hit %d" % (click + 1))
	_check(iron.deposit.remaining() == before_iron - 1,
		"Three real crafted-pickaxe clicks mine iron")
	_check(int(iron.cell_state(iron_position, iron_shape)["progress"]) == 0,
		"The mined iron cell resets after detaching")
	await _wait_for_world_drop("lab_iron_ore", 1)
	_check(_world_drop_count("lab_iron_ore") >= 1, "Iron mining yields a physical drop")


func _craft_and_place_bench() -> void:
	await _open_crafting_panel()
	await _craft_in_panel("primitive_bench", 1, "primitive_bench")
	await _close_crafting_panel()
	_check(_count("primitive_bench") == 1, "The bench item is crafted from gathered stock")
	await _key(KEY_B)
	_check(bool(_construction.call("is_active")) and bool(_construction.call("is_radial_open")),
		"B opens the construction radial before the hammer")
	await _key(KEY_ENTER)
	_check(str(_construction.call("selected_profile_id")) == "workbench",
		"The no-hammer construction radial selects the workbench")
	var placed := await _place_current_piece("workbench")
	_check(placed, "The workbench is placed with a real click")
	if not placed:
		return
	_check(_count("primitive_bench") == 0, "Placing the bench debits the existing bench item")
	_check(not bool(_construction.call("has_hammer")), "The hammer is still absent after bench placement")
	_check(bool(_construction.call("has_nearby_workbench")),
		"The placed bench unlocks the nearby crafting station")


func _open_bench_with_e_and_check_recipes() -> void:
	var bench := _construction.world().piece_node(_bench_uid()) as StaticBody3D
	_check(bench != null, "The placed workbench has a world body")
	if bench == null:
		return
	_check(await _aim_bench(), "Aiming at the placed workbench targets it for E")
	var prompt := _lab.get_node_or_null("Hud/DepositPrompt") as Label
	await physics_frame
	_check(prompt != null and prompt.text.contains("tabli"), "The HUD prompts E on the workbench")
	await _interact()
	_check(_crafting.is_open(), "Pressing E on the workbench opens the crafting panel")
	_check(not _local.is_captured(), "Opening the workbench panel suspends controls")
	var entry: Dictionary = _recipes_entry("primitive_hammer")
	_check(entry.get("station", "") == "bench", "The hammer recipe belongs to the bench station")
	_check(not str(_crafting.call("_state_text", entry)).contains("tabli requis"),
		"The nearby bench unlocks bench recipes in the crafting panel")
	_check(str(_crafting.call("_state_text", entry)).contains("Ingr"),
		"Unlocked hammer recipe is gated by missing ingredients at this stage")
	await _key(KEY_K)
	_check(not _crafting.is_open() and _local.is_captured(),
		"K closes the workbench panel and restores controls")


func _gather_hammer_materials() -> void:
	var stones_ok: bool = await _collect_drop_item("lab_stone", 2)
	_check(stones_ok, "Two more stones are gathered for the hammer")
	var fibers_ok: bool = await _collect_fiber(4)
	_check(fibers_ok, "A second fiber patch is harvested for the hammer rope")


func _craft_hammer_at_bench() -> void:
	_check(await _aim_bench(), "The placed workbench is aimed again for E")
	await _interact()
	_check(_crafting.is_open(), "E opens the crafting panel at the bench for the hammer")
	await _craft_in_panel("primitive_rope", 1, "primitive_rope")
	await _craft_in_panel("primitive_hammer", 1, "primitive_hammer")
	await _close_crafting_panel()
	_check(_count("primitive_hammer") == 1 and _count("primitive_axe") == 1
		and _count("primitive_pickaxe") == 1,
		"The hammer is crafted at the bench alongside the earlier tools")
	_check(_assign_to_quickbar(6, "primitive_hammer"), "The crafted hammer is assigned to a shortcut")
	await _key(KEY_HAMMER_SLOT)
	_check(str(_equipment.active_tool().get("item_id", "")) == "primitive_hammer",
		"The hammer equips through its real shortcut key")


func _place_and_dismantle_foundation() -> void:
	var wood_before := _count("lab_wood")
	_check(wood_before >= 4, "At least four wood are held for a real foundation cost")
	await _key(KEY_B)
	_check(bool(_construction.call("is_active")) and bool(_construction.call("is_radial_open")),
		"B opens construction with the hammer equipped")
	await _key(KEY_ENTER)
	_check(str(_construction.call("selected_profile_id")) == "foundation",
		"The radial confirms the foundation piece by default with the hammer")
	var pieces_before: int = _construction.state().piece_count()
	var placed := await _place_current_piece("foundation")
	_check(placed, "The foundation is placed with a real click")
	if not placed:
		return
	_check(_construction.state().piece_count() == pieces_before + 1,
		"A new construction piece exists after placement")
	_check(_count("lab_wood") == wood_before - 4,
		"Foundation placement consumes four real wood from the bag")
	var foundation_uid := _last_piece_uid("foundation")
	var foundation_body := _construction.world().piece_node(foundation_uid) as StaticBody3D
	_check(foundation_body != null, "The placed foundation has a physics body")
	if foundation_body == null:
		return
	var wood_after_paid := _count("lab_wood")
	var extra: Dictionary = _construction.call("try_place_current")
	_check(not bool(extra.get("ok", false)) and _count("lab_wood") == wood_after_paid,
		"A refused placement without enough wood costs nothing")
	_check(await _aim_piece(foundation_body), "The placed foundation is aimed for dismantling")
	_click(MOUSE_BUTTON_RIGHT)
	for frame in range(4):
		await physics_frame
	_check(not _construction.state().contains(foundation_uid),
		"The aimed foundation is dismantled with a real right click")
	_check(_count("lab_wood") == wood_before,
		"Dismantling refunds exactly the recorded four wood once")
	_click(MOUSE_BUTTON_RIGHT)
	await physics_frame
	await physics_frame
	_check(_count("lab_wood") == wood_before,
		"A second dismantle click duplicating the refund is impossible")


func _trade_with_merchant() -> void:
	var merchant_position: Vector3 = _merchant.global_position
	var stand := Vector3(merchant_position.x - 1.8, merchant_position.y + 0.15,
		merchant_position.z)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand))
	_player.rotation.y = 0.0
	await physics_frame
	await physics_frame
	await _pose_aim(stand, merchant_position + Vector3.UP * 1.1)
	_check(bool(_merchant.call("can_interact")), "The Refuge merchant is reachable in line of sight")
	await _interact()
	_check(bool(_merchant.call("is_shop_open")), "E opens the merchant shop")
	var panel := _lab.find_child("MerchantPanel", true, false)
	_check(panel != null and panel.visible, "The merchant panel is visible")
	if panel == null:
		return
	var wood_before := _count("lab_wood")
	var credits_before := int(_merchant.call("economy").player_credits())
	var sell_button: Button = (panel.get("_player_buttons") as Dictionary).get("lab_wood")
	_check(sell_button != null, "The merchant lists the player's wood to sell")
	if sell_button == null:
		return
	sell_button.pressed.emit()
	var plus := _find_button_in(panel.get("_quantity_row") as Node, "+")
	if plus != null:
		plus.pressed.emit()
	var sell := _find_button(panel, "VENDRE")
	_check(sell != null, "The shop exposes its sell action")
	if sell == null:
		return
	sell.pressed.emit()
	await process_frame
	_check(_count("lab_wood") == wood_before - 2
		and int(_merchant.call("economy").player_credits()) == credits_before + 8,
		"Selling two wood through the shop credits the bag and balance once")
	var buy_button: Button = (panel.get("_stock_buttons") as Dictionary).get("lab_wood")
	_check(buy_button != null, "The merchant lists wood to buy")
	if buy_button == null:
		return
	buy_button.pressed.emit()
	var buy := _find_button(panel, "ACHETER")
	_check(buy != null, "The shop exposes its buy action")
	if buy == null:
		return
	buy.pressed.emit()
	await process_frame
	_check(_count("lab_wood") == wood_before - 1
		and int(_merchant.call("economy").player_credits()) == credits_before,
		"Buying one wood through the shop charges the real balance")
	await _key(KEY_ESCAPE)
	_check(not bool(_merchant.call("is_shop_open")) and _local.is_captured(),
		"Escape closes the shop and restores player controls")


# --- Real gameplay helpers --------------------------------------------------

func _collect_fiber(target: int) -> bool:
	var guard := 0
	var patches: Array = []
	for child: Node in _survival.get_children():
		if child.has_method("take") and child.has_method("prompt_text"):
			patches.append(child)
	while _count("primitive_fiber") < target and guard < patches.size() * 8:
		guard += 1
		var progressed := false
		for patch: Node3D in patches:
			if _count("primitive_fiber") >= target:
				break
			if int(patch.call("remaining")) <= 0:
				continue
			var foot := patch.global_position
			var outward := Vector3(foot.x - _spawn_origin.x, 0.0, foot.z - _spawn_origin.z)
			if outward.length_squared() < 0.01:
				outward = Vector3(0.0, 0.0, 1.0)
			outward = outward.normalized()
			await _pose_aim(_stand_point(foot + outward * 1.5), foot + Vector3.UP * 0.42)
			var hit: Dictionary = _survival.call("_aim_hit")
			if hit.get("collider") != patch:
				continue
			var before := _count("primitive_fiber")
			await _interact()
			await physics_frame
			if _count("primitive_fiber") > before:
				progressed = true
				break
		if not progressed:
			await physics_frame
	return _count("primitive_fiber") >= target


func _collect_drop_item(item_id: String, target: int) -> bool:
	var guard := 0
	while _count(item_id) < target and guard < 40:
		guard += 1
		if not await _pickup_one_world_drop(item_id):
			await physics_frame
	return _count(item_id) >= target


func _pickup_one_world_drop(item_id: String) -> bool:
	var drop_ids: Array = _world.drop_ids()
	drop_ids.reverse()
	for raw_id: Variant in drop_ids:
		var drop_id := int(raw_id)
		if _bad_drops.has(drop_id):
			continue
		var snapshot: Dictionary = _world.drop_snapshot(drop_id)
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) != item_id:
			continue
		var center: Vector3 = snapshot["position"]
		var outward := Vector3(center.x - _spawn_origin.x, 0.0, center.z - _spawn_origin.z)
		if outward.length_squared() < 0.01:
			outward = Vector3(0.0, 0.0, 1.0)
		outward = outward.normalized()
		if await _try_pickup_drop(drop_id, center, outward, item_id):
			return true
		_bad_drops[drop_id] = true
	return false


func _try_pickup_drop(drop_id: int, center: Vector3, outward: Vector3,
		item_id: String) -> bool:
	var directions: Array[Vector3] = [outward, -outward,
		Vector3(outward.z, 0.0, -outward.x), Vector3(-outward.z, 0.0, outward.x)]
	for index in range(directions.size()):
		var direction := directions[index]
		var distances: Array = [1.15, 1.55, 2.0] if index == 0 \
			else [1.3, 1.8]
		var heights: Array = [0.05, 0.16, 0.30] if index == 0 \
			else [0.05, 0.20]
		for raw_distance: Variant in distances:
			var distance: float = float(raw_distance)
			for raw_height: Variant in heights:
				var height: float = float(raw_height)
				await _pose_aim(_stand_point(center + direction * distance),
					center + Vector3.UP * height)
				if _world.aimed_drop_id() != drop_id:
					continue
				var before := _count(item_id)
				await _interact()
				await physics_frame
				await physics_frame
				if _count(item_id) > before:
					return true
	return false


func _punch_bush(index: int, expected: int) -> bool:
	var bushes: Array = _survival.call("bushes")
	if index < 0 or index >= bushes.size():
		return false
	var bush := bushes[index] as Node3D
	var foot := bush.global_position
	var outward := Vector3(foot.x - _spawn_origin.x, 0.0, foot.z - _spawn_origin.z)
	if outward.length_squared() < 0.01:
		outward = Vector3(0.0, 0.0, 1.0)
	outward = outward.normalized()
	await _pose_aim(_stand_point(foot - outward * 2.0), foot + Vector3.UP * 0.5)
	var before := _world_drop_count("primitive_branch")
	for punch in range(2):
		_click()
		await create_timer(0.8).timeout
	for frame in range(120):
		if _world_drop_count("primitive_branch") >= before + expected:
			return true
		await create_timer(0.05).timeout
	return _world_drop_count("primitive_branch") >= before + expected


func _fell_cut_and_recover(tree: PhysicalTimber) -> bool:
	for chop in range(PhysicalTimber.CHOPS_TO_FELL):
		_click()
		await create_timer(0.66).timeout
	if tree.state == PhysicalTimber.State.STANDING:
		return false
	for frame in range(600):
		if tree.state == PhysicalTimber.State.FALLEN:
			break
		await physics_frame
	if tree.state != PhysicalTimber.State.FALLEN:
		return false
	var body := tree.get_node_or_null("FallingTrunk") as RigidBody3D
	if body == null:
		return false
	var cut_point := body.to_global(Vector3(0.0, -0.75, 0.0))
	var flank := Vector3.UP.cross(body.global_basis.y).normalized()
	await _pose_aim(_stand_point(Vector3(cut_point.x, body.global_position.y, cut_point.z)
		+ flank * 1.32), cut_point)
	_click()
	await create_timer(0.72).timeout
	if tree.state != PhysicalTimber.State.LOG_READY:
		for frame in range(120):
			if tree.state == PhysicalTimber.State.LOG_READY:
				break
			await physics_frame
	if tree.state != PhysicalTimber.State.LOG_READY:
		return false
	var log := tree.get_node_or_null("CutLog") as RigidBody3D
	if log == null:
		return false
	var log_flank := Vector3.UP.cross(log.global_basis.y).normalized()
	await _pose_aim(_stand_point(Vector3(log.global_position.x, log.global_position.y,
		log.global_position.z) + log_flank * 1.3), log.global_position)
	var before := _count("lab_wood")
	await _interact()
	await physics_frame
	await physics_frame
	return _count("lab_wood") > before


func _open_crafting_panel() -> void:
	await _key(KEY_K)
	_check(_crafting.is_open(), "K opens the crafting panel")
	_check(not _local.is_captured(), "Crafting panel suspends world controls")


func _close_crafting_panel() -> void:
	await _key(KEY_K)
	_check(not _crafting.is_open() and _local.is_captured(),
		"K closes the crafting panel and restores controls")


func _craft_in_panel(recipe_id: String, quantity: int, expected_item: String) -> void:
	var cards: Dictionary = _crafting.get("_cards")
	var card: Button = cards.get(recipe_id)
	_check(card != null, "Crafting panel exposes %s" % recipe_id)
	if card == null:
		return
	card.pressed.emit()
	await process_frame
	var spin: SpinBox = _crafting.get("_quantity")
	spin.value = quantity
	await process_frame
	var craft_button: Button = _crafting.get("_craft")
	_check(not craft_button.disabled, "Craft button is available for %s" % recipe_id)
	var before := _count(expected_item)
	craft_button.pressed.emit()
	var guard := 0
	while not (_crafting.get("_pending") as Dictionary).is_empty() and guard < 2400:
		await process_frame
		guard += 1
	await process_frame
	_check(_count(expected_item) >= before + quantity,
		"UI craft completes %s x%d" % [recipe_id, quantity])


func _assign_to_quickbar(slot: int, item_id: String) -> bool:
	var index := -1
	for bag_index in range(_bag.capacity()):
		var stack := _bag.slot(bag_index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			index = bag_index
			break
	if index < 0:
		return false
	var payload: Dictionary = _overlay.call("_payload", false, index)
	if payload.is_empty():
		return false
	return bool(_overlay.call("_drop", true, slot, payload, false))


func _place_current_piece(profile_id: String) -> bool:
	var before: int = _construction.state().piece_count()
	var spot := _find_placeable_ground(profile_id)
	if spot.is_empty():
		_check(false, "A clear ground spot exists for %s" % profile_id)
		return false
	await _pose_aim(spot["stand"], spot["target"])
	_click()
	for frame in range(4):
		await physics_frame
	if _construction.state().piece_count() > before:
		var pieces: Array = _construction.state().pieces()
		var last: Dictionary = pieces[pieces.size() - 1]
		_check(str(last.get("profile_id", "")) == profile_id,
			"The placed piece is %s" % profile_id)
		return true
	_check(false, "Real-click placement succeeds for %s" % profile_id)
	return false


func _find_placeable_ground(profile_id: String) -> Dictionary:
	var profile: Dictionary = _construction.catalog().profile(profile_id)
	var size: Vector3 = ConstructionPieceFactory.profile_size(profile)
	var occupied: Array[Vector3] = []
	for piece: Dictionary in _construction.state().pieces():
		occupied.append((piece["transform"] as Transform3D).origin)
	var centers: Array[Vector2] = []
	for grid in range(-10, 11):
		for zgrid in range(0, 19):
			var x := float(grid) * 1.0
			var z := float(zgrid) * 1.0
			centers.append(Vector2(x, z))
	centers.sort_custom(func(first: Vector2, second: Vector2) -> bool:
		return first.distance_to(Vector2(0.0, 12.0)) < second.distance_to(Vector2(0.0, 12.0)))
	for center: Vector2 in centers:
		if center.distance_to(Vector2(0.0, 12.0)) < 1.8:
			continue
		var near_piece := false
		for origin: Vector3 in occupied:
			if Vector2(origin.x, origin.z).distance_to(center) < 2.4:
				near_piece = true
				break
		if near_piece:
			continue
		var ground := _ground_point(center.x, center.y)
		var highest := -INF
		for ix in range(3):
			for iz in range(3):
				var sample_x := center.x + lerpf(-0.5, 0.5, float(ix) * 0.5) * size.x
				var sample_z := center.y + lerpf(-0.5, 0.5, float(iz) * 0.5) * size.z
				highest = maxf(highest, _ground_height(sample_x, sample_z))
		var candidate := Transform3D(Basis.IDENTITY,
			Vector3(center.x, highest + 0.012, center.y))
		if not _construction.world().placement_block_reason(profile, candidate).is_empty():
			continue
		for direction: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1),
				Vector2(-1, 0)]:
			var stand_x := center.x + direction.x * 2.2
			var stand_z := center.y + direction.y * 2.2
			var stand := _ground_point(stand_x, stand_z)
			if _player_eye_distance(stand, Vector3(center.x, ground.y, center.y)) > 3.9:
				continue
			return {"stand": stand, "target": Vector3(center.x, ground.y, center.y)}
	return {}


func _aim_bench() -> bool:
	var bench := _construction.world().piece_node(_bench_uid()) as Node3D
	if bench == null:
		return false
	for direction: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1),
			Vector3(-1, 0, 0)]:
		var stand := _stand_point(bench.global_position + direction * 1.45)
		await _pose_aim(stand, bench.global_position + Vector3.UP * 0.45)
		if bool(_construction.call("is_workbench_aimed")):
			return true
	return false


func _aim_piece(body: StaticBody3D) -> bool:
	for direction: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1),
			Vector3(-1, 0, 0)]:
		var stand := _stand_point(body.global_position + direction * 1.3)
		await _pose_aim(stand, body.global_position + Vector3.UP * 0.12)
		var exclude: Array[RID] = [_player.get_rid()]
		var hit: Dictionary = _construction.world().raycast(
			_player.first_person_camera.global_position,
			-_player.first_person_camera.global_transform.basis.z, 4.0, exclude)
		if str(hit.get("surface", "")) == "piece" \
				and bool(_construction.state().contains(int(hit.get("piece_uid", 0)))):
			return true
	return false


func _aim_deposit(node: ResourceNode) -> Dictionary:
	var shapes: Dictionary = node.get("_shape_cells")
	for fragment in node.get("_fragments"):
		var mesh := fragment as MeshInstance3D
		if mesh == null or not mesh.visible:
			continue
		var target: Vector3 = mesh.global_transform * mesh.get_aabb().get_center()
		await _pose_aim(_stand_point(target + Vector3(0, 0, 1.9)), target)
		var hit: Dictionary = _lab.call("_deposit_hit")
		if hit.get("collider") == node and shapes.has(int(hit.get("shape", -1))):
			return hit
	return {}


func _pose_aim(position: Vector3, target: Vector3) -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	_aim(target)
	await create_timer(0.12).timeout
	for attempt in range(8):
		await create_timer(0.04).timeout
		var sight: Dictionary = _world.aim_sight()
		if sight.is_empty():
			continue
		var forward: Vector3 = sight["forward"]
		var desired: Vector3 = (target - sight["origin"]).normalized()
		var yaw_error := wrapf(atan2(-desired.x, -desired.z) - atan2(-forward.x, -forward.z), -PI, PI)
		var pitch_error := atan2(desired.y, Vector2(desired.x, desired.z).length()) \
			- atan2(forward.y, Vector2(forward.x, forward.z).length())
		if absf(yaw_error) < 0.004 and absf(pitch_error) < 0.004:
			return
		_player.apply_look(yaw_error, pitch_error)


func _aim(target: Vector3) -> void:
	var to_target := target - _player.first_person_camera.global_position
	var yaw := atan2(-to_target.x, -to_target.z)
	var pitch := atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
	var pivot := _player.get_node("ViewPivot") as Node3D
	_player.apply_look(wrapf(yaw - _player.rotation.y, -PI, PI), pitch - pivot.rotation.x)


func _stand_point(flat: Vector3) -> Vector3:
	return _ground_point(flat.x, flat.z)


func _ground_point(x: float, z: float) -> Vector3:
	var from := Vector3(x, 40.0, z)
	var to := Vector3(x, -40.0, z)
	var query := PhysicsRayQueryParameters3D.create(from, to,
		ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS, [_player.get_rid()])
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return (hit["position"] as Vector3) + Vector3.UP * 0.02
	return Vector3(x, _ground_height(x, z) + 0.02, z)


func _ground_height(x: float, z: float) -> float:
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func _player_eye_distance(stand: Vector3, point: Vector3) -> float:
	return (stand + Vector3.UP * 1.68).distance_to(point)


func _deposit(resource_id: String) -> ResourceNode:
	for child: Node in _lab.get_node("Resources").get_children():
		if child is ResourceNode and child.deposit.resource_id() == resource_id:
			return child as ResourceNode
	return null


func _tree_for_hit(hit: Dictionary) -> PhysicalTimber:
	var node := hit.get("collider") as Node
	while node != null:
		if node is PhysicalTimber:
			return node as PhysicalTimber
		node = node.get_parent()
	return null


func _bench_uid() -> int:
	for piece: Dictionary in _construction.state().pieces():
		if str(piece.get("profile_id", "")) == "workbench":
			return int(piece["uid"])
	return 0


func _last_piece_uid(profile_id: String) -> int:
	var found := 0
	for piece: Dictionary in _construction.state().pieces():
		if str(piece.get("profile_id", "")) == profile_id:
			found = int(piece["uid"])
	return found


func _recipes_entry(recipe_id: String) -> Dictionary:
	var recipes: Variant = _lab.get_node("PrimitiveSurvival").get("_recipes_catalog")
	if recipes == null:
		return {}
	var entries: Array = recipes.call("all")
	for entry: Dictionary in entries:
		if str(entry.get("id", "")) == recipe_id:
			return entry
	return {}


func _count(item_id: String) -> int:
	var total := 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			total += int(stack["quantity"])
	return total


func _world_drop_count(item_id: String) -> int:
	var total := 0
	for raw_id: Variant in _world.drop_ids():
		var snapshot: Dictionary = _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) == item_id:
			total += 1
	return total


func _wait_for_world_drop(item_id: String, target: int) -> void:
	for frame in range(900):
		if _world_drop_count(item_id) >= target:
			return
		await physics_frame


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null


func _find_button_in(root_node: Node, exact: String) -> Button:
	if root_node is Button and (root_node as Button).text == exact:
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button_in(child, exact)
		if found != null:
			return found
	return null


# --- Input helpers ----------------------------------------------------------

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame
	await physics_frame


func _click(button_index: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button_index
		event.pressed = pressed
		root.push_input(event)


func _interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	await physics_frame


# --- Test reporting ---------------------------------------------------------

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)


func _finish() -> void:
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("First Playable full session: %d passed, %d failed." % [
		_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
