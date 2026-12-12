extends SceneTree

## Pad-only inventory loop: open, focus, inspect, move, assign, split, select,
## drop, transfer and return. The test injects real joypad events; the business
## transactions stay the ones already exercised by inventory_v2_test and
## inventory_equipment_flow_test.

const Bag = preload("res://systems/inventory/inventory_container.gd")

class FakeWorld:
	extends Node3D
	var dropped: Array[int] = []

	func can_drop_aimed(_bag: RefCounted, _instance_id: int) -> bool:
		return true

	func drop_aimed(_bag: RefCounted, instance_id: int) -> int:
		dropped.append(instance_id)
		return 1

	func set_active(_active: bool) -> void:
		pass


var _failures: int = 0
var _checks: int = 0
var _overlay: Node
var _panel: Control
var _slots: Array
var _shortcuts: Array


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		push_error("Inventory pad test timed out.")
		quit(1))
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	await process_frame
	await process_frame
	_overlay = _find(current_scene, "inventory_overlay.gd")
	if not _expect(_overlay != null, "Overlay is instanced in the movement lab"):
		_finish()
		return
	var player := current_scene.get_node_or_null("Player")
	_panel = _overlay.get("_overlay") as Control
	_slots = _overlay.get("_slots")
	_shortcuts = _overlay.get("_shortcuts")
	var bag: RefCounted = _overlay.get("_bag")
	var quickbar: RefCounted = _overlay.get("_quickbar")
	var scroll := _overlay.get("_scroll") as ScrollContainer
	_expect(not _panel.visible, "Inventory starts closed")
	_expect(scroll != null and scroll.follow_focus, "Inventory scroll follows focus")

	# D-pad Down opens; while open it navigates and never closes.
	_press_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(_panel.visible, "D-pad down opens the inventory")
	_expect(root.gui_get_focus_owner() == _slots[0],
		"Opening focuses the first non-empty bag slot")
	_expect((_overlay.get("_detail_name") as Label).text == "Hache",
		"Focus feeds the details column without hover")
	_press_pad(JOY_BUTTON_DPAD_RIGHT)
	await process_frame
	_expect(root.gui_get_focus_owner() == _slots[1],
		"D-pad right moves one bag cell")
	_expect((_overlay.get("_detail_name") as Label).text == "Pioche",
		"Details follow the focused cell")
	_press_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(_panel.visible and root.gui_get_focus_owner() == _slots[6],
		"D-pad down navigates the open grid instead of closing it")
	_expect((_overlay.get("_detail_name") as Label).text == "Bois",
		"Details update again after a vertical move")

	# B is both the back action and the crouch action; here it must only return.
	_press_pad(JOY_BUTTON_B)
	await process_frame
	_expect(not _panel.visible, "B closes the inventory")

	# Reopening remembers the last focused bag cell.
	_press_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(_panel.visible and root.gui_get_focus_owner() == _slots[6],
		"Reopening remembers the last focused bag cell")

	# A move can be cancelled by B without closing the panel.
	_slots[0].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_Y)
	await process_frame
	_expect(not (_overlay.get("_move_source") as Dictionary).is_empty(),
		"Y starts a move from the focused stack")
	_press_pad(JOY_BUTTON_B)
	await process_frame
	_expect(_panel.visible and (_overlay.get("_move_source") as Dictionary).is_empty(),
		"B cancels the pending move before closing")
	_expect(not bool(_overlay.get("_b_armed")),
		"B cancelling a move is not armed to close on release")

	# Move axe from bag slot 0 to the empty bag slot 10.
	_slots[0].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_Y)
	await process_frame
	_press_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_press_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(root.gui_get_focus_owner() == _slots[10],
		"The move flow navigates from the source to the destination")
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect(bag.call("slot", 0).is_empty() and bag.call("slot", 10).get("item_id", "") == "lab_axe",
		"A moves the axe into the destination cell")
	_expect(root.gui_get_focus_owner() == _slots[10]
		and (_overlay.get("_detail_name") as Label).text == "Hache",
		"Focus and details follow the destination")

	# Assign the bandage from bag slot 2 to quickbar slot 5 through the same flow.
	_slots[2].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_Y)
	await process_frame
	for step in 4:
		_press_pad(JOY_BUTTON_DPAD_DOWN)
		await process_frame
	for step in 3:
		_press_pad(JOY_BUTTON_DPAD_RIGHT)
		await process_frame
	_expect(root.gui_get_focus_owner() == _shortcuts[5],
		"D-pad reaches the quickbar cells")
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect(quickbar.call("resolve", 5).get("item_id", "") == "lab_bandage",
		"A assigns the focused bag stack to the destination shortcut")
	_expect(quickbar.call("resolve", 3).is_empty(),
		"Assigning the only bandage moves its shortcut instead of duplicating it")

	# X drops the focused stack through the existing world transaction.
	var instance_id := int(bag.call("slot", 6).get("instance_id", 0))
	var original_world: Node = _overlay.get("_world")
	var fake := FakeWorld.new()
	current_scene.add_child(fake)
	_overlay.set("_world", fake)
	_slots[6].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_X)
	await process_frame
	_expect(fake.dropped.has(instance_id),
		"X requests the world drop for the focused stack")
	_expect(_panel.visible, "Dropping does not close the inventory")
	_overlay.set("_world", original_world)
	fake.queue_free()

	await _check_context_controls(bag, quickbar)
	await _check_b_release_no_crouch(player)
	_finish()


