extends SceneTree

## Real solo First Playable loop: craft the bench, place it before the hammer,
## unlock the nearby bench station, craft and equip the hammer, build the
## 13-piece monopitch shelter through real player aim, enter it without jumping,
## dismantle with exact refunds, trade with the merchant and mine with both
## crafted and bought pickaxes.

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Craft = preload("res://systems/crafting/craft_transaction.gd")
const Timber = preload("res://systems/harvesting/physical_timber.gd")
const ResourceNodeScript = preload("res://labs/harvesting_lab/resource_node.gd")
const Threshold = preload("res://systems/construction/first_playable_threshold.gd")
const Ledger = preload("res://systems/construction/construction_resource_ledger.gd")

const PLAYABLE_SCENE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const MAIN_MENU_SCENE := "res://ui/menus/main_menu.tscn"
const PAD_A_STAND := Vector3(-2.5, 0.0, 20.2)
const PAD_A_CENTER := Vector3(-2.5, 0.0, 17.5)
const PAD_B_STAND := Vector3(5.5, 0.0, 7.0)
const PAD_B_CENTER := Vector3(5.5, 0.0, 10.5)
const BENCH_REACH_METERS := 3.0
const CABIN_PROFILES: Array[String] = [
	"foundation", "floor", "door_frame", "wall", "wall", "wall",
	"roof_mono_riser_2m_26", "roof_slope_2m_26", "roof_overhang_2m_26",
	"roof_rake_2m_26", "roof_rake_2m_26", "roof_gable_mono_2m_26",
	"roof_gable_mono_2m_26",
]

