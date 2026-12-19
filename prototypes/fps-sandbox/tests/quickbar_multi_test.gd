extends SceneTree

## Multi-object quickbar contract: ordered lists, append without replacement,
## scroll/wrap, individual removal, reorder, and reference reconciliation after
## drop, merge, split and exhaustion. No object is copied or duplicated.

const PLAYABLE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const SANDBOX := "res://labs/movement_lab/movement_lab.tscn"
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		push_error("Quickbar multi test timed out.")
		quit(1))
	await _check_first_playable()
	await _check_sandbox()
	_finish()


func _check_first_playable() -> void:
	change_scene_to_file(PLAYABLE)
	await scene_changed
	await physics_frame
	await physics_frame
	var lab := current_scene
	var overlay := _find(lab, "inventory_overlay.gd")
	var bag: InventoryContainer = overlay.get("_bag")
	var quick: InventoryQuickbar = overlay.get("_quickbar")
	var equipment: InventoryToolEquipment = overlay.get("_equipment")
	_grant(bag, "primitive_axe", 1, 8101)
	_grant(bag, "primitive_pickaxe", 1, 8102)
	_grant(bag, "lab_bandage", 2, 8103)
	_grant(bag, "primitive_rope", 1, 8104)
	_grant(bag, "lab_wood", 3, 8105)
	_grant(bag, "lab_stone", 2, 8106)
	var instances_before := _instance_count(bag)
	var weight_before := bag.weight_grams()

	# Classic drag replaces; append adds without touching the previous object.
	var axe := _find_bag(bag, "primitive_axe")
	var pickaxe := _find_bag(bag, "primitive_pickaxe")
	_check(_drag(overlay, 0, axe), "The axe is dropped on an empty cell")
	_check(quick.entry_count(0) == 1 and quick.selected(0) == 0, "The cell holds one object")
	_check(_drag(overlay, 0, pickaxe, true), "The pickaxe is appended with Ctrl")
	_check(quick.entry_count(0) == 2 and quick.selected(0) == 1,
		"Appending keeps the axe and selects the new object")
	_check(quick.stack_of_instance(int(bag.slot(axe)["instance_id"]))["quantity"] == 1,
		"The replaced-then-kept axe still exists once")

	for item_id: String in ["lab_bandage", "primitive_rope", "lab_wood", "lab_stone"]:
		var index := _find_bag(bag, item_id)
		_check(_drag(overlay, 0, index, true), "%s is appended" % item_id)
	_check(quick.entry_count(0) == 6, "Six different categories share one cell")
	_check(_instance_count(bag) == instances_before and bag.weight_grams() == weight_before,
		"Assignment creates no instance and no capacity copy")

	# Scroll both ways with wrapping.
	quick.select(0, 0)
	_check(quick.cycle(0, 1) == 1 and quick.resolve(0)["item_id"] == "primitive_pickaxe",
		"Scrolling forward moves to the next object")
	_check(quick.cycle(0, -1) == 0 and quick.resolve(0)["item_id"] == "primitive_axe",
		"Scrolling backward moves to the previous object")
	_check(quick.cycle(0, -1) == 5, "Scrolling backward from the first wraps to the last")
	_check(quick.cycle(0, 1) == 0, "Scrolling forward from the last wraps to the first")

	# Direct key uses the remembered object; a second press holsters it.
	quick.select(0, 0)
	await _press(KEY_1)
	_check(equipment.active_tool().get("item_id", "") == "primitive_axe",
		"Key 1 equips the remembered axe")
	await _press(KEY_1)
	_check(equipment.active_tool().is_empty(), "A second press holsters the remembered axe")
	quick.select(0, 1)
	await _press(KEY_1)
	_check(equipment.active_tool().get("item_id", "") == "primitive_pickaxe",
		"Selecting the pickaxe in the same cell and pressing 1 equips it")

	# Reorder inside the cell.
	quick.select(0, 0)
	var before_order := _order(quick, 0)
	_check(quick.rotate(0, 1) == Quickbar.Result.ACCEPTED, "The selected object rotates")
	_check(_order(quick, 0) != before_order and quick.selected(0) == 1,
		"The order changes and the selection follows")
	quick.rotate(0, -1)

	# Individual removal keeps the object in the bag.
	quick.select(0, 0)
	var bag_before := _instance_count(bag)
	overlay.call("_clear_shortcut", 0, false)
	_check(quick.entry_count(0) == 5, "One object is removed from the cell")
	_check(_instance_count(bag) == bag_before, "The removed shortcut leaves the item in the bag")

	# Clearing the cell holsters the equipped instance but keeps the bag intact.
	_check(not equipment.active_tool().is_empty(), "A tool is equipped before clearing")
	overlay.call("_clear_shortcut", 0, true)
	_check(quick.entry_count(0) == 0, "Shift + right-click clears the whole cell")
	_check(_instance_count(bag) == bag_before and equipment.active_tool().is_empty(),
		"Clearing keeps every item and frees the hand")

	# A disappearing object removes only its reference.
	_drag(overlay, 1, _find_bag(bag, "primitive_axe"))
	_drag(overlay, 1, _find_bag(bag, "primitive_pickaxe"), true)
	quick.select(1, 0)
	var dropped: int = int(overlay.get("_world").call("request_drop", bag,
		int(bag.slot(_find_bag(bag, "primitive_axe"))["instance_id"]),
		lab.get_node("Player").global_position + Vector3(1, 1, 1)))
	overlay.call("_refresh")
	_check(dropped > 0, "The selected axe is deposited")
	_check(quick.entry_count(1) == 1 and quick.resolve(1)["item_id"] == "primitive_pickaxe",
		"Only the missing reference is removed; the pickaxe remains")

	# Exhausting a stack clears its reference.
	var fiber_index := _insert_stack(bag, 9100, "primitive_fiber", 3)
	_drag(overlay, 2, fiber_index)
	bag.remove(_find_bag(bag, "primitive_fiber"))
	overlay.call("_refresh")
	_check(quick.entry_count(2) == 0, "An exhausted stack clears its cell")

	# Merge and split keep the surviving identity and quantity coherent.
	var first := _insert_stack(bag, 9200, "primitive_fiber", 4)
	var second := _insert_stack(bag, 9201, "primitive_fiber", 4)
	_drag(overlay, 3, first)
	_drag(overlay, 3, second, true)
	_check(quick.entry_count(3) == 2, "Two fiber stacks share a cell")
	var merge := bag.transfer_to(bag, second, first,
		int(bag.slot(second)["instance_id"]), 4)
	overlay.call("_refresh")
	_check(merge == Bag.Result.ACCEPTED, "The second fiber stack merges into the first")
	_check(quick.entry_count(3) == 1 and int(quick.resolve(3)["quantity"]) == 8,
		"The merged reference is unique and shows eight units")
	var split := bag.transfer_to(bag, first, bag.first_free_slot(),
		int(bag.slot(first)["instance_id"]), 3, 9300)
	overlay.call("_refresh")
	_check(split == Bag.Result.ACCEPTED and int(quick.resolve(3)["quantity"]) == 5,
		"Splitting updates the referenced stack quantity without duplication")

	# Display: count and position on the quickbar cell.
	_drag(overlay, 4, _find_bag(bag, "lab_bandage"))
	_drag(overlay, 4, _find_bag(bag, "primitive_rope"), true)
	_drag(overlay, 4, _find_bag(bag, "lab_stone"), true)
	overlay.call("_show_quick_entry", 4)
	var shortcut: Variant = (overlay.get("_shortcuts") as Array)[4]
	_check((shortcut.get("_count") as Label).text == "3", "The cell shows its object count")
	_check((shortcut.get("_position") as Label).text == "3/3", "The cell shows the selected position")

	# Gamepad move flow appends instead of silently replacing.
	var move_source: Dictionary = overlay.call("_payload", false, _find_bag(bag, "lab_wood"))
	overlay.set("_move_source", move_source)
	overlay.call("_complete_move", true, 5)
	_check(quick.entry_count(5) == 1 and quick.resolve(5)["item_id"] == "lab_wood",
		"The non-drag move flow assigns without drag")
	overlay.set("_move_source", overlay.call("_payload", false, _find_bag(bag, "lab_stone")))
	overlay.call("_complete_move", true, 5)
	_check(quick.entry_count(5) == 2, "The non-drag move flow appends on an occupied cell")
	await process_frame


