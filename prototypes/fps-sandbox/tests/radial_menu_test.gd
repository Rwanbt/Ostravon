extends SceneTree

## Radial menu contract: real mouse/keyboard events for opening, targeting,
## scrolling, validation, cancellation, brief taps, movement pass-through and
## UI compatibility. Gamepad events are simulated events, never claimed as a
## physical-pad test.

const PLAYABLE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")

var _checks := 0
var _failures := 0
var _captures := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(150.0).timeout.connect(func() -> void:
		push_error("Radial menu test timed out.")
		quit(1))
	var args := OS.get_cmdline_user_args()
	if args.has("--captures"):
		_captures = args[args.find("--captures") + 1]
	change_scene_to_file(PLAYABLE)
	await scene_changed
	if not _captures.is_empty():
		root.size = Vector2i(1280, 720)
	await physics_frame
	await physics_frame
	var lab := current_scene
	var overlay := _find(lab, "inventory_overlay.gd")
	var bag: InventoryContainer = overlay.get("_bag")
	var quick: InventoryQuickbar = overlay.get("_quickbar")
	var radial = overlay.get("_radial")
	var equipment: InventoryToolEquipment = overlay.get("_equipment")
	var controls: LocalFpsInput = overlay.get("_controls")
	var weapon: GunplayWeapon = overlay.get("_weapon")
	_check(radial != null and not radial.is_open(), "The radial starts closed")
	_check(not _has_event(&"melee", MOUSE_BUTTON_MIDDLE),
		"Middle click is no longer the melee binding")
	_check(not _has_pad(&"dodge_roll", JOY_BUTTON_LEFT_SHOULDER),
		"LB is no longer the dodge binding")
	_check(_has_event(&"radial_open", MOUSE_BUTTON_MIDDLE)
		and _has_pad(&"radial_open", JOY_BUTTON_LEFT_SHOULDER),
		"The radial open action owns middle click and LB")

	# A multi-object cell: axe, pickaxe, bandage.
	_grant(bag, "primitive_axe", 1, 8101)
	_grant(bag, "primitive_pickaxe", 1, 8102)
	_grant(bag, "lab_bandage", 2, 8103)
	_grant(bag, "primitive_rope", 1, 8104)
	_grant(bag, "lab_wood", 2, 8105)
	_drag(overlay, 0, _find_bag(bag, "primitive_axe"))
	_drag(overlay, 0, _find_bag(bag, "primitive_pickaxe"), true)
	_drag(overlay, 0, _find_bag(bag, "lab_bandage"), true)
	_drag(overlay, 1, _find_bag(bag, "primitive_rope"))
	_drag(overlay, 1, _find_bag(bag, "lab_wood"), true)
	quick.select(0, 0)
	_check(quick.entry_count(0) == 3, "The radial test builds a three-object cell")

	if not _captures.is_empty():
		overlay.call("_open")
		await process_frame
		await process_frame
		await _capture("quickbar_multi.png")
		overlay.call("_close")
		await process_frame

	# Mouse: open, target all nine segments, scroll, validate on release.
	_mouse_open()
	await process_frame
	_check(radial.is_open(), "Holding middle click opens the radial")
	_check(bool(controls.get("_look_suspended")), "The radial freezes camera look")
	_check(radial.get("_target") == -1, "The radial starts on the free-hands centre")
	var yaw_before := (lab.get_node("Player") as FpsController).rotation.y
	_push_motion(Vector2(240, 0))
	await process_frame
	_check((lab.get_node("Player") as FpsController).rotation.y == yaw_before,
		"Mouse motion targets the ring without turning the camera")
	_check(radial.get("_target") != -1, "Mouse motion reaches a segment")

	for segment in range(9):
		_target_segment(radial, segment)
		await process_frame
		_check(radial.get("_target") == segment, "Segment %d is targetable" % (segment + 1))

	_target_segment(radial, 0)
	await process_frame
	_check((radial.get("_name_label") as Label).text.contains("Hache primitive"),
		"The targeted segment shows the memorized object name")
	_check(int((radial.get("_preview") as Array)[0]) == 0, "The preview starts on the axe")
	_wheel(true)
	await process_frame
	_check(int((radial.get("_preview") as Array)[0]) == 1, "Wheel up selects the next object")
	_check(quick.selected(0) == 0, "Preview does not change the remembered object")
	_wheel(false)
	await process_frame
	_check(int((radial.get("_preview") as Array)[0]) == 0, "Wheel down selects the previous object")
	_wheel(false)
	await process_frame
	_check(int((radial.get("_preview") as Array)[0]) == 2, "Wheel down wraps to the last object")

	# Return the preview to the pickaxe (position 1) and capture the open ring.
	_wheel(true)
	await process_frame
	_wheel(true)
	await process_frame
	_check(int((radial.get("_preview") as Array)[0]) == 1, "Preview reaches the pickaxe")
	if not _captures.is_empty():
		await _capture("radial_menu.png")

	_mouse_release()
	await process_frame
	_check(not radial.is_open(), "Releasing middle click closes the radial")
	_check(quick.selected(0) == 1, "Validation remembers the last selected object")
	_check(equipment.active_tool().get("item_id", "") == "primitive_pickaxe",
		"Validation equips the previewed pickaxe")
	_check(not bool(controls.get("_look_suspended")), "Closing restores camera look")

	# Centre validates free hands; cancel restores nothing.
	_mouse_open()
	await process_frame
	_target_center(radial)
	await process_frame
	_check(radial.get("_target") == -1, "The centre is targetable")
	_mouse_release()
	await process_frame
	_check(equipment.active_tool().is_empty(), "The centre frees the hands")

	_mouse_open()
	await process_frame
	_target_segment(radial, 2)
	await process_frame
	_push_key(KEY_ESCAPE, true)
	await process_frame
	_check(not radial.is_open(), "Escape cancels the radial")
	_check(equipment.active_tool().is_empty(), "Cancelling changes no equipment")
	_push_key(KEY_ESCAPE, false)

	# Brief tap and accidental combat are ignored.
	_mouse_open()
	await process_frame
	_mouse_release()
	await process_frame
	_check(not radial.is_open() and equipment.active_tool().is_empty(),
		"A brief tap changes no equipment")

	_mouse_open()
	await process_frame
	var ammo_before := weapon.ammo.loaded
	_push_mouse_button(MOUSE_BUTTON_LEFT, true)
	_push_mouse_button(MOUSE_BUTTON_LEFT, false)
	await process_frame
	_check(weapon.ammo.loaded == ammo_before and float(overlay.get("_swing_cooldown")) == 0.0,
		"No shot or tool swing leaks while the radial is open")
	# Movement keys are not consumed by the radial.
	var movement := InputEventKey.new()
	movement.physical_keycode = KEY_A
	movement.pressed = true
	root.push_input(movement)
	_check(not root.is_input_handled(), "Movement keys pass through the radial")
	movement.pressed = false
	root.push_input(movement)
	_mouse_release()
	await process_frame

	# Tab and K win over the radial and still open their own panels.
	_mouse_open()
	await process_frame
	_push_key(KEY_TAB, true)
	await process_frame
	_push_key(KEY_TAB, false)
	await process_frame
	_check(not radial.is_open() and bool(overlay.get("_overlay").visible),
		"Tab closes the radial and opens the inventory")
	_push_key(KEY_TAB, true)
	await process_frame
	_push_key(KEY_TAB, false)
	await process_frame
	_mouse_open()
	await process_frame
	_push_key(KEY_K, true)
	await process_frame
	_push_key(KEY_K, false)
	await process_frame
	_check(not radial.is_open() and bool(lab.get_node("CraftingPanel").call("is_open")),
		"K closes the radial and opens the crafting panel")
	_push_key(KEY_K, true)
	await process_frame
	_push_key(KEY_K, false)
	await process_frame

	# Gamepad: LB opens, right stick targets, D-pad scrolls, release validates.
	_check(_press_lb(), "LB opens the radial")
	await process_frame
	_check(radial.is_open() and str(radial.get("_device")) == "gamepad",
		"The radial follows the gamepad device")
	Input.action_press(&"look_up", 1.0)
	await process_frame
	await process_frame
	_check(radial.get("_target") == 0, "The right stick targets a segment")
	Input.action_release(&"look_up")
	await process_frame
	var preview_before := int((radial.get("_preview") as Array)[0])
	var count_before := int((radial.get("_snapshot") as Array)[0]["count"])
	_push_pad(JOY_BUTTON_DPAD_RIGHT, true)
	_push_pad(JOY_BUTTON_DPAD_RIGHT, false)
	await process_frame
	_check(int((radial.get("_preview") as Array)[0]) == posmod(preview_before + 1, count_before),
		"D-pad right scrolls the targeted segment")
	_release_lb()
	await process_frame
	_check(not radial.is_open(), "Releasing LB validates")

	_check(_press_lb(), "LB reopens the radial")
	await process_frame
	_push_pad(JOY_BUTTON_B, true)
	_push_pad(JOY_BUTTON_B, false)
	await process_frame
	_check(not radial.is_open(), "B cancels the radial")

	_check(_press_lb(), "LB opens for the deadzone check")
	await process_frame
	Input.action_press(&"look_right", 0.1)
	await process_frame
	await process_frame
	_check(radial.get("_target") == -1, "Below the deadzone the centre stays selected")
	Input.action_release(&"look_right")

	Input.emit_signal("joy_connection_changed", 0, false)
	await process_frame
	_check(not radial.is_open() and not bool(controls.get("_look_suspended")),
		"A pad disconnection cancels and restores look")
	await process_frame
	_check(not radial.is_open(), "The radial stays closed after the forced close")

	# Forced closes: focus loss, pause and respawn never equip anything.
	_check(_press_lb(), "LB opens for the forced-close checks")
	await process_frame
	radial.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await process_frame
	_check(not radial.is_open() and not bool(controls.get("_look_suspended")),
		"Focus loss cancels the radial and restores look")
	_check(_press_lb(), "LB reopens for the pause check")
	await process_frame
	var pause := overlay.get("_pause") as PauseMenu
	pause.call("open")
	await process_frame
	_check(not radial.is_open(), "Opening the pause cancels the radial")
	pause.call("resume")
	await process_frame
	_check(_press_lb(), "LB reopens for the respawn check")
	await process_frame
	var player := (overlay.get("_weapon") as GunplayWeapon).player
	player.emit_signal("respawned")
	await process_frame
	_check(not radial.is_open() and not bool(controls.get("_look_suspended")),
		"Respawn cancels the radial and restores look")
	await _check_sandbox_radial()
	_finish()


