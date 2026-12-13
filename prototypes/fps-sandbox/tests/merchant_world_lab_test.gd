extends SceneTree

## World Lab V0.2 integration: the merchant is inside the existing Refuge, the
## player's real inventory is the trade bag, E opens the shop through the
## inventory delegate, Escape restores the controls, and the harvester nodes
## stay present. The network map path is never instantiated here.

const Economy = preload("res://systems/merchant/merchant_economy.gd")

const REFUGE_X: float = 50.0
const REFUGE_Z: float = 48.0
const MERCHANT_OFFSET := Vector3(2.35, 0.2, 1.15)
const EXPECTED_CHEST: float = 1.1
const STAND_DISTANCE: float = 1.8

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		push_error("Merchant world lab test timed out.")
		quit(1))
	change_scene_to_file("res://labs/world_lab_v02/world_lab_v02.tscn")
	await scene_changed
	await process_frame
	await physics_frame
	await physics_frame
	var lab = current_scene
	var merchant = lab.get_node_or_null("Merchant")
	_expect(merchant != null, "Merchant is instanced in the World Lab")
	if merchant == null:
		_finish()
		return
	_check_placement(merchant)
	_check_visual(merchant)
	_check_inventory_binding(lab, merchant)
	_check_harvesting_preserved(lab)
	await _check_interaction(lab, merchant)
	_check_trade(lab, merchant)
	_finish()


func _check_placement(merchant) -> void:
	var expected := Vector3(REFUGE_X, -0.44, REFUGE_Z) + MERCHANT_OFFSET
	_expect(merchant.global_position.distance_to(expected) < 0.01,
		"Merchant sits at the fixed Refuge position")
	_expect(absf(merchant.global_position.x - REFUGE_X) < 3.0
		and absf(merchant.global_position.z - REFUGE_Z) < 2.1,
		"Merchant is inside the Refuge footprint")
	var body := merchant.get_node_or_null("BodyShape") as CollisionShape3D
	_expect(body != null and body.shape is CapsuleShape3D,
		"Merchant exposes a collidable body")
	_expect(merchant.collision_layer == 1, "Merchant is on the interaction layer")


func _check_visual(merchant) -> void:
	var label := merchant.get_node_or_null("MerchantLabel") as Label3D
	_expect(label != null and label.text == "MARCHAND", "Merchant overhead label")
	var animator := merchant.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_expect(animator != null, "Reused mannequin keeps its AnimationPlayer")
	if animator != null:
		_expect(animator.is_playing() and animator.current_animation == "Idle",
			"Merchant plays the existing Idle clip")


func _check_inventory_binding(lab, merchant) -> void:
	var overlay = lab.get_node_or_null("MiningInventory")
	_expect(overlay != null, "Existing inventory overlay is present")
	if overlay == null:
		return
	_expect(overlay.inventory_bag() == merchant.economy().player_bag(),
		"Merchant trades with the real player bag")
	_expect(merchant.economy().player_credits() == 250, "Session starts with 250 credits")
	_expect(merchant.economy().stock_quantity("lab_wood") == 20, "Wood stock is seeded")
	var panel = lab.find_child("MerchantPanel", true, false)
	_expect(panel != null and not panel.visible, "Shop panel is built and closed")


func _check_harvesting_preserved(lab) -> void:
	var resources = lab.get_node_or_null("Resources")
	_expect(resources != null and resources.get_child_count() == 18,
		"Twelve deposits and six trees are still spawned")
	var overlay = lab.get_node_or_null("MiningInventory")
	if overlay != null:
		var bag = overlay.inventory_bag()
		_expect(bag.weight_grams() > 0, "Seeded bag keeps its weight")
		_expect(bag.capacity() == 20, "Player bag keeps its 20 slots")


func _check_interaction(lab, merchant) -> void:
	var player := lab.get_node("Player") as FpsController
	var local_input := lab.get_node("Player/LocalInput") as LocalFpsInput
	player.global_position = Vector3(merchant.global_position.x - STAND_DISTANCE,
		merchant.global_position.y + 0.15, merchant.global_position.z)
	for _frame in range(4):
		await physics_frame
	player.rotation.y = 0.0
	var camera := player.first_person_camera
	var target: Vector3 = merchant.global_position + Vector3.UP * EXPECTED_CHEST
	var flat: Vector3 = target - player.global_position
	flat.y = 0.0
	var yaw := atan2(-flat.x, -flat.z)
	var pitch := atan2(target.y - camera.global_position.y, flat.length())
	player.apply_look(yaw, pitch)
	await physics_frame
	await physics_frame
	_expect(merchant.can_interact(), "Player at range and line of sight reaches the merchant")
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	await physics_frame
	_expect(merchant.is_shop_open(), "E opens the shop through the inventory delegate")
	_expect(not local_input.is_captured(), "Opening the shop suspends player controls")
	var panel = lab.find_child("MerchantPanel", true, false)
	if panel != null:
		var stock_list := panel.get("_stock_list") as VBoxContainer
		var player_list := panel.get("_player_list") as VBoxContainer
		_expect(stock_list.get_child_count() == 8, "Panel lists all eight offers")
		_expect(player_list.get_child_count() > 0, "Panel lists the player bag")
	var prompt := lab.get_node_or_null("Hud/MerchantPrompt") as Label
	if prompt != null:
		_expect(not prompt.visible, "Context prompt hides while the shop is open")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	Input.parse_input_event(escape)
	await process_frame
	await physics_frame
	_expect(not merchant.is_shop_open(), "Escape closes the shop")
	_expect(local_input.is_captured(), "Closing the shop restores player controls")


func _check_trade(lab, merchant) -> void:
	var economy = merchant.economy()
	var overlay = lab.get_node("MiningInventory")
	var bag = overlay.inventory_bag()
	var wood_before := _wood_quantity(bag)
	var result = economy.execute({"item_id": "lab_wood", "quantity": 2, "buying": true})
	_expect(result == Economy.Result.ACCEPTED, "Buy two wood in the live lab")
	_expect(merchant.economy().player_credits() == 234, "Live purchase updates the player balance")
	_expect(economy.stock_quantity("lab_wood") == 18, "Live purchase updates the stock")
	_expect(economy.total_credits() == 5250, "Live purchase conserves money")
	_expect(_wood_quantity(bag) == wood_before + 2, "Live purchase credits the bag once")


func _wood_quantity(bag: InventoryContainer) -> int:
	var total: int = 0
	for index in range(bag.capacity()):
		var stack := bag.slot(index)
		if not stack.is_empty() and stack["item_id"] == "lab_wood":
			total += int(stack["quantity"])
	return total


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("Merchant world lab test failed: %s" % message)


func _finish() -> void:
	print("Merchant world lab test: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