var _failures: int = 0
var _checks: int = 0
var _next_id: int = 8000
var _wood_granted: int = 0
var _house_origin := Vector3.ZERO
var _lab: Node
var _player: FpsController
var _local: LocalFpsInput
var _overlay
var _bag: Bag
var _equipment: InventoryToolEquipment
var _construction
var _survival
var _merchant
var _panel
var _craft_recipes


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(240.0).timeout.connect(func() -> void:
		push_error("First Playable construction test timed out.")
		quit(1))
	change_scene_to_file(PLAYABLE_SCENE)
	await scene_changed
	await process_frame
	await _frames(4)
	_lab = current_scene
	_player = _lab.get_node("Player") as FpsController
	_local = _lab.get_node("Player/LocalInput") as LocalFpsInput
	_overlay = _lab.get_node("MiningInventory")
	_bag = _overlay.inventory_bag()
	_equipment = _overlay.tool_equipment()
	_construction = _lab.get_node("FirstPlayableConstruction")
	_survival = _lab.get_node("PrimitiveSurvival")
	_merchant = _lab.get_node("Merchant")
	_panel = _lab.get_node("CraftingPanel")
	_craft_recipes = _panel.get("_recipes")
	_check_boot()
	await _check_bench_flow()
	await _check_shelter_build()
	await _check_entry_and_dismantle()
	await _check_commerce_and_mining()
	await _check_return_to_menu()
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("First Playable construction: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)


func _check_boot() -> void:
	_expect(_bag.capacity() == 20 and _bag.weight_grams() == 0 and _bag.max_weight_grams() == 20000,
		"The solo player starts with the standard empty 20 kg bag")
	_expect(_equipment.active_tool().is_empty(), "The solo player starts empty-handed")
	_expect(_merchant.call("economy").player_credits() == 0, "The solo player starts with zero credits")
	_expect(_player.collision_mask == (1 | ConstructionLayers.CONSTRUCTIONS),
		"Player keeps the world mask and gains the construction layer")
	_expect(is_equal_approx(_player.max_step_height, 0.26),
		"Global player step height stays 0.26 m")
	_expect(_construction != null and _construction.catalog().size() == 48,
		"The P0.1.6.1 V3 catalogue with 48 profiles is mounted")
	_expect(_construction.state().piece_count() == 0 and _construction.is_active() == false,
		"Construction starts empty and inactive")
	_expect(_construction.get("_radial").snapshot().size() == 8,
		"The construction radial exposes eight categories including roofs")
	_expect(not _lab.get_node("Hud/Metrics").visible, "The permanent FPS/RAM metrics panel is hidden in solo")
	_expect(not _lab.get_node("WorldLabSign").visible, "The permanent World Lab sign is hidden in solo")
	var instructions: String = _lab.get_node("Hud/Instructions").text
	_expect(not instructions.contains("World Lab") and not instructions.contains("FPS")
		and not instructions.contains("RAM") and not instructions.contains("DEBUG"),
		"No permanent technical text remains in the solo HUD")
	_expect(not _survival.can_craft("primitive_rope") and not _survival.can_craft("primitive_bench"),
		"An empty bag can craft nothing")
	_expect(_survival.craft("primitive_rope") == Craft.Result.MISSING_INGREDIENTS
		and _bag.weight_grams() == 0, "A refused hand craft leaves the empty bag untouched")
	var deposits := 0
	for child: Node in _lab.get_node("Resources").get_children():
		if child is ResourceNodeScript:
			deposits += 1
			var deposit = (child as ResourceNodeScript).deposit
			_expect(deposit.accepts_tool("lab_pickaxe"), "%s accepts the bought pickaxe" % child.name)
			_expect(deposit.accepts_tool("primitive_pickaxe"), "%s accepts the crafted pickaxe" % child.name)
			_expect(not deposit.accepts_tool("lab_axe") and not deposit.accepts_tool("primitive_axe"),
				"%s still refuses axes" % child.name)
	_expect(deposits == 12, "Twelve harvesting deposits remain mounted")


func _check_bench_flow() -> void:
	# Hand-craft the bench from its real ingredients; the output is one item.
	_grant("lab_wood", 6)
	_grant("lab_stone", 4)
	_grant("primitive_rope", 2)
	_expect(_bag.weight_grams() == 7300, "Bench ingredients weigh 7.3 kg")
	_expect(_survival.can_craft("primitive_bench") and _survival.craft("primitive_bench") == Craft.Result.ACCEPTED,
		"The bench is crafted by hand from its ingredients")
	_expect(_count("primitive_bench") == 1 and _count("lab_wood") == 0 and _count("lab_stone") == 0
		and _count("primitive_rope") == 0 and _bag.weight_grams() == 4500,
		"Crafting the bench consumes its ingredients once and yields the 4.5 kg bench item")
	_expect(not _construction.has_hammer() and _construction.can_build_now(),
		"The bench item allows construction before the hammer")
	# Enter build mode with B, cancel the radial without any loss, then place.
	await _stand_aim_ground(PAD_A_STAND, PAD_A_CENTER)
	var empty := _snapshot()
	_key(KEY_B)
	await _frames(2)
	_expect(_construction.is_active() and _construction.is_radial_open()
		and _construction.selected_profile_id() == "workbench",
		"B opens construction with the bench selected when no hammer exists")
	_key(KEY_B)
	await _frames(2)
	_expect(not _construction.is_radial_open() and _construction.is_active(),
		"B cancels the radial and stays in construction mode")
	_expect(_snapshot() == empty, "Cancelling the piece picker costs nothing")
	_key(KEY_B)
	await _frames(2)
	_key(KEY_ENTER)
	await _frames(3)
	_expect(not _construction.is_radial_open() and _construction.selected_profile_id() == "workbench",
		"Enter confirms the bench from the radial")
	_click()
	await _frames(4)
	_expect(_construction.state().piece_count() == 1, "A real left click places the workbench")
	var bench_uid := 0
	for piece: Dictionary in _construction.state().pieces():
		if piece["profile_id"] == "workbench":
			bench_uid = int(piece["uid"])
	_expect(bench_uid > 0 and _count("primitive_bench") == 0 and _bag.weight_grams() == 0,
		"Bench placement consumes the existing bench item, not its ingredients again")
	_expect(not _construction.is_active(), "Placing the bench before the hammer exits build mode")
	_expect(_construction.ledger().paid_cost(bench_uid) == [{"item_id": "primitive_bench", "quantity": 1}],
		"The bench paid cost is recorded once")
	var bench_position: Vector3 = _construction.state().piece(bench_uid)["transform"].origin
	# Station proximity and the hammer recipe validation.
	await _move_stand(bench_position + Vector3(0.0, 0.0, 1.6))
	_expect(_construction.has_nearby_workbench(), "The placed bench unlocks the station when nearby")
	_expect(_panel.call("_state_text", _craft_recipes.recipe("primitive_hammer")) == "Ingrédients manquants",
		"The nearby bench lists the hammer as missing ingredients")
	await _move_stand(bench_position + Vector3(0.0, 0.0, 9.0))
	_expect(not _construction.has_nearby_workbench()
		and _panel.call("_state_text", _craft_recipes.recipe("primitive_hammer")) == "Établi requis",
		"Far from the bench the hammer recipe locks again")
	_grant("primitive_branch", 1)
	_grant("lab_stone", 2)
	_grant("primitive_rope", 1)
	var before_far := _snapshot()
	_expect(_survival.craft("primitive_hammer") == Craft.Result.WRONG_STATION and _snapshot() == before_far,
		"Far crafting is refused before any debit")
	await _move_stand(bench_position + Vector3(0.0, 0.0, 1.6))
	_expect(_survival.can_craft("primitive_hammer")
		and _panel.call("_state_text", _craft_recipes.recipe("primitive_hammer")) == "Disponible",
		"Near the bench, the hammer becomes available")
	await _move_stand(bench_position + Vector3(0.0, 0.0, 9.0))
	var before_move := _snapshot()
	_expect(_survival.craft("primitive_hammer") == Craft.Result.WRONG_STATION and _snapshot() == before_move,
		"Moving away re-locks the hammer even after a positive preview")
	await _move_stand(bench_position + Vector3(0.0, 0.0, 1.6))
	_expect(_survival.craft("primitive_hammer") == Craft.Result.ACCEPTED and _count("primitive_hammer") == 1,
		"Crafting the hammer near the bench succeeds")
	_expect(_bag.weight_grams() == 900, "The hammer replaces its ingredients at 0.9 kg")
	_expect(_equip_instance(_item_instance("primitive_hammer")) and _construction.has_hammer(),
		"Equipping the crafted hammer unlocks the build mode")
	# Reclaim the bench item: the clear pad is reused for the shelter and the
	# player carries the bench and hammer (5.4 kg) while building progressively.
	var bench_refund: Dictionary = _construction.dismantle_piece(bench_uid)
	_expect(bench_refund.get("ok", false)
		and bench_refund.get("refunded") == [{"item_id": "primitive_bench", "quantity": 1}]
		and _count("primitive_bench") == 1 and _bag.weight_grams() == 5400
		and _construction.state().piece_count() == 0,
		"Dismantling the workbench returns the existing bench item once")
	_expect(_construction.ledger().paid_piece_count() == 0, "The reclaimed bench leaves no paid record")


func _check_shelter_build() -> void:
	await _stand_aim_ground(PAD_A_STAND, PAD_A_CENTER)
	_key(KEY_B)
	await _frames(2)
	_key(KEY_ENTER)
	await _frames(3)
	_expect(_construction.is_active() and _construction.selected_profile_id() == "foundation",
		"B + Enter enters construction with the foundation selected")
	# Cost refusal before any wood exists.
	var empty_wood := _snapshot()
	var no_wood: Dictionary = _construction.try_place_current()
	_expect(not no_wood.get("ok", false) and no_wood.get("reason") == "MISSING_RESOURCES"
		and _snapshot() == empty_wood, "A valid target without wood is refused without loss")
	_click()
	await _frames(3)
	_expect(_snapshot() == empty_wood, "A real click without resources mutates nothing")
	_wood_granted = 0
	_top_up_wood(12)
	var with_wood := _snapshot()
	# Reach is measured from the character eye, not from an arbitrary lab camera.
	var far_point := _player.global_position + Vector3(5.0, 0.3, 0.0)
	var far_solution := {"ok": true, "has_transform": true, "transform": Transform3D(Basis.IDENTITY, far_point),
		"snap_point": far_point}
	var far_result: Dictionary = _construction.commit_placement("foundation", far_solution)
	_expect(not far_result.get("ok", false) and far_result.get("reason") == "OUT_OF_REACH"
		and _snapshot() == with_wood, "A target 5 m from the character is refused before mutation")
	# Real player click builds the foundation.
	await _preview_settle_frames()
	_click()
	await _frames(4)
	_expect(_construction.state().piece_count() == 1, "The foundation is placed by a real click")
	var foundation_uid := 0
	for piece: Dictionary in _construction.state().pieces():
		if piece["profile_id"] == "foundation":
			foundation_uid = int(piece["uid"])
	_expect(foundation_uid > 0 and _count("lab_wood") == 8, "The foundation debits exactly four wood")
	_house_origin = _construction.state().piece(foundation_uid)["transform"].origin
	await _build_cabin_piece("floor", foundation_uid, "top_center")
	var floor_uid := _last_uid("floor")
	_expect(floor_uid > 0, "The floor snaps on the foundation through real aim")
	var walls := {}
	for entry: Array in [["wall_n", "door_frame"], ["wall_s", "wall"], ["wall_w", "wall"], ["wall_e", "wall"]]:
		var anchor_id: String = entry[0]
		var profile_id: String = entry[1]
		var anchor_pos: Vector3 = anchor_world(floor_uid, anchor_id)
		var inward: Vector3 = anchor_world(floor_uid, "top_center") - anchor_pos
		inward.y = 0.0
		inward = inward.normalized()
		await _ground_and_aim(anchor_pos + inward * 0.18)
		_top_up_wood(12)
		var result := await _place(profile_id)
		_expect(int(result.get("uid", 0)) > 0, "Real aim places %s on %s" % [profile_id, anchor_id])
		if int(result.get("uid", 0)) > 0:
			walls[anchor_id] = int(result["uid"])
	_expect(walls.size() == 4, "The four ground-floor wall pieces are placed")
	var back_uid: int = int(walls.get("wall_s", 0))
	var front_uid: int = int(walls.get("wall_n", 0))
	await _ground_and_aim(anchor_world(back_uid, "top_center"), 2.2)
	_top_up_wood(12)
	var riser: Dictionary = await _place("roof_mono_riser_2m_26")
	_expect(int(riser.get("uid", 0)) > 0, "The high-side riser is placed by real aim")
	await _ground_and_aim(anchor_world(front_uid, "top_center"), 2.2)
	_top_up_wood(12)
	var slope: Dictionary = await _place("roof_slope_2m_26")
	_expect(int(slope.get("uid", 0)) > 0, "The 26 degree slope snaps on the door-frame top")
	var slope_uid := int(slope.get("uid", 0))
	await _ground_and_aim(anchor_world(slope_uid, "eave_join"), 2.4)
	var overhang: Dictionary = await _place("roof_overhang_2m_26")
	_expect(int(overhang.get("uid", 0)) > 0, "The eave overhang snaps on the slope")
	for anchor_id: String in ["rake_px", "rake_nx"]:
		var pos := anchor_world(slope_uid, anchor_id)
		var away := pos - _house_origin
		away.y = 0.0
		await _ground_and_aim(pos - away.normalized() * 0.10, 2.4)
		var rake: Dictionary = await _place("roof_rake_2m_26")
		_expect(int(rake.get("uid", 0)) > 0, "Real aim places the lateral rake %s" % anchor_id)
	for side: String in ["wall_w", "wall_e"]:
		await _ground_and_aim(anchor_world(int(walls.get(side, 0)), "gable_mono_26"), 2.4)
		_top_up_wood(12)
		var gable: Dictionary = await _place("roof_gable_mono_2m_26")
		_expect(int(gable.get("uid", 0)) > 0, "Real aim places the monopitch gable on %s" % side)
	var counts := _profile_counts()
	_expect(counts == {"foundation": 1, "floor": 1, "door_frame": 1, "wall": 3,
		"roof_mono_riser_2m_26": 1, "roof_slope_2m_26": 1, "roof_overhang_2m_26": 1,
		"roof_rake_2m_26": 2, "roof_gable_mono_2m_26": 2},
		"The live scene holds the exact 13-piece test shelter")
	var remaining_wood := _count("lab_wood")
	_expect(_wood_granted - remaining_wood == 31, "The 13 pieces debit exactly 31 wood over the session")
	_expect(remaining_wood >= 0 and _bag.weight_grams() == 5400 + remaining_wood * 500,
		"Bag weight equals the carried hammer and bench plus remaining wood")
	_expect(_bag.weight_grams() <= _bag.max_weight_grams(), "The 20 kg bag limit is never exceeded")
	_expect(_construction.ledger().paid_piece_count() == 13, "Every paid shelter piece keeps one cost record")
	await _frames(8)
	_expect(_door_step_count() == 1 and _door_body(walls).has_node("EntranceStep"),
		"The door frame received exactly one entrance threshold on a safe physics tick")
	_check_wall_blocks_placement()


func _check_wall_blocks_placement() -> void:
	# From outside the west wall, aim at the house centre: the ray must stop on
	# the wall and the refused placement must not cost anything.
	var target := _house_origin + Vector3(0.0, 0.15, 0.0)
	await _ground_and_aim(target, 2.6)
	var exclude: Array[RID] = [_player.get_rid()]
	var hit: Dictionary = _construction.world().raycast(
		_player.first_person_camera.global_position,
		-_player.first_person_camera.global_transform.basis.z, 4.0, exclude)
	_expect(hit.get("valid", false) and hit.get("surface") == "piece",
		"The placement ray is blocked by a construction piece")
	_expect(not _construction.world().placement_block_reason(
		_construction.catalog().profile("foundation"),
		Transform3D(Basis.IDENTITY, target)).is_empty(), "The wall footprint stays blocked")
	_construction.select_profile("foundation")
	await _frames(2)
	var before := _snapshot()
	var refused: Dictionary = _construction.try_place_current()
	_expect(refused.get("reason") in [ConstructionPlacement.NO_COMPATIBLE_ANCHOR,
		ConstructionPlacement.COLLISION, ConstructionPlacement.UNSUPPORTED_SURFACE,
		ConstructionPlacement.NO_ANCHOR_IN_RANGE] and _snapshot() == before,
		"A placement behind a wall is refused without loss")


func _check_entry_and_dismantle() -> void:
	var door_uid := _uid_for_profile("door_frame")
	var door_body := _construction.world().piece_node(door_uid) as StaticBody3D
	var door_origin := door_body.global_position
	# Walk in with the real FpsController, no jump, then walk back out.
	var stand_z := door_origin.z - 1.25
	_player.global_position = Vector3(door_origin.x, _ground_point(door_origin.x, stand_z) + 0.12, stand_z)
	_player.velocity = Vector3.ZERO
	_player.rotation.y = PI
	_player.get_node("ViewPivot").rotation.x = 0.0
	await _frames(10)
	Input.action_press(&"move_forward")
	var entered := false
	for _frame in range(150):
		await physics_frame
		if _player.global_position.z >= door_origin.z + 0.85:
			entered = true
			break
	Input.action_release(&"move_forward")
	await _frames(10)
	_expect(entered and _player.global_position.z > door_origin.z + 0.7,
		"The real player enters the shelter through the door without jumping")
	_expect(_player.global_position.y > door_origin.y - 0.12,
		"The player stands on the 44 cm floor deck after crossing")
	_player.rotation.y = 0.0
	await _frames(4)
	Input.action_press(&"move_forward")
	var exited := false
	for _frame in range(150):
		await physics_frame
		if _player.global_position.z <= door_origin.z - 0.85:
			exited = true
			break
	Input.action_release(&"move_forward")
	await _frames(16)
	_expect(exited and _player.global_position.z < door_origin.z - 0.7
		and _player.global_position.y < 0.25,
		"The real player walks back out down the threshold without jumping")
	# Paid dismantle refunds exactly once.
	var rake_uid := _uid_for_profile("roof_rake_2m_26")
	var wood_before := _count("lab_wood")
	var weight_before := _bag.weight_grams()
	var rake_result: Dictionary = _construction.dismantle_piece(rake_uid)
	_expect(rake_result.get("ok", false) and rake_result.get("refunded") == [{"item_id": "lab_wood", "quantity": 1}],
		"Dismantling a paid rake refunds its one recorded wood")
	_expect(_count("lab_wood") == wood_before + 1 and _bag.weight_grams() == weight_before + 500
		and not _construction.state().contains(rake_uid), "The refund credits one wood and removes the piece once")
	var after_rake := _snapshot()
	var second: Dictionary = _construction.dismantle_piece(rake_uid)
	_expect(not second.get("ok", false) and _snapshot() == after_rake,
		"A second dismantle of the same piece refunds nothing")
	# A full bag refuses the dismantle before any mutation.
	var gable_uid := _uid_for_profile("roof_gable_mono_2m_26")
	var gable_piece: Dictionary = _construction.state().piece(gable_uid)
	var gable_cost: Array = Ledger.requirements_from_profile(
		_construction.catalog().profile(str(gable_piece["profile_id"])))
	_expect(gable_cost == [{"item_id": "lab_wood", "quantity": 3}], "The gable paid cost is three wood")
	_fill_bag()
	_expect(_bag.weight_grams() > _bag.max_weight_grams() - 1500, "The bag is too full for a three-wood refund")
	var full := _snapshot()
	var refused: Dictionary = _construction.dismantle_piece(gable_uid)
	_expect(not refused.get("ok", false) and refused.get("reason") == "INVENTORY_FULL"
		and _construction.state().contains(gable_uid) and _snapshot() == full,
		"A full bag refuses the dismantle and keeps both piece and cost record")
	_clear_item("lab_stone")
	var wood_clear := _count("lab_wood")
	var weight_clear := _bag.weight_grams()
	var refunded: Dictionary = _construction.dismantle_piece(gable_uid)
	_expect(refunded.get("ok", false) and _count("lab_wood") == wood_clear + 3
		and _bag.weight_grams() == weight_clear + 1500 and not _construction.state().contains(gable_uid),
		"Once space returns, the gable refunds its three wood exactly once")
	# Demo/recipe piece: present in ConstructionState but never paid through us.
	var free_uid: int = _construction.world().place_for_recipe("roof_rake_2m_26",
		Transform3D(Basis.IDENTITY, _house_origin + Vector3(8.0, 0.5, 3.0)))
	_expect(free_uid > 0 and not _construction.ledger().has_paid_cost(free_uid),
		"A demonstration piece has no paid cost record")
	var before_free := _snapshot()
	var free_removed: Dictionary = _construction.dismantle_piece(free_uid)
	var after_free := _snapshot()
	_expect(free_removed.get("ok", false) and (free_removed.get("refunded") as Array).is_empty()
		and after_free["bag"] == before_free["bag"] and after_free["weight"] == before_free["weight"]
		and after_free["paid"] == before_free["paid"]
		and int(after_free["pieces"]) == int(before_free["pieces"]) - 1,
		"Dismantling a free demonstration piece refunds nothing")
	var free_second: Dictionary = _construction.dismantle_piece(free_uid)
	_expect(not free_second.get("ok", false) and _snapshot() == after_free,
		"A free piece cannot be dismantled or refunded twice")


func _check_commerce_and_mining() -> void:
	if _construction.is_active():
		_key(KEY_X)
		await _frames(3)
	_expect(not _construction.is_active() and _local.is_captured(),
		"X leaves construction mode and restores normal play")
	if not _local.is_captured():
		_local.set_capture(true)
		await _frames(2)
	var economy = _merchant.call("economy")
	_expect(economy.player_credits() == 0 and economy.total_credits() == 5000,
		"Commerce starts at zero credits for the player and 5000 for the merchant")
	var wood_on_hand := _count("lab_wood")
	if wood_on_hand > 0:
		_expect(_sell_in_batches(economy, "lab_wood", wood_on_hand), "The player sells leftover wood in legal batches")
	while economy.player_credits() < 100:
		var missing_credits: int = 100 - economy.player_credits()
		var needed_wood: int = int(ceil(float(missing_credits) / 4.0))
		var batch: int = mini(needed_wood, 12)
		_grant("lab_wood", batch)
		_expect(_sell_in_batches(economy, "lab_wood", batch),
			"The player sells gathered wood to reach 100 credits")
	_expect(economy.player_credits() == 100 and _count("lab_wood") == 0 and economy.total_credits() == 5000,
		"Selling wood settles at exactly 100 credits with conserved money")
	_expect(economy.execute({"item_id": "lab_pickaxe", "quantity": 1, "buying": true})
		== economy.Result.ACCEPTED and _count("lab_pickaxe") == 1 and economy.player_credits() == 0
		and economy.stock_quantity("lab_pickaxe") == 0, "Buying the pickaxe debits 100 credits and credits the bag once")
	var before_poor := _snapshot()
	_expect(economy.execute({"item_id": "lab_stone", "quantity": 1, "buying": true})
		== economy.Result.INSUFFICIENT_CREDITS and _snapshot() == before_poor,
		"A purchase without credits is refused without touching the bag")
	# Craft the primitive pickaxe through the real hand recipe.
	_grant("primitive_branch", 2)
	_grant("lab_stone", 2)
	_grant("primitive_rope", 1)
	_expect(_survival.craft("primitive_pickaxe") == Craft.Result.ACCEPTED and _count("primitive_pickaxe") == 1,
		"The crafted pickaxe is produced by the hand recipe")
	_expect(_equip_instance(_item_instance("primitive_pickaxe")), "The crafted pickaxe is equipped")
	var stone = _stone_deposit()
	var iron = _iron_deposit()
	_expect(await _aim_at_valid_cell(stone), "A real stone cell is under the crosshair")
	var stone_before: int = stone.deposit.remaining()
	_click()
	await _frames(46)
	_expect(stone.deposit.remaining() == stone_before - 1, "One real click with the crafted pickaxe mines a stone cell")
	_expect(await _aim_at_valid_cell(iron), "A real iron cell is under the crosshair")
	var iron_before: int = iron.deposit.remaining()
	var iron_shape := int((_lab.call("_deposit_hit") as Dictionary).get("shape", -1))
	for hit_index in range(3):
		_click()
		await _frames(46)
		if hit_index < 2:
			_expect(iron.deposit.remaining() == iron_before,
				"Iron click %d does not detach before the third" % (hit_index + 1))
	_expect(iron.deposit.remaining() == iron_before - 1,
		"Three real clicks with the crafted pickaxe detach one iron cell")
	# Without a pickaxe the same gesture must be refused.
	_expect(_equip_instance(_item_instance("primitive_hammer")), "The hammer can be re-equipped for the refusal check")
	_expect(await _aim_at_valid_cell(stone), "Another real stone cell is under the crosshair")
	var refusal_before: int = stone.deposit.remaining()
	_click()
	await _frames(46)
	_expect(stone.deposit.remaining() == refusal_before,
		"A click without a pickaxe extracts nothing")
	# The bought pickaxe drives the same mining path.
	_expect(_equip_instance(_item_instance("lab_pickaxe")), "The bought pickaxe is equipped")
	_expect(await _aim_at_valid_cell(stone), "A stone cell is aimed with the bought pickaxe")
	var bought_before: int = stone.deposit.remaining()
	_click()
	await _frames(46)
	_expect(stone.deposit.remaining() == bought_before - 1,
		"One real click with the bought pickaxe mines a stone cell")
	_expect(iron_shape >= 0, "The iron target was a real cell shape")


func _check_return_to_menu() -> void:
	if not _local.is_captured():
		_local.set_capture(true)
		await _frames(2)
	_escape()
	await _frames(3)
	var pause_nodes := _lab.find_children("*", "PauseMenu", true, false)
	var pause: PauseMenu = pause_nodes[0] as PauseMenu if not pause_nodes.is_empty() else null
	_expect(pause != null and pause.is_open(), "Escape opens the pause menu")
	var menu_button: Button = null
	if pause != null:
		for button: Node in pause.find_children("*", "Button", true, false):
			if button is Button and (button as Button).text == "Menu principal":
				menu_button = button as Button
	_expect(menu_button != null, "The pause menu exposes the return-to-main-menu action")
	if menu_button != null:
		menu_button.pressed.emit()
		await scene_changed
		await process_frame
		await _frames(2)
		_expect(current_scene != null and current_scene.scene_file_path == MAIN_MENU_SCENE,
			"Returning to the main menu really leaves the First Playable")
		var playable_button := false
		if current_scene != null:
			for button: Node in current_scene.find_children("*", "Button", true, false):
				if button is Button and (button as Button).text.contains("First Playable"):
					playable_button = true
		_expect(playable_button, "The main menu still offers the First Playable entry")


# --- Shelter helpers --------------------------------------------------------

func _build_cabin_piece(profile_id: String, target_uid: int, anchor_id: String) -> void:
	await _ground_and_aim(anchor_world(target_uid, anchor_id))
	_top_up_wood(12)
	var result := await _place(profile_id)
	_expect(int(result.get("uid", 0)) > 0, "Real aim places %s on %s" % [profile_id, anchor_id])


func _last_uid(profile_id: String) -> int:
	for piece: Dictionary in _construction.state().pieces():
		if piece["profile_id"] == profile_id:
			return int(piece["uid"])
	return 0


func _uid_for_profile(profile_id: String) -> int:
	for piece: Dictionary in _construction.state().pieces():
		if piece["profile_id"] == profile_id:
			return int(piece["uid"])
	return 0


func _profile_counts() -> Dictionary:
	var counts := {}
	for piece: Dictionary in _construction.state().pieces():
		counts[piece["profile_id"]] = int(counts.get(piece["profile_id"], 0)) + 1
	return counts


func _door_body(walls: Dictionary) -> StaticBody3D:
	return _construction.world().piece_node(int(walls.get("wall_n", 0))) as StaticBody3D


func _door_step_count() -> int:
	var total := 0
	for piece: Dictionary in _construction.state().pieces():
		var body = _construction.world().piece_node(int(piece["uid"]))
		if body != null and body.has_node("EntranceStep"):
			total += 1
	return total


func anchor_world(uid: int, anchor_id: String) -> Vector3:
	var piece: Dictionary = _construction.state().piece(uid)
	var profile: Dictionary = _construction.catalog().profile(str(piece["profile_id"]))
	for anchor: Dictionary in profile["anchors"]:
		if str(anchor["id"]) == anchor_id:
			var p: Array = anchor["position"]
			return (piece["transform"] as Transform3D) * Vector3(float(p[0]), float(p[1]), float(p[2]))
	return Vector3.INF


func _place(profile_id: String) -> Dictionary:
	_construction.select_profile(profile_id)
	await _frames(2)
	var result: Dictionary = _construction.try_place_current()
	if not result.get("ok", false):
		print("    placement refused: ", profile_id, " reason=", result.get("reason"),
			" prompt=", _construction.prompt_text())
	return result


func _preview_settle_frames() -> void:
	await _frames(2)


func _top_up_wood(target: int) -> void:
	var have := _count("lab_wood")
	if have < target:
		var added: int = target - have
		_grant("lab_wood", added)
		_wood_granted += added


func _stand_aim_ground(stand_xz: Vector3, target: Vector3) -> void:
	var stand := Vector3(stand_xz.x, _ground_point(stand_xz.x, stand_xz.z) + 0.2, stand_xz.z)
	_player.global_position = stand
	_player.velocity = Vector3.ZERO
	_player.rotation.y = 0.0
	_player.get_node("ViewPivot").rotation.x = 0.0
	await _frames(10)
	await _aim_camera_at(target)


func _move_stand(position: Vector3) -> void:
	_player.global_position = Vector3(position.x, _ground_point(position.x, position.z) + 0.2, position.z)
	_player.velocity = Vector3.ZERO
	await _frames(8)


func _ground_and_aim(target: Vector3, stand_distance: float = 2.6) -> void:
	var base_away := Vector3(target.x - _house_origin.x, 0.0, target.z - _house_origin.z)
	if base_away.length() < 0.05:
		base_away = Vector3(0, 0, 1)
	base_away = base_away.normalized()
	var stand := Vector3.INF
	var space: PhysicsDirectSpaceState3D = _lab.get_world_3d().direct_space_state
	for dist_delta: float in [0.0, 0.4, -0.4, 0.8]:
		for offset: int in [0, 18, -18, 36, -36, 54, -54]:
			var away := base_away.rotated(Vector3.UP, deg_to_rad(float(offset)))
			var factor: float = stand_distance + dist_delta
			var candidate := Vector3(target.x + away.x * factor, 0.0, target.z + away.z * factor)
			if Vector2(candidate.x - _house_origin.x, candidate.z - _house_origin.z).length() < 1.9:
				continue
			var ground_q := PhysicsRayQueryParameters3D.create(
				Vector3(candidate.x, 30.0, candidate.z), Vector3(candidate.x, -30.0, candidate.z), 1)
			var ground_hit: Dictionary = space.intersect_ray(ground_q)
			if ground_hit.is_empty() or not (ground_hit.get("collider") is Terrain3D):
				continue
			candidate.y = float(ground_hit["position"].y) + 0.1
			var eye := candidate + Vector3.UP * 1.68
			var to_target := target - eye
			if eye.distance_to(target) > 3.85 or to_target.length() < 0.3:
				continue
			var line_q := PhysicsRayQueryParameters3D.create(eye, target, 1)
			var line_hit: Dictionary = space.intersect_ray(line_q)
			if not line_hit.is_empty() \
					and eye.distance_to(line_hit["position"]) < eye.distance_to(target) - 0.5:
				continue
			stand = candidate
			break
		if stand.x != INF:
			break
	if stand.x == INF:
		var fallback := Vector3(target.x + base_away.x * stand_distance, 0.0,
			target.z + base_away.z * stand_distance)
		fallback.y = _ground_point(fallback.x, fallback.z) + 0.12
		stand = fallback
	_player.global_position = stand
	_player.velocity = Vector3.ZERO
	_player.rotation.y = 0.0
	_player.get_node("ViewPivot").rotation.x = 0.0
	await _frames(8)
	await _aim_camera_at(target)


func _aim_camera_at(target: Vector3) -> void:
	for _iteration in range(4):
		var camera := _player.first_person_camera.global_position
		var direction := target - camera
		_player.rotation.y = atan2(-direction.x, -direction.z)
		_player.get_node("ViewPivot").rotation.x = atan2(direction.y,
			Vector2(direction.x, direction.z).length())
		await _frames(2)


func _ground_point(x: float, z: float) -> float:
	var space: PhysicsDirectSpaceState3D = _lab.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 50.0, z), Vector3(x, -30.0, z), 1)
	var hit: Dictionary = space.intersect_ray(query)
	return float(hit["position"].y) if not hit.is_empty() else 0.0