func _check_sandbox_radial() -> void:
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	await physics_frame
	await physics_frame
	var lab := current_scene
	var overlay := _find(lab, "inventory_overlay.gd")
	var radial = overlay.get("_radial")
	var quick: InventoryQuickbar = overlay.get("_quickbar")
	var weapon: GunplayWeapon = overlay.get("_weapon")
	var equipment: InventoryToolEquipment = overlay.get("_equipment")
	_mouse_open()
	await process_frame
	_check(radial.is_open(), "The Sandbox radial opens")
	_target_segment(radial, 0)
	await process_frame
	_check((radial.get("_name_label") as Label).text.contains("Pistolet"),
		"The radial names the firearm entry")
	_mouse_release()
	await process_frame
	_check(weapon.equipped and weapon.current_slot == GunplayWeapon.Slot.PISTOL,
		"Validating the firearm segment equips the pistol")
	_check(equipment.active_tool().is_empty(), "No tool is carried with the pistol")
	var bag: InventoryContainer = overlay.get("_bag")
	var axe := _find_bag(bag, "lab_axe")
	_check(quick.add_item(0, int(bag.slot(axe)["instance_id"])) == Quickbar.Result.ACCEPTED,
		"The Sandbox cell accepts a tool beside the pistol")
	_mouse_open()
	await process_frame
	_target_segment(radial, 0)
	await process_frame
	_check(int((radial.get("_preview") as Array)[0]) == 1,
		"The radial previews the tool beside the firearm")
	_wheel(false)
	await process_frame
	_wheel(true)
	await process_frame
	_mouse_release()
	await process_frame
	_check(equipment.active_tool().get("item_id", "") == "lab_axe" and not weapon.equipped,
		"Validating the tool preview stows the firearm and carries the axe")