func _check_sandbox() -> void:
	change_scene_to_file(SANDBOX)
	await scene_changed
	await physics_frame
	await physics_frame
	var lab := current_scene
	var overlay := _find(lab, "inventory_overlay.gd")
	var bag: InventoryContainer = overlay.get("_bag")
	var quick: InventoryQuickbar = overlay.get("_quickbar")
	var weapon: GunplayWeapon = overlay.get("_weapon")
	var equipment: InventoryToolEquipment = overlay.get("_equipment")
	var axe := _find_bag(bag, "lab_axe")
	_check(quick.weapon_slot(0) == GunplayWeapon.Slot.PISTOL, "The pistol reference survives")
	_check(quick.add_item(0, int(bag.slot(axe)["instance_id"])) == Quickbar.Result.ACCEPTED,
		"An inventory tool joins the firearm cell")
	_check(quick.entry_count(0) == 2, "Weapon and tool share one universal cell")
	quick.select(0, 1)
	await _press(KEY_1)
	_check(equipment.active_tool().get("item_id", "") == "lab_axe", "The tool entry equips")
	_check(not weapon.equipped, "Equipping the tool stows the firearm")
	quick.select(0, 0)
	await _press(KEY_1)
	_check(weapon.equipped and weapon.current_slot == GunplayWeapon.Slot.PISTOL,
		"The firearm entry equips from the same cell")
	_check(equipment.active_tool().is_empty(), "The tool is holstered behind the firearm")
	_check(quick.exchange(0, 3) == Quickbar.Result.ACCEPTED, "The whole group moves to cell 4")
	_check(quick.entry_count(0) == 0 and quick.entry_count(3) == 2,
		"The group is not split by the move")
	_check(weapon.equipped and weapon.current_slot == GunplayWeapon.Slot.PISTOL,
		"Moving the group keeps the firearm carried")
	await process_frame


