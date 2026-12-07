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
		quit(1)
		return
	var multi: Button = lab.get("_multi")
	var buttons: Array = lab.get("_bag_buttons")
	var quick_buttons: Array = lab.get("_quick_buttons")
	var amount: SpinBox = lab.get("_split_amount")
	var split: Button = lab.get("_split_button")
	var original_weight := bag.weight_grams()
	multi.button_pressed = true
	buttons[0].pressed.emit()
	buttons[2].pressed.emit()
	_expect(lab.get("_selection") == [1, 3], "Non-adjacent selection")
	_expect(split.disabled, "Multiple stacks cannot be split together")
	quick_buttons[5].pressed.emit()
	_expect(bar.resolve(5).is_empty(), "Multiple selection cannot bind a shortcut")
	buttons[0].pressed.emit()
	_expect(lab.get("_selection") == [3], "Click removes one selected stack")
	_expect(not split.disabled, "Single stack can be split")
	amount.value = 2
	split.pressed.emit()
	_expect(bag.slot(2).get("quantity") == 3, "Original retains three bandages")
	_expect(bag.slot(8).get("quantity") == 2 and bag.find_instance(9) == 8, "New stack has distinct identity")
	_expect(bar.resolve(3).get("quantity") == 3, "Shortcut follows original stack")
	_expect(bag.weight_grams() == original_weight, "Split preserves weight")
	lab.call("_select_all")
	_expect(lab.get("_selection").size() == 9, "Select all excludes empty slots")
	multi.button_pressed = false
	_expect(lab.get("_selection").size() == 1, "Leaving multiple mode keeps one stack")
	lab.call("_clear_selection")
	_expect(lab.get("_selection").is_empty() and split.disabled, "Clear removes selection")
	lab.call("_reset_lab")
	_expect(lab.get("_selection").is_empty() and not multi.button_pressed, "Reset clears selection and mode")
	lab.queue_free()
	print("Inventory selection: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
