extends SceneTree

var _checks := 0
var _failed := 0
const SOURCE := Vector3(0, 1.4, -10)
const LISTENER := Vector3(0, 1.4, 0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var analytic := LabReflectionGeometry.mirror_point(SOURCE, LISTENER,
		Vector3(5, 0, 0), Vector3.LEFT)
	_expect(not analytic.is_empty() and analytic.point.is_equal_approx(Vector3(5, 1.4, -5)),
		"Image-source reflection point matches symmetric geometry")
	_expect(is_equal_approx(analytic.length_m, sqrt(200.0))
		and is_equal_approx(analytic.extra_delay_s, (sqrt(200.0) - 10.0) / 343.0),
		"Path length and additional travel time use the actual reflected route")
	_expect(LabReflectionGeometry.mirror_point(SOURCE, LISTENER, Vector3(5, 0, 0), Vector3.RIGHT).is_empty(),
		"Back-facing planes cannot contribute a reflection")
	var wall := _box(Vector3(5.1, 1.4, -5), Vector3(0.2, 4, 14), &"concrete")
	var blocker := _box(Vector3(0, 1.4, -5), Vector3(2, 4, 0.3), &"wood")
	await physics_frame
	await physics_frame
	var space := root.world_3d.direct_space_state
	var direct := space.intersect_ray(PhysicsRayQueryParameters3D.create(LISTENER, SOURCE, 1))
	_expect(not direct.is_empty() and direct.collider == blocker, "Direct line is obstructed")
	var result := LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 12.0)
	var path := _find_surface(result.paths, &"concrete")
	_expect(not path.is_empty(), "Side-wall reflection remains visible behind direct obstacle")
	if not path.is_empty():
		print("REFLECTION length=%.4f m extra_delay=%.3f ms point=%s" %
			[path.length_m, path.extra_delay_s * 1000.0, path.point])
		_expect(path.point.is_equal_approx(Vector3(5, 1.4, -5)), "Finite wall hit validates the reflection point")
	_expect(result.queries <= 18, "Reflection discovery and validation use bounded ray count")
	var leg_blocker := _box(Vector3(2.5, 1.4, -2.5), Vector3(1, 3, 1), &"metal")
	await physics_frame
	await physics_frame
	result = LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 12.0)
	_expect(_find_surface(result.paths, &"concrete").is_empty(), "Blocked reflected leg rejects the path")
	leg_blocker.free()
	wall.position.z = 3.0
	await physics_frame
	await physics_frame
	result = LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 12.0)
	# Move the reflecting plane so discovery still sees it but the theoretical
	# reflection point lies beyond its finite boundary.
	var shape := wall.get_child(0) as CollisionShape3D
	(shape.shape as BoxShape3D).size.z = 4.0
	wall.position.z = 0.0
	await physics_frame
	await physics_frame
	result = LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 12.0)
	_expect(_find_surface(result.paths, &"concrete").is_empty(), "Reflection outside finite wall is rejected")
	wall.free()
	blocker.free()
	await physics_frame
	await physics_frame
	result = LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 12.0)
	_expect(result.paths.is_empty() and result.queries == 6, "Empty environment has no reflected path")
	print("Reflection geometry: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _find_surface(paths: Array, surface: StringName) -> Dictionary:
	for path: Dictionary in paths:
		if path.surface == surface:
			return path
	return {}


func _box(position: Vector3, size: Vector3, surface: StringName) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	body.set_meta(CombatSurface.META, surface)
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
