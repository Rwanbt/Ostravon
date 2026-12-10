extends SceneTree

var _checks := 0
var _failed := 0
const SOURCE := Vector3(0, 1.4, -10)
const LISTENER := Vector3(0, 1.4, 0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await physics_frame
	var space := root.world_3d.direct_space_state
	var result := LabIndirectGeometry.find_path(space, SOURCE, LISTENER)
	_expect(result.paths.is_empty() and result.queries == 1, "Clear direct path does not generate an artificial detour")
	var obstacle := _box(Vector3(0, 1.4, -5), Vector3(2, 20, 1.0))
	await _sync()
	result = LabIndirectGeometry.find_path(space, SOURCE, LISTENER)
	_expect(result.paths.size() == 1, "Finite thick wall admits a free-space detour")
	if result.paths.size() == 1:
		var route: Dictionary = result.paths[0]
		_expect(absf(route.point.x) >= 1.5 and absf(route.point.z + 5.0) < 0.01,
			"Waypoint lies beside the wall at its crossing depth")
		_expect(route.length_m > 10.0 and is_equal_approx(route.extra_delay_s,
			(route.length_m - 10.0) / LabReflectionGeometry.SOUND_SPEED),
			"Indirect distance and delay use both validated segments")
		_expect(route.bend_rad > 0.0 and route.factor < 0.35 and route.cutoff_hz <= 3500,
			"Bend introduces provisional amplitude and spectral loss")
		print("CORNER point=%s length=%.4f delay_ms=%.3f bend=%.3f queries=%d" %
			[route.point, route.length_m, route.extra_delay_s * 1000, route.bend_rad, result.queries])
	_expect(result.queries <= LabIndirectGeometry.MAX_QUERIES, "Geometry stays inside the hard query cap")

	# A solid partition cannot be traversed by an invented waypoint.
	(obstacle.get_child(0).shape as BoxShape3D).size = Vector3(20, 20, 1)
	await _sync()
	result = LabIndirectGeometry.find_path(space, SOURCE, LISTENER)
	_expect(result.paths.is_empty(), "Sealed partition blocks every sampled route")
	_expect(result.queries <= LabIndirectGeometry.MAX_QUERIES, "Unsuccessful search stays bounded")
	obstacle.free()

	# Two wall sections leave an offset opening centered at x=3m.
	var left := _box(Vector3(-3.75, 1.4, -5), Vector3(12.5, 20, 0.3))
	var right := _box(Vector3(6.75, 1.4, -5), Vector3(6.5, 20, 0.3))
	await _sync()
	result = LabIndirectGeometry.find_path(space, SOURCE, LISTENER)
	_expect(result.paths.size() == 1 and absf(result.paths[0].point.x - 3.0) < 0.01,
		"Offset open doorway provides a free-space path")
	var opening_route: Dictionary = result.paths[0] if not result.paths.is_empty() else {}
	var door := _box(Vector3(3.0, 1.4, -5), Vector3(1.05, 20, 0.4))
	await _sync()
	result = LabIndirectGeometry.find_path(space, SOURCE, LISTENER)
	_expect(result.paths.is_empty(), "Closing the door removes the indirect path")
	door.position.y += 25.0
	await _sync()
	result = LabIndirectGeometry.find_path(space, SOURCE, LISTENER)
	_expect(result.paths.size() == 1 and not opening_route.is_empty()
		and result.paths[0].point.is_equal_approx(opening_route.point),
		"Moving the door open restores the path without stale geometry")
	for budget in range(0, 12):
		result = LabIndirectGeometry.find_path(space, SOURCE, LISTENER, [], budget)
		if result.queries > budget:
			_expect(false, "Remaining tick budget exceeded")
			break
	_expect(result.queries <= 11, "Partial tick budget limits query count")
	left.free()
	right.free()
	door.free()
	print("Indirect geometry: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _sync() -> void:
	await physics_frame
	await physics_frame


func _box(position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	body.set_meta(CombatSurface.META, &"concrete")
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	root.add_child(body)
	return body


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
