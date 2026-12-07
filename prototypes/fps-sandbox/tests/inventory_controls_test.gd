extends SceneTree

const LabScene = preload("res://labs/inventory_lab/inventory_lab.tscn")
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var lab := LabScene.instantiate()
	root.add_child(lab)
	if not lab.has_method("select_modified") or lab.get("_bag") == null:
		push_error("FAIL: Inventory lab did not initialize")
		lab.queue_free()
		quit(1)
		return
	lab.call("select_modified", 0, false)
	lab.call("select_modified", 3, true)
	_expect(lab.get("_selection") == [1, 2, 3, 4], "Range includes intermediate occupied slots")
	lab.call("select_modified", 1, false)
	_expect(lab.get("_selection") == [1, 3, 4], "Toggle removes an individual item")
	var controls: Node = lab.get_child(lab.get_child_count() - 1)
	var replacement := InputEventKey.new()
	replacement.keycode = KEY_F
	replacement.device = -1
	_expect(controls.call("rebind_action", &"inventory_context", replacement), "Context action can be rebound")
	_expect(InputMap.action_has_event(&"inventory_context", replacement), "New binding registered")
	var joy_retained := false
	for event: InputEvent in InputMap.action_get_events(&"inventory_context"):
		if event is InputEventJoypadButton:
			joy_retained = true
	_expect(joy_retained, "Keyboard change preserves controller mapping")
	_expect(not controls.call("rebind_action", &"inventory_split", replacement), "Conflicting binding refused")
	controls.call("_restore")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	_expect(InputMap.action_has_event(&"inventory_context", mouse), "Restore returns context default")
	lab.queue_free()
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
