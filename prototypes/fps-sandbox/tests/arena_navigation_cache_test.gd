extends SceneTree

const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")
const PLAYER := preload("res://player/fps_player.tscn")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arena := ARENA.instantiate() as ArenaLab
	arena.configure_network_mode()
	root.add_child(arena)
	var body := PLAYER.instantiate() as FpsController
	body.collision_layer = 0
	arena.add_child(body)
	body.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-16, 0.05, 12)))
	for i in 12:
		await physics_frame
	var nav := BotNavigation.new()
	nav.profiling_enabled = true
	nav.build(body)
	var random := RandomNumberGenerator.new()
	random.seed = 824
	var pairs: Array[Vector2i] = []
	var expected: Array[PackedVector3Array] = []
	nav.cache_enabled = false
	for i in 80:
		var from := nav.patrol(random)
		var to := nav.patrol(random)
		pairs.append(Vector2i(nav._nearest_connected(from), nav._nearest_connected(to)))
		expected.append(nav.path(from, to))
	nav.cache_enabled = true
	nav.reset_profile()
	var equal := true
	var valid := true
	for i in pairs.size():
		var pair := pairs[i]
		var route := nav.path(nav.points[pair.x], nav.points[pair.y])
		equal = equal and route == expected[i]
		for segment in range(1, route.size()):
			valid = valid and nav._walkable(route[segment - 1], route[segment])
	_expect(equal, "80 deterministic directed paths match the uncached algorithm exactly")
	_expect(valid, "Every returned route segment passes the original collision/support validator")
	nav.reset_profile()
	for i in pairs.size():
		var pair := pairs[i]
		var route := nav.path(nav.points[pair.x], nav.points[pair.y])
		equal = equal and route == expected[i]
		route.clear()
		var again := nav.path(nav.points[pair.x], nav.points[pair.y])
		equal = equal and again == expected[i]
	var report := nav.profile_snapshot()
	_expect(equal and report.cache.path_hits == 160 and report.methods.path.queries == 0,
		"Repeated cached routes need zero physics queries and cannot be mutated by callers")
	_expect(report.methods.path.calls == 160 and report.methods.path.sample_count == 160
		and report.methods.path.max_us >= report.methods.path.p95_us,
		"Profiler reports actual call count and bounded wall-clock distribution")
	nav.reset_profile()
	_expect(nav.profile_snapshot().queries == 0 and nav.profile_snapshot().cache.path_entries > 0,
		"Resetting measurements preserves valid static routes")

	# Regression: the CSG screen is a concave collision surface. The old
	# downward ray found ground inside it, creating an isolated graph node.
	var inside := Vector3(-14, 0.04, -4)
	_expect(not nav._clear(inside) and not nav.points.has(inside),
		"Solid interior validation excludes the old node inside WestScreen")
	body.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-14.44, 0.001, -4.024203)))
	for i in 12:
		await physics_frame
	var stuck := body.global_position
	var escape := nav.path(stuck, Vector3(12, 0, 12))
	var safe_escape := Vector3.ZERO
	if not escape.is_empty():
		safe_escape = nav.safe_direction(body, (escape[0] - stuck).slide(Vector3.UP).normalized())
	_expect(not escape.is_empty() and escape[0].x < stuck.x and safe_escape.x < -0.5,
		"Recorded stuck bot position now routes away from the screen into free space")
	_expect(nav.path(stuck, inside).is_empty(), "An endpoint inside a solid is rejected instead of snapped across it")
	var bad_spawn := Vector3(-13.62966, 0.05, -4.803272)
	_expect(not nav.spawn_reachable(bad_spawn) and nav.spawn_reachable(stuck),
		"Spawn predicate rejects the exact enclosed endurance spawn but accepts its escape side")
	var awkward := Vector3(-13.4, 0.04, -1.4)
	var nearest := nav._nearest_connected(awkward)
	var reachable := nav._reachable_connected(awkward)
	_expect(nearest >= 0 and reachable >= 0 and nearest != reachable
		and not nav._valid_connector(awkward, nav.points[nearest])
		and nav._valid_connector(awkward, nav.points[reachable]),
		"Blocked nearest connector falls back to a real reachable node")
	body.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-16, 0.05, 12)))
	for i in 12:
		await physics_frame

	# The local corridor must still query the actual current world, not a
	# cached graph pair. Insert a blocker after the static graph was built.
	var before := nav.safe_corridor(body, Vector3.RIGHT, 1.8)
	var blocker := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.65, 2.0, 1.2)
	shape.shape = box
	blocker.add_child(shape)
	arena.add_child(blocker)
	blocker.global_position = body.global_position + Vector3(1.0, 0.9, 0.0)
	for i in 3:
		await physics_frame
	_expect(before and not nav.safe_corridor(body, Vector3.RIGHT, 1.8),
		"Live corridor validation detects newly introduced obstacles")
	nav.build(body)
	var rebuilt := nav.profile_snapshot()
	_expect(rebuilt.cache.path_entries == 0 and rebuilt.cache.shortcut_entries == 0,
		"Graph rebuild invalidates all static path and shortcut entries")
	nav.cache_enabled = false
	nav.reset_profile()
	var from := nav.patrol(random)
	var to := nav.patrol(random)
	nav.path(from, to)
	nav.path(from, to)
	_expect(not nav.profile_snapshot().cache.enabled and nav.profile_snapshot().cache.path_entries == 0,
		"Dynamic-world opt-out bypasses static caches")
	print("Arena navigation cache: %d passed, %d failed." % [_checks - _failures, _failures])
	arena.queue_free()
	await process_frame
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
