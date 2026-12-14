extends SceneTree

## Equipment coherence driven by real key presses, the way a player produces
## them: the digits address the strip slots, the three states stay exclusive and
## the views follow the state instead of a stale assignment.

const ItemModels = preload("res://systems/inventory/item_models.gd")

const AXE_HEIGHT := 0.72
const PICKAXE_HEIGHT := 0.82

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		push_error("Equipment flow test timed out.")
		quit(1))
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	await physics_frame
	await physics_frame
	var overlay := _find(current_scene, "inventory_overlay.gd")
	_expect(overlay != null, "Overlay is instanced")
	if overlay == null:
		_finish()
		return
	var weapon: Node = overlay.get("_weapon")
	var equipment: RefCounted = overlay.get("_equipment")
	var view: Node3D = overlay.get("_view")

	# Digit 6 addresses slot 3: the axe comes out and the firearm is stowed.
	_press(KEY_6)
	await process_frame
	_expect(equipment.call("active_tool").get("item_id", "") == "lab_axe",
		"Key 6 equips the axe held in slot 3")
	_expect(not weapon.equipped, "Equipping the axe stows the firearm")
	_expect(overlay.call("_active_highlight") == 5, "The strip lights the axe cell (key 6)")
	_expect(view != null and view.visible, "The tool view follows the axe")

	# Digit 9 addresses slot 6, it does not walk through the tools.
	_press(KEY_9)
	await process_frame
	_expect(equipment.call("active_tool").get("item_id", "") == "lab_pickaxe",
		"Key 9 equips the pickaxe held in slot 6")
	_expect(overlay.call("_active_highlight") == 8, "The strip lights the pickaxe cell (key 9)")

	# Weapon digit 1 selects the pistol: the firearm wins and the tool is gone.
	_press(KEY_1)
	await process_frame
	_expect(weapon.equipped, "Key 1 carries the firearm")
	_expect(equipment.call("active_tool").is_empty(), "The firearm replaces the tool")
	_expect(overlay.call("_active_highlight") == 0, "The strip lights slot 1")

	# A rapid change must end in one state too.
	_press(KEY_6)
	_press(KEY_1)
	await process_frame
	_expect(weapon.equipped and equipment.call("active_tool").is_empty(),
		"A rapid weapon/tool/weapon sequence leaves one state")

	# The sniper now owns its own universal cell instead of hiding the axe cell.
	_press(KEY_3)
	await process_frame
	_expect(weapon.equipped and weapon.current_slot == GunplayWeapon.Slot.SNIPER,
		"Weapon key 3 selects the sniper")
	_expect(overlay.call("_active_highlight") == 2, "The sniper lights its own cell")
	_press(KEY_2)
	await process_frame
	_expect(weapon.current_slot == GunplayWeapon.Slot.SMG, "Weapon key 2 selects the secondary")
	# Keys 4-5 are free cells in the new default layout: they change nothing.
	_press(KEY_4)
	await process_frame
	_expect(weapon.equipped and weapon.current_slot == GunplayWeapon.Slot.SMG
		and equipment.call("active_tool").is_empty(),
		"An empty universal cell changes no equipment")
	var pause := overlay.get("_pause") as PauseMenu
	pause.open()
	_press(KEY_6)
	await process_frame
	_expect(weapon.equipped and weapon.current_slot == GunplayWeapon.Slot.SMG,
		"Quickbar cannot equip a tool through the pause menu")
	pause.resume()
	var preferences := root.get_node("Preferences") as PlayerPreferences
	var remap := InputEventKey.new()
	remap.physical_keycode = KEY_6
	_expect(preferences.rebind(&"weapon_slot_3", remap) == &"inventory_quickbar_3",
		"Remapping sniper to the axe key swaps the bindings")
	_expect(overlay.call("_quickbar_caption", 5) == "3", "Inventory label follows the remap")
	var hud: Node = overlay.get("_hud")
	_expect(hud.get("_captions")[5].text == "3", "In-game label follows the remap")
	_press(KEY_3)
	await process_frame
	_expect(equipment.call("active_tool").get("item_id", "") == "lab_axe",
		"Remapped axe follows its new physical key")
	_press(KEY_6)
	await process_frame
	_expect(weapon.equipped and weapon.current_slot == GunplayWeapon.Slot.SNIPER
		and equipment.call("active_tool").is_empty(), "Remapped sniper replaces the tool")
	preferences.reset_controls()
	InputBindings.apply_custom({"keyboard_mouse": {"weapon_slot_3": [{"key": int(KEY_6)}]}})
	_expect(InputBindings.primary_event(&"weapon_slot_3").physical_keycode == KEY_6
		and InputBindings.primary_event(&"inventory_quickbar_3") == null,
		"An existing saved weapon binding retains ownership of a new quickbar default")
	preferences.reset_controls()

	# 0 frees the hands.
	_press(KEY_0)
	await process_frame
	_expect(not weapon.equipped, "0 stows the firearm")
	_expect(overlay.call("_active_highlight") == -1, "Free hands light no cell")

	await _check_gamepad_camera(overlay, weapon)
	_check_model_sizes()
	_finish()


