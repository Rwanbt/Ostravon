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

	# Digit 3 addresses slot 3: the axe comes out and the firearm is stowed.
	_press(KEY_3)
	await process_frame
	_expect(equipment.call("active_tool").get("item_id", "") == "lab_axe",
		"Key 3 equips the axe held in slot 3")
	_expect(not weapon.equipped, "Equipping the axe stows the firearm")
	_expect(overlay.call("_active_highlight") == 2, "The strip lights slot 3")
	_expect(view != null and view.visible, "The tool view follows the axe")

	# Digit 6 addresses slot 6, it does not walk through the tools.
	_press(KEY_6)
	await process_frame
	_expect(equipment.call("active_tool").get("item_id", "") == "lab_pickaxe",
		"Key 6 equips the pickaxe held in slot 6")
	_expect(overlay.call("_active_highlight") == 5, "The strip lights slot 6")

	# Digit 1 addresses slot 1: the firearm wins and the tool is gone.
	_press(KEY_1)
	await process_frame
	_expect(weapon.equipped, "Key 1 carries the firearm")
	_expect(equipment.call("active_tool").is_empty(), "The firearm replaces the tool")
	_expect(overlay.call("_active_highlight") == 0, "The strip lights slot 1")

	# A rapid change must end in one state too.
	_press(KEY_3)
	_press(KEY_1)
	await process_frame
	_expect(weapon.equipped and equipment.call("active_tool").is_empty(),
		"A rapid weapon/tool/weapon sequence leaves one state")

	# 0 frees the hands.
	_press(KEY_0)
	await process_frame
	_expect(not weapon.equipped, "0 stows the firearm")
	_expect(overlay.call("_active_highlight") == -1, "Free hands light no cell")

	_check_model_sizes()
	_finish()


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
