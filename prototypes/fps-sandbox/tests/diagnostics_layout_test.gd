extends SceneTree

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for path in ["res://labs/movement_lab/movement_lab.tscn", "res://labs/arena_lab/arena_lab.tscn"]:
		_expect(change_scene_to_file(path) == OK, "Scene loads: " + path)
		await scene_changed
		await _frames()
		var movement := current_scene.get_node("FpsDebugHud")
		var gun := current_scene.get_node("GunplayHud")
		var column: VBoxContainer = movement.diagnostics_column()
		var stats := movement._readout.get_parent() as PanelContainer
		var shots := gun._diagnostics_panel as PanelContainer
		_expect(not stats.visible and not shots.visible, "F4 starts hidden")
		_toggle()
		await _frames()
		_expect(stats.is_visible_in_tree() and shots.is_visible_in_tree(), "F4 opens both panels")
		_expect(gun._stack.get_parent() == column and stats.get_parent() == column,
			"Both diagnostics use a single native column")
		var weapon: GunplayWeapon = gun.weapon
		weapon.shots = 123456
		weapon.hits = 12345
		weapon.total_damage = 123456.0
		weapon.last_impact = {"zone": &"torso", "damage": 123.4, "distance": 123.4, "health": 55.0}
		movement._visual.animation_debug = 1.0
		await _frames()
		_expect(gun._details.text.contains("123456") and gun._details.text.contains("12345")
			and gun._details.text.contains("123.4") and gun._details.text.contains("55 PV"),
			"Long live counters and impact data remain present")
		for resolution in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1152, 648),
				Vector2i(960, 540), Vector2i(800, 600)]:
			root.content_scale_size = resolution
			root.size = resolution
			await _frames()
			var first := stats.get_global_rect()
			var second := shots.get_global_rect()
			var bounds := root.get_visible_rect()
			_expect(is_equal_approx(first.position.x, second.position.x)
				and is_equal_approx(first.size.x, second.size.x),
				"Equal widths and left edges at %s: %s / %s" % [resolution, first, second])
			_expect(first.end.y <= second.position.y and bounds.encloses(first) and bounds.encloses(second),
				"No overlap or overflow at %s" % resolution)
			_expect(second.end.y <= bounds.end.y - 110.0 and first.end.x < bounds.size.x * 0.5,
				"Column leaves centre, right and bottom free at %s" % resolution)
			_expect(gun._details.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
				and gun._details.get_global_rect().size.x <= second.size.x
				and gun._curve.get_global_rect().end.x <= second.end.x + 0.1,
				"Wrapped text and graph fit the shooting panel at %s" % resolution)
		_toggle()
		await _frames()
		_expect(not stats.visible and not shots.visible, "F4 closes both panels")
	print("Diagnostics layout: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(int(_failures > 0))


func _toggle() -> void:
	var event := InputEventAction.new()
	event.action = &"gunplay_statistics"
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	event = InputEventAction.new()
	event.action = &"gunplay_statistics"
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _frames() -> void:
	for index in 8:
		await process_frame


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	print(("PASS: " if condition else "FAIL: ") + message)
	if not condition:
		_failures += 1