func _check_gamepad_camera(overlay: Node, weapon: Node) -> void:
	var presentation := weapon.get_parent().get_node("Presentation") as FpsPresentation
	var panel := overlay.get("_overlay") as Control
	var pause := overlay.get("_pause") as PauseMenu
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	_press_pad(JOY_BUTTON_BACK)
	await process_frame
	_expect(presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON and not panel.visible,
		"Select changes the actual camera without opening inventory")
	_press_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(panel.visible and presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON,
		"D-pad down opens inventory without changing the camera")
	var slots: Array = overlay.get("_slots")
	_expect(root.gui_get_focus_owner() == slots[0],
		"Opening inventory seeds focus on the first bag slot")
	_press_pad(JOY_BUTTON_BACK)
	await process_frame
	_expect(panel.visible and presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON,
		"Camera action is blocked while inventory is open")
	_press_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(panel.visible and root.gui_get_focus_owner() == slots[5],
		"D-pad down navigates the open grid instead of closing it")
	_press_pad(JOY_BUTTON_B)
	await process_frame
	_expect(not panel.visible, "B returns from the inventory")
	_press_pad(JOY_BUTTON_BACK)
	await process_frame
	_expect(presentation.get_camera_view() == FpsPresentation.CameraView.FIRST_PERSON,
		"Select switches back to first person after closing inventory")
	pause.open()
	await process_frame
	var resume_button := pause.get("_resume_button") as Button
	_expect(root.gui_get_focus_owner() == resume_button, "Pause starts with Resume focused")
	_press_pad(JOY_BUTTON_BACK)
	_press_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(not panel.visible and presentation.get_camera_view() == FpsPresentation.CameraView.FIRST_PERSON,
		"Neither action activates while the pause menu is open")
	var focused := root.gui_get_focus_owner() as Button
	_expect(focused != null and focused.text == "Paramètres",
		"D-pad down remains available for pause-menu focus navigation")
	pause.resume()


func _press_pad(button: JoyButton) -> void:
	var down := InputEventJoypadButton.new()
	down.button_index = button
	down.pressed = true
	root.push_input(down)
	var up := InputEventJoypadButton.new()
	up.button_index = button
	root.push_input(up)


# The authored GLB heights, so the hand never carries a rescaled tool.
func _check_model_sizes() -> void:
	for entry: Array in [["lab_axe", AXE_HEIGHT], ["lab_pickaxe", PICKAXE_HEIGHT]]:
		var scene := ItemModels.scene_for(str(entry[0]))
		_expect(scene != null, "%s has an original model" % entry[0])
		if scene == null:
			continue
		var model := scene.instantiate() as Node3D
		current_scene.add_child(model)
		var height := _global_bounds(model).size.y
		_expect(absf(height - float(entry[1])) < 0.02,
			"%s is %d cm tall" % [entry[0], int(float(entry[1]) * 100)])
		model.free()


func _global_bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			var local := (current as MeshInstance3D).get_aabb()
			var global := (current as MeshInstance3D).get_global_transform() * local
			if first:
				box = global
				first = false
			else:
				box = box.merge(global)
		for child in current.get_children():
			stack.append(child)
	return box


func _press(key: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = key
	down.pressed = true
	get_root().push_input(down)
	var up := InputEventKey.new()
	up.physical_keycode = key
	get_root().push_input(up)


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
	print("Equipment flow: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