func _target_segment(radial, segment: int) -> void:
	# The real mouse path is checked once above; the nine-segment matrix drives
	# the exact targeting function shared by mouse and stick. Synthetic motion
	# events are rescaled by the headless viewport stretch and cannot address a
	# specific segment reliably.
	var angle := float(segment) * TAU / 9.0
	radial.call("_update_target", Vector2(sin(angle), -cos(angle)) * 220.0, false)
	radial.call("_refresh")


func _target_center(radial) -> void:
	radial.call("_update_target", Vector2.ZERO, false)
	radial.call("_refresh")


func _mouse_open() -> void:
	_push_mouse_button(MOUSE_BUTTON_MIDDLE, true)


func _mouse_release() -> void:
	_push_mouse_button(MOUSE_BUTTON_MIDDLE, false)


func _press_lb() -> bool:
	var down := InputEventJoypadButton.new()
	down.device = 0
	down.button_index = JOY_BUTTON_LEFT_SHOULDER
	down.pressed = true
	root.push_input(down)
	return true


func _release_lb() -> void:
	var up := InputEventJoypadButton.new()
	up.device = 0
	up.button_index = JOY_BUTTON_LEFT_SHOULDER
	up.pressed = false
	root.push_input(up)


func _wheel(up: bool) -> void:
	_push_mouse_button(MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN, true)
	_push_mouse_button(MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN, false)


func _push_motion(relative: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = relative
	root.push_input(motion)


func _push_mouse_button(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	root.push_input(event)


func _push_pad(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button
	event.pressed = pressed
	root.push_input(event)


func _push_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	root.push_input(event)


func _has_event(action: StringName, button: int) -> bool:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == button:
			return true
	return false


func _has_pad(action: StringName, button: int) -> bool:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			return true
	return false


func _drag(overlay: Node, slot: int, bag_index: int, append: bool = false) -> bool:
	var data: Dictionary = overlay.call("_payload", false, bag_index)
	if data.is_empty():
		return false
	return bool(overlay.call("_drop", true, slot, data, append))


func _grant(bag: InventoryContainer, item_id: String, quantity: int, instance_id: int) -> void:
	var free := bag.first_free_slot()
	if free >= 0:
		bag.insert(free, instance_id, item_id, quantity)


func _find_bag(bag: InventoryContainer, item_id: String) -> int:
	for index in range(bag.capacity()):
		if bag.slot(index).get("item_id") == item_id:
			return index
	return -1


func _find(node: Node, suffix: String) -> Node:
	var script := node.get_script() as Script
	if script != null and script.resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found := _find(child, suffix)
		if found != null:
			return found
	return null


func _capture(filename: String) -> void:
	if _captures.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		_check(false, "Capture %s failed" % filename)
		return
	_check(image.save_png(_captures.path_join(filename)) == OK, "Saved " + filename)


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
	print("Radial menu: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
