extends SceneTree

## Inventory V2 contract: the panel, the quickbar rules and the in-game HUD stay
## wired in the real movement lab scene, not only in an isolated harness.

const Weapon = preload("res://systems/gunplay/weapon_runtime.gd")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func() -> void:
		push_error("Inventory V2 test timed out.")
		quit(1))
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	await process_frame
	await process_frame
	var overlay := _find_overlay(current_scene)
	_expect(overlay != null, "Overlay is instanced in the movement lab")
	if overlay == null:
		_finish()
		return
	_expect(overlay.get("_initialized") == true, "Overlay initialized")
	var slots: Array = overlay.get("_slots")
	var shortcuts: Array = overlay.get("_shortcuts")
	var hud: Node = overlay.get("_hud")
	_expect(slots.size() == 20, "Bag exposes 20 slots")
	_expect(overlay.call("capacity") == 20, "Default capacity is five by four")
	var grid := slots[0].get_parent() as GridContainer
	_expect(grid != null and grid.columns == 5, "Grid lays out five columns")
	_expect(shortcuts.size() == 6, "Overlay exposes 6 quick slots")
	_expect(hud != null and hud.get("_slots").size() == 6, "HUD exposes 6 slots")
	var quickbar: RefCounted = overlay.get("_quickbar")
	var bag: RefCounted = overlay.get("_bag")
	overlay.call("_select", false, 0)
	_expect(overlay.get("_detail_values")[0].text == "Outil", "Details show the category")
	_expect(overlay.get("_detail_values")[1].text == "1,2 kg", "Details show the unit weight")
	_expect(overlay.get("_detail_values")[2].text == "1", "Details show the quantity")
	_expect(overlay.get("_detail_values")[3].text == "1,2 kg", "Details show the stack weight")
	overlay.call("_hover", false, 2)
	_expect(overlay.get("_detail_values")[0].text == "Soin", "Hover takes over the details")
	_expect(overlay.get("_detail_values")[2].text == "5", "Hover shows the hovered quantity")
	overlay.call("_unhover", false, 2)
	_expect(overlay.get("_detail_values")[0].text == "Outil", "Leaving restores the selection")
	# A click equips what a cell holds; giving an item to a cell stays a drag.
	var weapon: Node = overlay.get("_weapon")
	var equipment: RefCounted = overlay.get("_equipment")
	overlay.call("_select", true, 2)
	_expect(equipment.call("active_tool").get("item_id", "") == "lab_axe",
		"Clicking a tool cell carries the tool")
	_expect(overlay.call("_active_highlight") == 2, "The carried tool lights its cell")
	_expect(not weapon.equipped, "Carrying a tool stows the firearm")
	overlay.call("_select", true, 2)
	_expect(equipment.call("active_tool").is_empty(), "Second press frees the hands")
	_expect(overlay.call("_active_highlight") == -1, "Nothing is active with free hands")
	# The tool key walks the bound tools, then frees the hands, then starts over.
	overlay.call("_cycle_tool")
	_expect(equipment.call("active_tool").get("item_id", "") == "lab_axe",
		"The tool key equips the first bound tool")
	overlay.call("_cycle_tool")
	_expect(equipment.call("active_tool").get("item_id", "") == "lab_pickaxe",
		"The tool key walks to the next bound tool")
	overlay.call("_cycle_tool")
	_expect(equipment.call("active_tool").is_empty(),
		"The tool key frees the hands after the last tool")
	overlay.call("_cycle_tool")
	_expect(equipment.call("active_tool").get("item_id", "") == "lab_axe",
		"The tool key starts over from the first tool")
	overlay.call("_hands_free")
	_expect(equipment.call("active_tool").is_empty(), "Freeing the hands clears the tool")
	var payload := {"quick": false, "index": 0, "id": int(bag.slot(0)["instance_id"])}
	overlay.call("_drop", true, 2, payload)
	_expect(overlay.get("_active") == 2, "Active slot follows a successful assignment")
	_expect(quickbar.call("resolve", 2)["item_id"] == "lab_axe", "Tool slot accepts the axe")
	# The weapon block owns the ammo readout; the strip must not repeat it.
	_expect(hud.get("_quantities")[0] == "", "HUD does not repeat the pistol ammo")
	_expect(bag.call("weight_grams") > 0, "Bag weight is reported")
	var backdrop: Node = overlay.get("_drop_zone")
	_expect(backdrop != null
		and backdrop.get_script().resource_path.ends_with("inventory_drop_zone.gd"),
		"The outside-the-panel surface stays the drop target")
	# One active cell: the carried weapon wins over the last assignment.
	_expect(overlay.call("_active_highlight") == 2,
		"The assigned cell is active while no weapon is carried")
	weapon.equipped = true
	weapon.current_slot = Weapon.Slot.SMG
	_expect(overlay.call("_active_highlight") == 1,
		"The carried weapon takes over the active cell")
	weapon.equipped = false
	weapon.current_slot = Weapon.Slot.PISTOL
	_expect(overlay.call("_active_highlight") == 2,
		"Holstering returns the assignment highlight")
	overlay.call("_open")
	_expect(overlay.get("_overlay").visible, "Opening shows the panel")
	_expect(hud.get("_suspended") == true, "Opening suspends the HUD")
	overlay.call("_close")
	_expect(not overlay.get("_overlay").visible, "Closing hides the panel")
	_expect(hud.get("_suspended") == false, "Closing restores the HUD")
	# A second instance proves the grid capacity is configurable end to end.
	var tuned: CanvasLayer = overlay.get_script().new()
	tuned.setup(overlay.get("_controls"), overlay.get("_pause"), overlay.get("_calibration"),
		overlay.get("_weapon"), overlay.get("_world"), overlay.get("_catalog_source"), 3, 2)
	current_scene.add_child(tuned)
	await process_frame
	_expect(tuned.get("_slots").size() == 6, "Configured grid builds six slots")
	_expect(tuned.call("capacity") == 6, "Configured capacity is three by two")
	_expect(tuned.get("_bag").call("capacity") == 6, "Bag follows the configured capacity")
	tuned.free()
	_finish()


func _find_overlay(node: Node) -> Node:
	var script := node.get_script() as Script
	if script != null and script.resource_path.ends_with("inventory_overlay.gd"):
		return node
	for child in node.get_children():
		var found := _find_overlay(child)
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
	print("Inventory V2: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
