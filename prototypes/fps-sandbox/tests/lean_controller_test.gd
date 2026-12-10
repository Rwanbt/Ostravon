extends SceneTree

var _checks := 0
var _failed := 0
var _body: FpsController

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])

func _frames(count: int) -> void:
	for frame in count:
		await physics_frame

func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	wall.add_child(collision)
	root.add_child(wall)
	wall.position = at
	return wall

func _run() -> void:
	create_timer(30.0).timeout.connect(func(): quit(1))
	var gestures := LeanInput.new()
	gestures.press_shoulder()
	gestures.advance_shoulder(0.1, 0.25, false)
	_expect(gestures.release_shoulder(), "Short press swaps shoulder")
	gestures.press_shoulder()
	gestures.advance_shoulder(0.3, 0.25, false)
	_expect(gestures.manual_side(false, false, false, -1, false) == -1 and not gestures.release_shoulder(), "Long press leans to active shoulder without swapping")
	gestures.toggle_direction(1)
	_expect(gestures.manual_side(false, false, false, -1, true) == 1, "Directional toggle wins over shoulder")
	gestures.toggle_context()
	_expect(gestures.manual_side(false, false, false, -1, true) == -1, "Context toggle follows selected shoulder")
	_expect(gestures.update_auto(1, 0.05, 0.12) == 0 and gestures.update_auto(1, 0.08, 0.12) == 1, "Automatic detection respects delay")
	gestures.reset()
	_expect(gestures.auto_side == 0 and gestures.manual_side(false, false, false, 1, true) == 0, "Suspension clears every gesture")
	_box(Vector3(0, -0.5, 0), Vector3(15, 1, 15))
	_body = load("res://player/fps_player.tscn").instantiate() as FpsController
	root.add_child(_body)
	_body.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	await _frames(20)
	_body.lean.set_intent(1)
	await _frames(15)
	_expect(_body.is_on_floor() and _body.lean.amount > 0.95 and _body.lean.offset() > 0.23, "Free standing lean reaches calibrated right offset")
	var state := _body.capture_network_motion()
	_body.lean.reset()
	_body.restore_network_motion(state)
	_expect(_body.lean.amount > 0.95, "Motion snapshot restores lean")
	var wall := _box(Vector3(0.52, 1.0, 0), Vector3(0.20, 2.0, 3.0))
	await _frames(12)
	_expect(_body.lean.amount < 0.97 and _body.lean.amount >= 0.0, "Wall clamps the physical lean (%.3f)" % _body.lean.amount)
	wall.queue_free()
	_body.lean.set_intent(0)
	await _frames(15)
	_expect(is_zero_approx(_body.lean.amount), "Releasing returns to neutral")
	_body.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	await _frames(20)
	wall = _box(_body.global_position + Vector3(-0.3, 1.0, -0.62), Vector3(0.70, 2.0, 0.15))
	await _frames(5)
	_expect(_body.lean.auto_candidate(_body, 0.65, 1, false, 0) == 1, "Automatic lean finds free right edge of cover")
	_expect(_body.lean.auto_candidate(_body, 0.65, -1, true, 0) == 1, "Smart mode can choose opposite free edge")
	wall.queue_free()
	await _frames(5)
	_expect(_body.lean.auto_candidate(_body, 0.65, 1, true, 0) == 0, "Open ground does not trigger automatic lean")
	_body.lean.set_intent(-1)
	_body.request_jump()
	await _frames(5)
	_expect(is_zero_approx(_body.lean.amount), "Airborne body cannot lean")
	print("Lean: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))
