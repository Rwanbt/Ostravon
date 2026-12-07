extends SceneTree

const LabScene = preload("res://labs/inventory_lab/inventory_lab.tscn")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var lab := LabScene.instantiate()
	root.add_child(lab)
	var bag: Bag = lab.get("_bag")
	var bar: Quickbar = lab.get("_quickbar")
	if bag == null or bar == null:
		_expect(false, "Lab initializes both inventory systems")
		quit(1)
		return
	_expect(bag.capacity() == 16, "Lab uses the configured bag")
	_expect(bag.weight_grams() == 7070, "Seeded inventory weight")
	var buttons: Array = lab.get("_bag_buttons")
	var quick_buttons: Array = lab.get("_quick_buttons")
	_expect(buttons.size() == 16 and quick_buttons.size() == 6, "All slots represented")
	_expect(bar.resolve(0).get("instance_id") == 1 and bar.resolve(4).get("instance_id") == 4,
		"Initial bindings match fixtures")
	buttons[2].pressed.emit()
	quick_buttons[0].pressed.emit()
	_expect(bar.resolve(0).get("instance_id") == 1, "UI rejects medical item in weapon slot")
	quick_buttons[5].pressed.emit()
	_expect(bar.resolve(5).get("instance_id") == 3 and bar.resolve(3).is_empty(),
		"UI reassigns medical item to free slot")
	_expect(bag.weight_grams() == 7070, "UI assignment does not change inventory weight")
	lab.call("_reset_lab")
	bar = lab.get("_quickbar")
	_expect(bar.resolve(3).get("instance_id") == 3 and bar.resolve(5).is_empty(), "Reset restores bindings")
	lab.queue_free()
	print("Inventory lab: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
