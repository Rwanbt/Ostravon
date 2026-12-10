extends SceneTree

const SCENE := "res://labs/acoustic_lab/acoustic_lab.tscn"
var _lab: AcousticLab
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file(SCENE) != OK:
		quit(1)
		return
	await scene_changed
	_lab = current_scene as AcousticLab
	await _check_rotated_room()
	await _check_corridor()
	await _check_narrow_door()
	await _check_directions()
	_lab.queue_free()
	await process_frame
	await process_frame
	OS.delay_msec(150)
	print("Benchmark geometry: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(int(_failures > 0))


func _check_rotated_room() -> void:
	await _scenario(AcousticLabGeometry.Scenario.OBLIQUE_ROOM)
	var fixtures := _lab.geometry.fixture_snapshot()
	_expect(fixtures.size() == 6 and not _lab._door.button_pressed, "Rotated room has six closed walls")
	var angle := deg_to_rad(37.0)
	var axis := Vector3.RIGHT.rotated(Vector3.UP, angle)
	var data: Array = fixtures[0].basis_columns[0]
	_expect(axis.is_equal_approx(Vector3(data[0], data[1], data[2])), "Export includes actual oblique orientation")
	var listener := _lab.geometry.listener_position()
	var wall := _hit(listener, listener + axis * 10.0)
	_expect(not wall.is_empty() and is_equal_approx(listener.distance_to(wall.position), 5.0),
		"Rotated collision distance matches the unrotated five-metre half width")
	var rear := Vector3.BACK.rotated(Vector3.UP, angle)
	_expect(not _hit(listener, listener + rear * 10.0).is_empty(), "Rotated rear wall blocks the ray")
	_lab.geometry.set_door_open(true)
	await _sync()
	_expect(_hit(listener, listener + rear * 10.0).is_empty(), "Rotated opening is a real geometry change")


func _check_corridor() -> void:
	await _scenario(AcousticLabGeometry.Scenario.L_CORRIDOR)
	var listener := _lab.geometry.listener_position()
	var source := _lab.geometry.source_position
	var turn := Vector3(0, 1.4, -6)
	_expect(not _hit(listener, source).is_empty(), "L corridor blocks straight line of sight")
	_expect(_hit(listener, turn).is_empty() and _hit(turn, source).is_empty(),
		"L corridor has two connected free segments around the corner")
	_expect(_lab.geometry.fixture_snapshot().size() == 10, "L corridor exports all physical slabs and walls")


func _check_narrow_door() -> void:
	await _scenario(AcousticLabGeometry.Scenario.NARROW_DOOR)
	var from := Vector3(3, 1.4, 0)
	var to := Vector3(3, 1.4, -10)
	_expect(_hit(from, to).is_empty(), "Narrow opening transmits the centre ray")
	_expect(not _hit(from + Vector3.RIGHT * 0.2, to + Vector3.RIGHT * 0.2).is_empty(),
		"Ray 20 cm from the centre hits the narrow opening jamb")
	_lab.geometry.set_door_fraction(0.4)
	await _sync()
	var left := Vector3.LEFT * 0.12
	var right := Vector3.RIGHT * 0.12
	_expect(_hit(from + left, to + left).is_empty(), "Partial sliding door reveals its left edge")
	_expect(not _hit(from + right, to + right).is_empty(), "Partial sliding door still obstructs its right edge")
	var door: Dictionary = _lab.geometry.fixture_snapshot().filter(func(fixture: Dictionary): return fixture.dynamic)[0]
	_expect(is_equal_approx(float(door.center_m[0]), 3.18) and is_equal_approx(float(door.travel_m[0]), 0.45),
		"Dynamic fixture exports the real intermediate transform and travel")
	_lab.geometry.set_door_open(false)
	await _sync()
	_expect(not _hit(from, to).is_empty(), "Closed narrow door blocks the centre ray")
	_lab.geometry.set_door_open(true)
	await _sync()
	_expect(_hit(from, to).is_empty(), "Reopened narrow door transmits the centre ray")


func _check_directions() -> void:
	for scenario in [AcousticLabGeometry.Scenario.ELEVATED, AcousticLabGeometry.Scenario.BELOW,
		AcousticLabGeometry.Scenario.REAR]:
		await _scenario(scenario)
		var listener := _lab.geometry.listener_position()
		var offset := _lab.geometry.source_position - listener
		_expect(is_equal_approx(offset.length(), 10.0), "Direction reference keeps 10 m distance")
		_expect(_lab.geometry.fixture_snapshot().is_empty() and _hit(listener, listener + offset).is_empty(),
			"Direction reference has no acoustic obstacle")
		_expect(_lab._scenario.selected == scenario, "Scenario selector reflects the actual fixture")
	_expect(_lab.geometry.source_position.z > _lab.geometry.listener_position().z, "Rear source is behind listener")


func _scenario(index: int) -> void:
	_lab.select_scenario(index)
	await _sync()


func _sync() -> void:
	await physics_frame
	await physics_frame


func _hit(from: Vector3, to: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
