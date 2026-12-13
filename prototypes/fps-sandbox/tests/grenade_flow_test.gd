extends SceneTree

## Grenade contract: the two grenades start in the bag (never bound to a
## shortcut cell), a dedicated key draws one into the hand, and the throw
## consumes exactly that stack.

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func() -> void:
		push_error("Grenade flow test timed out.")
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
	var bag: RefCounted = overlay.get("_bag")
	var quickbar: RefCounted = overlay.get("_quickbar")
	_expect(_has_grenade(bag, "lab_frag_grenade"), "The HE-FRAG grenade starts in the bag")
	_expect(_has_grenade(bag, "lab_smoke_grenade"), "The smoke grenade starts in the bag")
	var bound := false
	for index in range(6):
		var stack: Dictionary = quickbar.call("resolve", index)
		if stack.get("item_id", "") in ["lab_frag_grenade", "lab_smoke_grenade"]:
			bound = true
	_expect(not bound, "No grenade occupies a shortcut cell")
	_expect(not overlay.call("_grenade_held"), "No grenade is held at start")

	var camera := current_scene.get_node("Player/ViewPivot/FirstPersonCamera") as Camera3D
	camera.make_current()

	var draw := InputEventAction.new()
	draw.action = "grenade"
	draw.pressed = true
	overlay.call("_input", draw)
	await process_frame
	_expect(overlay.call("_grenade_held"), "The grenade key draws a grenade")
	var held: Dictionary = overlay.get("_grenades").call("held")
	_expect(str(held.get("item_id", "")) == "lab_frag_grenade",
		"The first bag grenade is the one drawn")

	var fire := InputEventAction.new()
	fire.action = "fire"
	fire.pressed = true
	await create_timer(0.45).timeout
	overlay.call("_input", fire)
	_expect(overlay.call("_grenade_held"), "The windup retains the item")
	await create_timer(0.63).timeout
	_expect(current_scene.has_node("LabThrow"), "Release creates a world object")
	await process_frame
	_expect(not overlay.call("_grenade_held"), "Throwing releases the grenade")
	_expect(not _has_grenade(bag, "lab_frag_grenade"), "The thrown stack left the bag")
	_expect(_has_grenade(bag, "lab_smoke_grenade"), "The other grenade is untouched")

	var redraw := InputEventAction.new()
	redraw.action = "grenade"
	redraw.pressed = true
	overlay.call("_input", redraw)
	await process_frame
	_expect(overlay.get("_grenades").call("held").get("item_id", "") == "lab_smoke_grenade",
		"The next key press draws the remaining grenade")

	var holster := InputEventAction.new()
	holster.action = "holster_weapon"
	holster.pressed = true
	overlay.call("_input", holster)
	await process_frame
	_expect(not overlay.call("_grenade_held"), "The holster key puts the grenade back")
	_finish()


func _has_grenade(bag: RefCounted, item_id: String) -> bool:
	for index in range(bag.call("capacity")):
		var stack: Dictionary = bag.call("slot", index)
		if not stack.is_empty() and str(stack.get("item_id", "")) == item_id:
			return true
	return false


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
	print("Grenade flow: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
