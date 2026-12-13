extends SceneTree

## Inventory V3 loop: real movement lab scene, real world field and real overlay.
## The world state (InventoryWorldDrops) is authoritative; the overlay only sends
## requests. Every refusal must leave the bag and the world untouched.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")

const PICKUP_ACCEPTED: int = 1
const PICKUP_REFUSED: int = 2

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func() -> void:
		push_error("Inventory world loop test timed out.")
		quit(1))
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	await process_frame
	await physics_frame
	await physics_frame
	var overlay := _find(current_scene, "inventory_overlay.gd")
	var world := _find(current_scene, "world_item_field.gd")
	_expect(overlay != null and world != null, "Overlay and world field are instanced")
	if overlay == null or world == null:
		_finish()
		return
	var catalog: Catalog = world.get("_catalog")
	_expect(not catalog.definition("lab_bandage").is_empty(), "Shared catalog is loaded")
	var bag: Bag = overlay.get("_bag")
	var initial_weight := bag.weight_grams()
	var camera: Camera3D = _find(current_scene, "fps_controller.gd").get("first_person_camera")
	# The lab opens on the character view; the reticle follows whichever camera
	# is current, so the test has to aim that one.
	camera.make_current()
	_expect(world.call("drop_count") == 3, "Movement lab seeds three ground items")
	var ids: Array = world.call("drop_ids")
	_expect(ids.size() == 3 and ids == [1, 2, 3], "Drop ids are stable and sorted")

	var bandage: Dictionary = world.call("drop_snapshot", 1)
	var ammo: Dictionary = world.call("drop_snapshot", 2)
	var wood: Dictionary = world.call("drop_snapshot", 3)
	_expect(bandage.get("stack", {}).get("item_id") == "lab_bandage"
		and ammo.get("stack", {}).get("item_id") == "lab_ammo"
		and wood.get("stack", {}).get("item_id") == "lab_wood", "Seeds carry real stacks")

	# Reticle pickup: aim the live camera at each body, no direct state call.
	_aim_at(camera, bandage["position"])
	_expect(world.call("pickup_aimed", bag) == PICKUP_ACCEPTED, "Reticle pickup accepts the bandage")
	_expect(bag.find_instance(1001) >= 0 and bag.slot(bag.find_instance(1001))["quantity"] == 5,
		"Bandage keeps identity and quantity")
	_expect(world.call("drop_count") == 2, "Picked body leaves the world")

	# No free slot left: the ammo must merge into the compatible partial stack.
	var merge_bag := _bag(catalog, 2, 30000)
	_expect(merge_bag.insert(0, 2001, "lab_ammo", 10) == Bag.Result.ACCEPTED
		and merge_bag.insert(1, 2002, "lab_axe", 1) == Bag.Result.ACCEPTED, "Merge bag filled")
	_expect(world.call("request_pickup", merge_bag, 2), "Full bag merges a compatible stack")
	_expect(merge_bag.slot(0)["quantity"] == 34 and merge_bag.slot(0)["instance_id"] == 2001,
		"Merge keeps the host identity")
	_expect(world.call("drop_count") == 1, "Merged body leaves the world")

	# Refusals are atomic: no slot, then not enough weight.
	var full_bag := _bag(catalog, 16, 30000)
	for index in range(16):
		_expect(full_bag.insert(index, 3000 + index, "lab_axe", 1) == Bag.Result.ACCEPTED,
			"Full bag slot %d" % index)
	var wood_weight_before := full_bag.weight_grams()
	_expect(not world.call("request_pickup", full_bag, 3), "Full bag refuses the wood")
	_expect(world.call("drop_count") == 1, "Refused pickup leaves the world intact")
	_expect(full_bag.weight_grams() == wood_weight_before, "Refused pickup leaves the bag intact")

	var heavy_bag := _bag(catalog, 16, 100)
	_expect(not world.call("request_pickup", heavy_bag, 3), "Weight limit refuses the wood")
	_expect(world.call("drop_count") == 1, "Overweight refusal leaves the world intact")

	# The wood sits just beyond arm's reach from the spawn: step closer, as a
	# player would, then pick it up from the reticle.
	var player: Node3D = _find(current_scene, "fps_controller.gd")
	player.global_position = Vector3(wood["position"].x, 0.05, wood["position"].z + 1.2)
	for _frame in range(3):
		await physics_frame
	_aim_at(camera, wood["position"])
	_expect(world.call("pickup_aimed", bag) == PICKUP_ACCEPTED, "Reticle pickup accepts the wood")
	_expect(world.call("drop_count") == 0, "All seeded items are collected")

	# Invalid placement refuses without removing anything from the bag.
	var weight_before := bag.weight_grams()
	var collected_weight := _stack_weight(catalog, bandage["stack"]) + _stack_weight(catalog, wood["stack"])
	_expect(weight_before == initial_weight + collected_weight,
		"Pickups add exactly their catalog weight to the seeded bag")
	_expect(world.call("request_drop", bag, 1001, Vector3(INF, 0.0, 0.0)) == 0,
		"Invalid placement is refused")
	_expect(bag.find_instance(1001) >= 0 and bag.weight_grams() == weight_before,
		"Failed drop keeps the stack in the bag")
	_expect(world.call("drop_count") == 0, "Failed drop registers nothing")

	# The overlay drop zone is the outside-the-panel path used by drag and drop.
	var zone: Node = overlay.get("_drop_zone")
	_expect(zone != null and zone.get_script().resource_path.ends_with("inventory_drop_zone.gd"),
		"Overlay owns a drop zone")
	_expect(overlay.call("_accept_world_drop", {"quick": false, "index": 0, "id": 1001}),
		"Drop zone accepts a bag payload")
	_expect(not overlay.call("_accept_world_drop", {"quick": false, "index": 0, "id": 99999}),
		"Drop zone rejects an unknown item")
	_aim_floor(camera)
	overlay.call("_drop_world", {"quick": false, "index": 0, "id": 1001})
	_expect(world.call("drop_count") == 1, "Drop zone registers the body in the world")
	_expect(bag.find_instance(1001) < 0, "Drop zone removes the stack from the bag")
	_expect(bag.weight_grams() == weight_before - _stack_weight(catalog, bandage["stack"]),
		"Drop subtracts exactly the bandage weight")

	var dropped: Dictionary = world.call("drop_snapshot", 4)
	_expect(dropped.get("stack", {}).get("instance_id") == 1001
		and dropped.get("stack", {}).get("quantity") == 5, "Dropped stack keeps identity and quantity")
	_expect(world.call("request_pickup", bag, 4), "Dropped item can be picked up again")
	_expect(bag.find_instance(1001) >= 0
		and bag.slot(bag.find_instance(1001))["quantity"] == 5, "Round trip preserves the stack")
	_expect(world.call("drop_count") == 0, "Round trip clears the world again")
	_expect(bag.weight_grams() == weight_before, "Round trip preserves total weight")
	_finish()


func _stack_weight(catalog: Catalog, stack: Dictionary) -> int:
	return int(catalog.definition(stack["item_id"])["weight_grams"]) * int(stack["quantity"])


func _aim_at(camera: Camera3D, target: Vector3) -> void:
	camera.look_at(target, Vector3.UP)


func _aim_floor(camera: Camera3D) -> void:
	camera.look_at(camera.global_position + Vector3(0.0, -1.6, -1.2), Vector3.UP)


func _bag(catalog: Catalog, capacity: int, max_weight: int) -> Bag:
	var bag := Bag.new()
	bag.configure(catalog, capacity, max_weight)
	return bag


func _find(node: Node, suffix: String) -> Node:
	var script := node.get_script() as Script
	if script != null and script.resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found := _find(child, suffix)
		if found != null:
			return found
	return null


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)


func _finish() -> void:
	print("Inventory world loop: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
