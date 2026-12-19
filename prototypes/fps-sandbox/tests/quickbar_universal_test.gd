extends SceneTree

## Universal quickbar contract, driven through the real input path:
## nine cells accept any item, a key press equips from the cell content, the
## same key holsters, moving a carried tool keeps it carried, and Sandbox
## firearms keep firing and switching through the same cells.

const PLAYABLE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const SANDBOX := "res://labs/movement_lab/movement_lab.tscn"
const Bag = preload("res://systems/inventory/inventory_container.gd")

const SLOT_KEYS := [
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9,
]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(150.0).timeout.connect(func() -> void:
		push_error("Universal quickbar test timed out.")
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
	var weapon: GunplayWeapon = overlay.get("_weapon")
	_check(quick.SLOT_COUNT == 9, "The quickbar exposes nine cells")
	_check(bag.weight_grams() == 0 and equipment.active_tool().is_empty()
		and not weapon.equipped, "First Playable still starts empty-handed")
	_check(overlay.call("_active_highlight") == -1, "No cell is lit at spawn")
	var empty := true
	for slot in range(quick.SLOT_COUNT):
		empty = empty and not quick.has_entry(slot)
	_check(empty, "All nine cells start empty in the profile session")

	# Tools, a medical stack, a rope and a 3-unit resource stack.
	_grant(bag, "primitive_axe", 1, 8101)
	_grant(bag, "primitive_pickaxe", 1, 8102)
	_grant(bag, "lab_bandage", 2, 8103)
	_grant(bag, "primitive_rope", 1, 8104)
	var fiber_slot := _insert_stack(bag, 8105, "primitive_fiber", 3)

	var axe_index := _find_bag(bag, "primitive_axe")
	var pickaxe_index := _find_bag(bag, "primitive_pickaxe")
	_check(axe_index >= 0 and pickaxe_index >= 0, "Both tools are real bag stacks")
	_check(_count(bag, "primitive_axe") == 1 and _count(bag, "primitive_pickaxe") == 1,
		"Only one real stack of each tool exists")

	for slot in range(quick.SLOT_COUNT):
		_check(_drag(overlay, slot, axe_index), "The axe accepts cell %d" % (slot + 1))
		var code: Key = SLOT_KEYS[slot]
		await _press(code)
		_check(equipment.active_tool().get("item_id", "") == "primitive_axe",
			"Key %d equips the axe from cell %d" % [slot + 1, slot + 1])
		_check(overlay.call("_active_highlight") == slot,
			"Cell %d is lit while the axe is carried" % (slot + 1))
		await _press(code)
		_check(equipment.active_tool().is_empty(), "Key %d holsters the axe" % (slot + 1))
		overlay.call("_clear_shortcut", slot)

	for slot in range(quick.SLOT_COUNT):
		_check(_drag(overlay, slot, pickaxe_index), "The pickaxe accepts cell %d" % (slot + 1))
		var code: Key = SLOT_KEYS[slot]
		await _press(code)
		_check(equipment.active_tool().get("item_id", "") == "primitive_pickaxe",
			"Key %d equips the pickaxe from cell %d" % [slot + 1, slot + 1])
		await _press(code)
		_check(equipment.active_tool().is_empty(), "Key %d holsters the pickaxe" % (slot + 1))
		overlay.call("_clear_shortcut", slot)

	# Hache -> pioche -> mains libres through the real keys.
	_drag(overlay, 5, axe_index)
	_drag(overlay, 8, pickaxe_index)
	_check(_count(bag, "primitive_axe") == 1 and _count(bag, "primitive_pickaxe") == 1,
		"Assigning across nine cells duplicates no quantity")
	await _press(KEY_6)
	_check(equipment.active_tool().get("item_id", "") == "primitive_axe", "Key 6 carries the axe")
	await _press(KEY_9)
	_check(equipment.active_tool().get("item_id", "") == "primitive_pickaxe",
		"Key 9 replaces the axe with the pickaxe")
	await _press(KEY_0)
	_check(equipment.active_tool().is_empty(), "0 returns to free hands")

	# Moving the carried tool cell keeps it carried.
	await _press(KEY_6)
	_check(equipment.active_tool().get("item_id", "") == "primitive_axe", "Axe equipped before the move")
	_check(_drag_quick(overlay, 5, 0), "The equipped axe shortcut moves to cell 1")
	_check(equipment.active_tool().get("item_id", "") == "primitive_axe",
		"Moving the shortcut keeps the axe carried")
	_check(overlay.call("_active_highlight") == 0, "The highlight follows the moved shortcut")

	# Two shortcuts exchange their contents, and a right-click clears a shortcut
	# without deleting the item.
	_check(_drag_quick(overlay, 0, 8), "Two shortcuts exchange cells")
	_check(quick.resolve(0).get("item_id") == "primitive_pickaxe"
		and quick.resolve(8).get("item_id") == "primitive_axe",
		"The exchange swaps both contents")
	_check(equipment.active_tool().get("item_id", "") == "primitive_axe"
		and overlay.call("_active_highlight") == 8,
		"The exchange keeps the carried axe")
	_check(_count(bag, "primitive_axe") == 1 and _count(bag, "primitive_pickaxe") == 1,
		"The exchange duplicates nothing")
	overlay.call("_clear_shortcut", 8)
	_check(_count(bag, "primitive_axe") == 1 and equipment.active_tool().is_empty(),
		"Removing a shortcut keeps the item in the bag")

	# Reassign and carry the axe for the deposit test.
	_check(_drag(overlay, 0, axe_index), "The axe is reassigned for the deposit test")
	await _press(KEY_1)
	_check(equipment.active_tool().get("item_id", "") == "primitive_axe",
		"Key 1 carries the reassigned axe")

	# Dropping the assigned object clears its cell and the equipment.
	var axe_instance := int(bag.slot(_find_bag(bag, "primitive_axe"))["instance_id"])
	var dropped := 0
	for offset in [Vector3(1.0, 0.0, 1.0), Vector3(-1.0, 0.0, 1.0)]:
		dropped = overlay.get("_world").call("request_drop", bag, axe_instance,
			lab.get_node("Player").global_position + offset + Vector3.UP)
		if dropped > 0:
			break
	overlay.call("_refresh")
	_check(dropped > 0, "The assigned axe is deposited in the world")
	_check(not quick.has_entry(0) and equipment.active_tool().is_empty(),
		"Depositing the object clears its shortcut and frees the hand")

	# Medic, rope and a resource are assignable, selectable and never consumed.
	var bandage_index := _find_bag(bag, "lab_bandage")
	_check(_drag(overlay, 3, bandage_index), "The bandage accepts a cell")
	await _press(KEY_4)
	_check(_count(bag, "lab_bandage") == 2, "Selecting the bandage consumes nothing")
	_check(equipment.active_tool().is_empty(), "The bandage does not occupy a hand")
	var rope_index := _find_bag(bag, "primitive_rope")
	_check(_drag(overlay, 2, rope_index), "The rope accepts a cell")
	await _press(KEY_3)
	_check(_count(bag, "primitive_rope") == 1, "Selecting the rope consumes nothing")
	_check(_drag(overlay, 4, fiber_slot), "A raw resource accepts a cell")
	await _press(KEY_5)
	_check(_count(bag, "primitive_fiber") == 3, "Selecting a resource consumes nothing")
	_check(equipment.active_tool().is_empty(), "A resource has no fake hand action")

	# Exhausting the assigned stack clears the shortcut on the next refresh.
	bag.remove(_find_bag(bag, "primitive_fiber"))
	overlay.call("_refresh")
	_check(not quick.has_entry(4), "An exhausted assigned stack clears its cell")

	# Tab and K still open/close and restore the controls.
	await _press(KEY_TAB)
	_check(bool(overlay.get("_overlay").visible), "Tab opens the inventory")
	await _press(KEY_TAB)
	_check(not bool(overlay.get("_overlay").visible), "Tab closes the inventory")
	_check(overlay.get("_controls").is_captured(), "Tab restores the world controls")
	await _press(KEY_K)
	_check(lab.get_node("CraftingPanel").call("is_open"), "K opens the crafting panel")
	await _press(KEY_K)
	_check(not lab.get_node("CraftingPanel").call("is_open"), "K closes the crafting panel")
	_check(overlay.get("_controls").is_captured(), "K restores the world controls")
	await process_frame


func _check_sandbox() -> void:
	change_scene_to_file(SANDBOX)
	await scene_changed
	await physics_frame
	await physics_frame
	var lab := current_scene
	var overlay := _find(lab, "inventory_overlay.gd")
	var quick: InventoryQuickbar = overlay.get("_quickbar")
	var weapon: GunplayWeapon = overlay.get("_weapon")
	var equipment: InventoryToolEquipment = overlay.get("_equipment")
	_check(quick.weapon_slot(0) == GunplayWeapon.Slot.PISTOL, "Sandbox binds the pistol")
	_check(quick.weapon_slot(1) == GunplayWeapon.Slot.SMG, "Sandbox binds the SMG")
	_check(quick.weapon_slot(2) == GunplayWeapon.Slot.SNIPER, "Sandbox binds the sniper")
	await _press(KEY_1)
	_check(weapon.equipped and weapon.current_slot == GunplayWeapon.Slot.PISTOL,
		"Key 1 draws the pistol through the universal cell")
	await _press(KEY_2)
	_check(weapon.current_slot == GunplayWeapon.Slot.SMG, "Key 2 switches to the SMG")
	await _press(KEY_3)
	_check(weapon.current_slot == GunplayWeapon.Slot.SNIPER, "Key 3 switches to the sniper")
	await _press(KEY_0)
	_check(not weapon.equipped, "0 holsters the firearm")

	# A firearm cell can move to any other cell.
	_check(_drag_quick(overlay, 0, 8), "The pistol shortcut moves to cell 9")
	await _press(KEY_9)
	_check(weapon.equipped and weapon.current_slot == GunplayWeapon.Slot.PISTOL,
		"Key 9 draws the pistol from its new cell")
	_check(overlay.call("_active_highlight") == 8, "Cell 9 is lit while the pistol is carried")
	_check(equipment.active_tool().is_empty(), "No tool is carried with the firearm")

	# A real trigger pull still works in the Sandbox.
	await create_timer(0.45).timeout
	var before := weapon.ammo.loaded
	var trigger := InputEventMouseButton.new()
	trigger.button_index = MOUSE_BUTTON_LEFT
	trigger.pressed = true
	root.push_input(trigger)
	await create_timer(0.25).timeout
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	root.push_input(release)
	await create_timer(0.15).timeout
	_check(weapon.ammo.loaded < before, "The quickbar-selected pistol fires")
	await process_frame


func _drag(overlay: Node, slot: int, bag_index: int) -> bool:
	var data: Dictionary = overlay.call("_payload", false, bag_index)
	return _drop_payload(overlay, slot, data)


func _drag_quick(overlay: Node, source: int, destination: int) -> bool:
	var data: Dictionary = overlay.call("_payload", true, source)
	return _drop_payload(overlay, destination, data)


func _drop_payload(overlay: Node, slot: int, data: Dictionary) -> bool:
	if data.is_empty():
		return false
	return bool(overlay.call("_drop", true, slot, data))


func _grant(bag: InventoryContainer, item_id: String, quantity: int, first_instance: int) -> void:
	var free := bag.first_free_slot()
	if free < 0:
		return
	bag.insert(free, first_instance, item_id, quantity)


func _insert_stack(bag: InventoryContainer, instance_id: int, item_id: String, quantity: int) -> int:
	var free := bag.first_free_slot()
	if free < 0:
		return -1
	if bag.insert(free, instance_id, item_id, quantity) != Bag.Result.ACCEPTED:
		return -1
	return free


func _find_bag(bag: InventoryContainer, item_id: String) -> int:
	for index in range(bag.capacity()):
		if bag.slot(index).get("item_id") == item_id:
			return index
	return -1


func _count(bag: InventoryContainer, item_id: String) -> int:
	var total := 0
	for index in range(bag.capacity()):
		var stack := bag.slot(index)
		if stack.get("item_id") == item_id:
			total += int(stack["quantity"])
	return total


func _press(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame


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
	print("Universal quickbar: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