func _drag(overlay: Node, slot: int, bag_index: int, append: bool = false) -> bool:
	var data: Dictionary = overlay.call("_payload", false, bag_index)
	if data.is_empty():
		return false
	return bool(overlay.call("_drop", true, slot, data, append))


func _press(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame


func _grant(bag: InventoryContainer, item_id: String, quantity: int, instance_id: int) -> void:
	var free := bag.first_free_slot()
	if free >= 0:
		bag.insert(free, instance_id, item_id, quantity)


func _insert_stack(bag: InventoryContainer, instance_id: int, item_id: String, quantity: int) -> int:
	var free := bag.first_free_slot()
	if free < 0:
		return -1
	return free if bag.insert(free, instance_id, item_id, quantity) == Bag.Result.ACCEPTED else -1


func _find_bag(bag: InventoryContainer, item_id: String) -> int:
	for index in range(bag.capacity()):
		if bag.slot(index).get("item_id") == item_id:
			return index
	return -1


func _instance_count(bag: InventoryContainer) -> int:
	var total := 0
	for index in range(bag.capacity()):
		if not bag.slot(index).is_empty():
			total += 1
	return total


func _order(quick: InventoryQuickbar, slot: int) -> String:
	var ids: Array[String] = []
	for position in range(quick.entry_count(slot)):
		var entry := quick.entry_at(slot, position)
		var stack := quick.stack_of_instance(int(entry.get("item", 0)))
		ids.append(str(stack.get("item_id", "")))
	return ",".join(ids)


func _find(node: Node, suffix: String) -> Node:
	var script := node.get_script() as Script
	if script != null and script.resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found := _find(child, suffix)
		if found != null:
			return found
	return null


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)


func _finish() -> void:
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("Quickbar multi: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
