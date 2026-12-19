extends SceneTree

## Primitive session integration, both entry points in one run:
##   the inherited First Playable scene starts empty and crafts the axe,
##   then the plain World Lab scene keeps the sandbox session untouched.
## The network map path is never instantiated here.

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Timber = preload("res://systems/harvesting/physical_timber.gd")
const Craft = preload("res://systems/crafting/craft_transaction.gd")

const PLAYABLE_SCENE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const SANDBOX_SCENE := "res://labs/world_lab_v02/world_lab_v02.tscn"

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(180.0).timeout.connect(func() -> void:
		push_error("Primitive session test timed out.")
		quit(1))
	var playable := await _boot(PLAYABLE_SCENE)
	if playable != null:
		_check_first_playable(playable)
	var sandbox := await _boot(SANDBOX_SCENE)
	if sandbox != null:
		_check_sandbox(sandbox)
	await _finish()


func _boot(scene_path: String) -> Node:
	change_scene_to_file(scene_path)
	await scene_changed
	await process_frame
	await physics_frame
	await physics_frame
	return current_scene


func _check_first_playable(lab: Node) -> void:
	var overlay = lab.get_node_or_null("MiningInventory")
	_expect(overlay != null, "The inventory overlay is mounted")
	if overlay == null:
		return
	var bag = overlay.inventory_bag()
	_expect(bag.capacity() == 20, "The player keeps the standard bag grid")
	_expect(bag.weight_grams() == 0, "The player starts with an empty bag")
	_expect(bag.max_weight_grams() == 20000, "Temporary First Playable capacity is 20 kg")
	_expect(overlay.tool_equipment().active_tool().is_empty(), "No tool is equipped")
	_check_unarmed(lab)
	var survival = lab.get_node_or_null("PrimitiveSurvival")
	_expect(survival != null, "The primitive session is mounted")
	_expect(lab.get_node_or_null("CraftingPanel") != null, "The crafting panel is mounted")
	var merchant = lab.get_node_or_null("Merchant")
	_expect(merchant != null, "The merchant stays available")
	if merchant != null:
		_expect(merchant.call("economy").player_credits() == 0, "The player starts with no credits")
	if survival == null:
		return
	_expect(survival.bush_count() == 5, "Five woody bushes are the branch source")
	_expect(survival.loose_branch_count() == 4, "Dead branches are placed on the ground")
	_expect(survival.fiber_patch_count() == 6, "Six fiber plants are placed")
	_expect((lab.get_node("MiningFragments") as Node).call("drop_count") >= 14,
		"Loose stones are real world drops")
	_expect(not survival.can_craft("primitive_rope"), "An empty bag cannot craft")
	_expect(not survival.can_craft("primitive_bow"), "Bench recipes stay locked in Lot B")
	_grant(bag, "primitive_fiber", 3, 7001)
	_expect(survival.craft("primitive_rope") == Craft.Result.ACCEPTED, "Fibers become a rope")
	_expect(_count(bag, "primitive_rope") == 1, "The rope is in the bag")
	_grant(bag, "primitive_branch", 2, 7010)
	_grant(bag, "lab_stone", 1, 7012)
	_expect(survival.craft("primitive_axe") == Craft.Result.ACCEPTED,
		"The rope, branches and stone become an axe")
	_expect(_count(bag, "primitive_axe") == 1, "The primitive axe is in the bag")
	_expect(Timber.is_axe("primitive_axe"), "The axe is compatible with the timber system")
	_expect(survival.craft("primitive_axe") == Craft.Result.MISSING_INGREDIENTS,
		"The axe cannot be crafted twice from nothing")
	if merchant != null:
		_check_stone_trade(lab.get_node("MiningFragments"), bag, merchant.economy())


func _check_stone_trade(world: WorldItemField, bag: InventoryContainer, shop: MerchantEconomy) -> void:
	for drop_id in world.drop_ids():
		var stack: Dictionary = world.drop_snapshot(drop_id).get("stack", {})
		if stack.get("item_id", "") != "lab_stone":
			continue
		_expect(world.request_pickup(bag, drop_id), "Collect a real stone for trade")
		if _count(bag, "lab_stone") == 3:
			break
	var sale := {"item_id": "lab_stone", "quantity": 3, "buying": false}
	_expect(shop.execute(sale) == MerchantEconomy.Result.ACCEPTED, "Sell three collected stones")
	_expect(shop.player_credits() == 9 and _count(bag, "lab_stone") == 0, "Settle the sale once")
	var purchase := {"item_id": "lab_wood", "quantity": 1, "buying": true}
	_expect(shop.execute(purchase) == MerchantEconomy.Result.ACCEPTED, "Buy one replacement wood")
	_expect(shop.player_credits() == 1 and _count(bag, "lab_wood") == 1, "Settle the purchase once")


func _check_unarmed(lab: Node) -> void:
	var weapon := lab.get_node("Player/GunplayWeapon") as GunplayWeapon
	_expect(weapon != null and not weapon.firearms_enabled, "Firearms are disabled for the session")
	_expect(not weapon.equipped, "No firearm is drawn at spawn")
	_expect(weapon.ammo.loaded == 0 and weapon.ammo.reserve == 0,
		"No ammunition is available")
	# The real draw inputs must stay refused: slots I and II, and the wheel.
	for code: Key in [KEY_1, KEY_2, KEY_3]:
		_key(code)
	_expect(not weapon.equipped, "Weapon keys cannot draw a firearm")
	_expect(weapon.ammo.loaded == 0 and weapon.ammo.reserve == 0,
		"The refused draws leave every magazine empty")


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)


func _check_sandbox(lab: Node) -> void:
	var overlay = lab.get_node_or_null("MiningInventory")
	if overlay == null:
		_expect(false, "The sandbox overlay is mounted")
		return
	var bag = overlay.inventory_bag()
	_expect(bag.weight_grams() > 0, "The sandbox bag keeps its fixture")
	_expect(bag.max_weight_grams() == 30000, "The sandbox keeps its transport capacity")
	_expect(lab.get_node_or_null("PrimitiveSurvival") == null,
		"No primitive runtime pollutes the sandbox session")
	_expect(lab.get_node_or_null("CraftingPanel") == null,
		"No crafting panel pollutes the sandbox session")
	_expect(lab.get_node_or_null("Merchant") != null, "The merchant is still instanced")
	var weapon := lab.get_node("Player/GunplayWeapon") as GunplayWeapon
	_expect(weapon != null and weapon.firearms_enabled, "The sandbox keeps its firearms")
	_expect(weapon.ammo.loaded > 0, "The sandbox keeps its ammunition")


func _grant(bag, item_id: String, quantity: int, first_instance: int) -> void:
	var granted := 0
	for unit in range(quantity):
		if bag.grant_resource_unit(item_id, first_instance + unit) == Bag.Result.ACCEPTED:
			granted += 1
	_expect(granted == quantity, "Granted %d × %s" % [quantity, item_id])


func _count(bag, item_id: String) -> int:
	var total := 0
	for index in range(bag.capacity()):
		var stack: Dictionary = bag.slot(index)
		if stack.get("item_id", "") == item_id:
			total += int(stack["quantity"])
	return total


func _finish() -> void:
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("Primitive session: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