# --- Inventory and commerce helpers ----------------------------------------

func _grant(item_id: String, quantity: int) -> void:
	for _unit in range(quantity):
		var result: int = _bag.grant_resource_unit(item_id, _next_id)
		if result != Bag.Result.ACCEPTED:
			_expect(false, "Setup grant failed: %s (%s)" % [item_id, result])
			return
		_next_id += 1


func _count(item_id: String) -> int:
	return _construction.ledger().quantity_of(item_id)


func _item_instance(item_id: String) -> int:
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and stack["item_id"] == item_id:
			return int(stack["instance_id"])
	return 0


func _equip_instance(instance_id: int) -> bool:
	if instance_id <= 0:
		return false
	var quick = _overlay.get("_quickbar")
	var slot := 1
	for candidate in range(9):
		if quick.weapon_slot(candidate) < 0:
			slot = candidate
			break
	if quick.bind_slot(slot, instance_id) != 0:
		return false
	_overlay.call("_equip_quick_entry", slot)
	return str(_equipment.active_tool().get("item_id", "")) != ""


func _sell_in_batches(economy, item_id: String, quantity: int) -> bool:
	var remaining := quantity
	while remaining > 0:
		var offer: Dictionary = economy.offers().filter(
			func(entry: Dictionary) -> bool: return entry["item_id"] == item_id)[0]
		var chunk := mini(remaining, int(offer["max_quantity"]))
		if economy.execute({"item_id": item_id, "quantity": chunk, "buying": false}) != economy.Result.ACCEPTED:
			return false
		remaining -= chunk
	return true