func _check_b_release_no_crouch(player: Node) -> void:
	_expect(_panel.visible, "Inventory is open for the B-release check")
	_pad_down(JOY_BUTTON_B)
	await process_frame
	_expect(_panel.visible and bool(_overlay.get("_b_armed")),
		"A B press arms back without closing while B is still held")
	_pad_up(JOY_BUTTON_B)
	await process_frame
	_expect(not _panel.visible, "The armed B release closes the inventory")
	await physics_frame
	await physics_frame
	_expect(not Input.is_action_pressed(&"crouch"),
		"The back B does not remain held after the inventory closes")
	_expect(player == null or (not bool(player.get("_crouch_requested"))
		and not bool(player.get("_crouch_held"))),
		"Closing on B release leaves no crouch intent in the controller")


func _check_context_controls(bag: RefCounted, _quickbar: RefCounted) -> void:
	var context: Array = _overlay.get("_context_controls")
	_expect(context.size() >= 7, "Context controls are built")
	_slots[2].grab_focus()
	await process_frame
	for step in 5:
		_press_pad(JOY_BUTTON_DPAD_DOWN)
		await process_frame
	_expect(root.gui_get_focus_owner() == context[0],
		"D-pad leaves the quickbar for the focusable context controls")
	_press_pad(JOY_BUTTON_DPAD_UP)
	await process_frame
	_expect(root.gui_get_focus_owner() == _shortcuts[0],
		"D-pad up returns from the context controls to the quickbar")
	_press_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(root.gui_get_focus_owner() == context[0],
		"D-pad returns to the context controls")

	# Multi mode and select-all are ordinary buttons reached with A.
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect(bool(_overlay.get("_multi_select")), "A toggles multi-selection from its context button")
	_slots[1].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_slots[2].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect((_overlay.get("_selection") as Array).size() == 2,
		"A adds two bag stacks to the multi-selection")
	context[0].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect(not bool(_overlay.get("_multi_select"))
		and (_overlay.get("_selection") as Array).size() == 1,
		"Turning multi-selection off keeps one stack")
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect(bool(_overlay.get("_multi_select")), "The same context button re-enters multi-selection")
	context[1].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect((_overlay.get("_selection") as Array).size() > 2,
		"The context TOUT button selects every non-empty stack")
	context[2].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect((_overlay.get("_selection") as Array).is_empty(),
		"The context EFFACER button clears the selection")

	# Split uses the existing transfer_to transaction and a fresh identity.
	_slots[2].grab_focus()
	await process_frame
	context[4].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect(int(_overlay.get("_split_quantity")) == 2,
		"The context + button raises the split quantity")
	context[5].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect(bag.call("slot", 2).get("quantity") == 3 and bag.call("slot", 0).get("quantity") == 2,
		"The context DIVISER button splits the focused stack")
	_expect(bag.call("slot", 0).get("instance_id") != bag.call("slot", 2).get("instance_id"),
		"The split stack receives a distinct identity")

	# Container transfer reuses transfer_group_to through an optional target.
	var catalog = _overlay.get("_catalog")
	var crate := Bag.new()
	_expect(crate.configure(catalog, 4, 30000) == OK, "Transfer container configured")
	_expect(not (_overlay.get("_transfer_button") as Button).visible,
		"No transfer control is shown without an available container")
	_overlay.call("set_transfer_container", crate)
	context[0].grab_focus()
	await process_frame
	if not bool(_overlay.get("_multi_select")):
		_press_pad(JOY_BUTTON_A)
		await process_frame
	_slots[1].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_slots[3].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	var transfer_button := _overlay.get("_transfer_button") as Button
	_expect(transfer_button != null and transfer_button.visible,
		"Supplying a container reveals the focusable transfer control")
	transfer_button.grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect(bag.call("find_instance", 2) < 0 and bag.call("find_instance", 4) < 0,
		"The transfer removes the selected stacks from the bag")
	_expect(not crate.call("slot", 0).is_empty() and not crate.call("slot", 1).is_empty(),
		"The transfer lands both stacks in the target container")

	# Multi-drop goes through one existing world transaction per stack.
	var wood_id := int(bag.call("slot", 6).get("instance_id", 0))
	var stone_id := int(bag.call("slot", 7).get("instance_id", 0))
	_slots[6].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_slots[7].grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	var original_world: Node = _overlay.get("_world")
	var fake := FakeWorld.new()
	current_scene.add_child(fake)
	_overlay.set("_world", fake)
	var drop_button := _overlay.get("_drop_selection_button") as Button
	drop_button.grab_focus()
	await process_frame
	_press_pad(JOY_BUTTON_A)
	await process_frame
	_expect(fake.dropped.has(wood_id) and fake.dropped.has(stone_id),
		"The context drop button requests every selected stack")
	_overlay.set("_world", original_world)
	fake.queue_free()


func _press_pad(button: JoyButton) -> void:
	_pad_down(button)
	_pad_up(button)


func _pad_down(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)


func _pad_up(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = false
	root.push_input(event)


func _find(node: Node, suffix: String) -> Node:
	var script := node.get_script() as Script
	if script != null and script.resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found := _find(child, suffix)
		if found != null:
			return found
	return null


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
	return condition


func _finish() -> void:
	print("Inventory pad: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
