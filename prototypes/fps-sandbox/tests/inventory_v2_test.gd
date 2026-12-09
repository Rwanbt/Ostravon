extends SceneTree

## Inventory V2 contract: the panel, the quickbar rules and the in-game HUD stay
## wired in the real movement lab scene, not only in an isolated harness.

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
	_expect(slots.size() == 16, "Bag exposes 16 slots")
	_expect(shortcuts.size() == 6, "Overlay exposes 6 quick slots")
	_expect(hud != null and hud.get("_slots").size() == 6, "HUD exposes 6 slots")
	var quickbar: RefCounted = overlay.get("_quickbar")
	overlay.call("_select", false, 0)
	overlay.call("_select", true, 2)
	_expect(not quickbar.call("resolve", 2).is_empty(), "Tool slot accepts the axe")
	_expect(overlay.get("_active") == 2, "Active slot follows a successful assignment")
	overlay.call("_select", false, 2)
	overlay.call("_select", true, 2)
	_expect(quickbar.call("resolve", 2)["item_id"] == "lab_axe", "Tool slot refuses a bandage")
	_expect(overlay.get("_active") == 2, "Refused assignment keeps the active slot")
	var weapon: Node = overlay.get("_weapon")
	_expect(hud.get("_quantities")[0] == str(weapon.call("ammo_for", 0).loaded),
		"HUD shows the pistol ammo")
	_expect(overlay.get("_bag").call("weight_grams") > 0, "Bag weight is reported")
	overlay.call("_open")
	_expect(overlay.get("_overlay").visible, "Opening shows the panel")
	_expect(hud.get("_suspended") == true, "Opening suspends the HUD")
	overlay.call("_close")
	_expect(not overlay.get("_overlay").visible, "Closing hides the panel")
	_expect(hud.get("_suspended") == false, "Closing restores the HUD")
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