func _fill_bag() -> void:
	while _bag.grant_resource_unit("lab_stone", _next_id) == Bag.Result.ACCEPTED:
		_next_id += 1


func _clear_item(item_id: String) -> void:
	for index in range(_bag.capacity() - 1, -1, -1):
		var stack := _bag.slot(index)
		if not stack.is_empty() and stack["item_id"] == item_id:
			_bag.remove(index)
	_overlay.call("refresh")


func _snapshot() -> Dictionary:
	var stacks: Array = []
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		stacks.append("%s:%d:%d" % [stack.get("item_id", ""), int(stack.get("quantity", 0)),
			int(stack.get("instance_id", 0))])
	return {"bag": stacks, "weight": _bag.weight_grams(),
		"pieces": _construction.state().piece_count(), "revision": _construction.state().revision,
		"paid": _construction.ledger().paid_piece_count()}


# --- Mining helpers ---------------------------------------------------------

func _stone_deposit():
	for child: Node in _lab.get_node("Resources").get_children():
		if child is ResourceNodeScript and (child as ResourceNodeScript).deposit.resource_id() == "lab_stone":
			return child as ResourceNodeScript
	return null


func _iron_deposit():
	for child: Node in _lab.get_node("Resources").get_children():
		if child is ResourceNodeScript and (child as ResourceNodeScript).deposit.resource_id() == "lab_iron_ore":
			return child as ResourceNodeScript
	return null


