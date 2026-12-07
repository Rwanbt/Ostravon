extends SceneTree

const LabScene = preload("res://labs/inventory_lab/inventory_lab.tscn")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var lab := LabScene.instantiate()
	root.add_child(lab)
	var bag: Bag = lab.get("_bag")
	var bar: Quickbar = lab.get("_quickbar")
	if bag == null or bar == null:
		quit(1)
		return
	var weight := bag.weight_grams()
	var data: Dictionary = lab.call("drag_payload", false, 0)
	lab.call("drop_slot", false, 8, data)
	_expect(bag.find_instance(1) == 8 and bar.resolve(0).get("instance_id") == 1, "Move preserves binding")
	lab.call("drop_slot", false, 9, data)
	_expect(bag.find_instance(1) == 8, "Stale payload ignored")
	data = lab.call("drag_payload", false, 2)
	lab.call("drop_slot", true, 0, data)
	_expect(bar.resolve(0).get("instance_id") == 1, "Incompatible binding refused")
	lab.call("drop_slot", true, 5, data)
	_expect(bar.resolve(5).get("instance_id") == 3, "Compatible binding accepted")
	var multi: Button = lab.get("_multi")
	var buttons: Array = lab.get("_bag_buttons")
	multi.button_pressed = true
	buttons[1].pressed.emit()
	buttons[2].pressed.emit()
	data = lab.call("drag_payload", false, 1)
	lab.call("drop_slot", false, 15, data)
	_expect(bag.find_instance(2) == 1 and bag.find_instance(3) == 2, "Group overflow leaves both items")
	lab.call("drop_slot", false, 9, data)
	_expect(bag.find_instance(2) == 9 and bag.find_instance(3) == 10, "Group moves to free range")
	_expect(bag.weight_grams() == weight, "All operations preserve weight")
	lab.call("_reset_lab")
	_expect(not lab.call("can_drop_slot", false, 11, data), "Previous generation rejected")
	lab.queue_free()
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