func _aim_at_valid_cell(node) -> bool:
	if node == null:
		return false
	_player.global_position = node.global_position + Vector3(0.0, 1.2, 2.2)
	_player.velocity = Vector3.ZERO
	await _frames(14)
	var shapes: Dictionary = node.get("_shape_cells")
	for dz: float in [0.45, 0.25, 0.05, -0.15]:
		for height: float in [0.7, 0.9, 0.5, 1.1, 1.3, 0.35]:
			for dx: float in [0.0, 0.25, -0.25, 0.45, -0.45]:
				var target: Vector3 = node.global_position + Vector3(dx, height, dz)
				var stand_z: float = node.global_position.z + 2.0
				var stand_y := _ground_point(target.x, stand_z) + 0.12
				_player.global_position = Vector3(target.x, stand_y, stand_z)
				_player.velocity = Vector3.ZERO
				_player.rotation.y = 0.0
				_player.get_node("ViewPivot").rotation.x = 0.0
				await _frames(4)
				for _iteration in range(4):
					var camera := _player.first_person_camera.global_position
					var direction: Vector3 = target - camera
					_player.rotation.y = atan2(-direction.x, -direction.z)
					_player.get_node("ViewPivot").rotation.x = atan2(direction.y,
						Vector2(direction.x, direction.z).length())
					await _frames(2)
				var probe: Dictionary = _lab.call("_deposit_hit")
				if probe.get("collider") == node and shapes.has(int(probe.get("shape", -1))):
					return true
	return false


# --- Input helpers ----------------------------------------------------------

func _frames(count: int) -> void:
	for _frame in range(count):
		await physics_frame


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		root.push_input(event)


func _escape() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_ESCAPE
	event.keycode = KEY_ESCAPE
	event.pressed = true
	Input.parse_input_event(event)


func _click() -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	Input.parse_input_event(release)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
