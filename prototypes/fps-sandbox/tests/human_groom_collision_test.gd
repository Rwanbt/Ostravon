extends SceneTree

const Solver = preload("res://systems/character/groom/simulation/xpbd_guide.gd")
const Geometry = preload("res://systems/character/groom/simulation/collision_geometry.gd")
const Fixture = preload("res://tools/human/groom/solver_fixture.gd")
const DT: float = 1.0 / 120.0
const TOLERANCE: float = 0.002
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_geometry()
	_test_crossings()
	_test_gravity_obstacle()
	_test_pinned()
	_test_friction()
	_test_invalid_and_reset()
	_test_distant_colliders()
	print("Human groom collision: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)


func _test_geometry() -> void:
	var a := Vector3(-1, 0, 0)
	var b := Vector3(1, 0, 0)
	var c := Vector3(0, -1, 0)
	var d := Vector3(0, 1, 0)
	var crossing: Vector2 = Geometry.closest_parameters(a, b, c, d)
	expect(crossing.is_equal_approx(Vector2(0.5, 0.5)), "Interior crossing parameters")
	expect(Geometry.separation(a, b, c, d, crossing).length() < 0.000001, "Exact intersection")
	var parallel: Vector2 = Geometry.closest_parameters(a, b, a + Vector3.UP, b + Vector3.UP)
	expect(is_equal_approx(Geometry.separation(a, b, a + Vector3.UP, b + Vector3.UP, parallel).length(), 1.0), "Parallel separated segments")
	var near_c := Vector3(-1, -0.000001, 0)
	var near_d := Vector3(1, 0.000001, 0)
	var near_cross: Vector2 = Geometry.closest_parameters(a, b, near_c, near_d)
	expect(Geometry.separation(a, b, near_c, near_d, near_cross).length() < 0.0000001, "Nearly parallel interior intersection")
	var point := Vector3(3, 0, 0)
	expect(Geometry.closest_parameters(a, b, point, point).is_equal_approx(Vector2(1, 0)), "Point beyond segment clamps")
	expect(Geometry.closest_parameters(point, point, point, point) == Vector2.ZERO, "Two degenerate points")
	var normal: Vector3 = Geometry.contact_normal(Vector3.ZERO, b - a, d - c)
	expect(normal.is_finite() and is_equal_approx(normal.length(), 1.0) and absf(normal.dot(b - a)) < 0.000001 and absf(normal.dot(d - c)) < 0.000001, "Coincident axes have deterministic separating normal")


func _straight(y: float = 0.0) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i: int in 6:
		points.append(Vector3(float(i) * 0.1, y, 0.0))
	return points


func _test_crossings() -> void:
	var solver := Solver.new()
	var rest: PackedVector3Array = _straight()
	expect(solver.initialize(rest), "Initialize crossing fixture")
	var sphere: Dictionary = {"a": Vector3(0.25, 0, 0), "b": Vector3(0.25, 0, 0), "radius": 0.015}
	var capsule: Dictionary = {"a": Vector3(0.45, -0.05, 0), "b": Vector3(0.45, 0.05, 0), "radius": 0.012}
	var colliders: Array[Dictionary] = [sphere, capsule]
	expect(absf(solver.max_penetration(colliders) - 0.015) < 0.000001, "Detect penetration despite every vertex being clear")
	expect(solver.step_colliders(DT, Transform3D.IDENTITY, Vector3.ZERO, colliders), "Step exact sphere and capsule crossing")
	var first_depth: float = solver.max_penetration(colliders)
	for i: int in 120:
		solver.step_colliders(DT, Transform3D.IDENTITY, Vector3.ZERO, colliders)
	var final_depth: float = solver.max_penetration(colliders)
	var original: Array[PackedVector3Array] = [rest]
	var result: Array[PackedVector3Array] = [solver.positions]
	var metrics: Dictionary = Fixture.metrics(original, result)
	print("Crossings: first=", first_depth * 1000.0, " mm final=", final_depth * 1000.0, " mm length max=", metrics.max_segment_error_pct, "%")
	expect(first_depth <= TOLERANCE, "First step segment penetration <=2 mm")
	expect(final_depth <= TOLERANCE, "Settled segment penetration <=2 mm")
	expect(metrics.valid and metrics.root_error_mm <= 0.1 and metrics.rms_segment_error_pct <= 1.0 and metrics.max_segment_error_pct <= 3.0, "Collision preserves pins and segment lengths")
	var repeated := Solver.new()
	repeated.initialize(rest)
	for i: int in 121:
		repeated.step_colliders(DT, Transform3D.IDENTITY, Vector3.ZERO, colliders)
	expect(repeated.positions == solver.positions, "Deterministic collision solution")


func _test_gravity_obstacle() -> void:
	var solver := Solver.new()
	var rest: PackedVector3Array = Fixture.curves()[0]
	solver.initialize(rest)
	var center: Vector3 = rest[2] + Vector3(0, -0.085, 0)
	var radius: float = 0.045
	var colliders: Array[Dictionary] = [{"a": center, "b": center, "radius": radius}]
	var worst_depth: float = 0.0
	for i: int in 480:
		solver.step(DT, Transform3D.IDENTITY, Vector3.DOWN * 9.81, Vector4(center.x, center.y, center.z, radius))
		worst_depth = maxf(worst_depth, solver.max_penetration(colliders))
	var final_depth: float = solver.max_penetration(colliders)
	var original: Array[PackedVector3Array] = [rest]
	var result: Array[PackedVector3Array] = [solver.positions]
	var metrics: Dictionary = Fixture.metrics(original, result)
	print("Gravity obstacle: worst=", worst_depth * 1000.0, " mm final=", final_depth * 1000.0, " mm length max=", metrics.max_segment_error_pct, "%")
	expect(worst_depth <= TOLERANCE and final_depth <= TOLERANCE, "Legacy gravity obstacle segment penetration <=2 mm throughout")
	expect(metrics.root_error_mm <= 0.1 and metrics.rms_segment_error_pct <= 1.0 and metrics.max_segment_error_pct <= 3.0, "Gravity obstacle preserves length and attachment")


func _test_pinned() -> void:
	var solver := Solver.new()
	var rest: PackedVector3Array = _straight()
	solver.initialize(rest)
	var center: Vector3 = rest[1]
	var colliders: Array[Dictionary] = [{"a": center, "b": center, "radius": 0.025}]
	expect(is_equal_approx(solver.max_penetration(colliders), 0.0), "Unavoidable root penetration excluded from actionable maximum")
	var metrics: Dictionary = solver.penetration_metrics(colliders)
	expect(metrics.pinned_exception_count == 2 and is_equal_approx(metrics.pinned_exception_max_m, 0.025), "Pinned edge penetration reported separately")
	expect(solver.step_colliders(DT, Transform3D.IDENTITY, Vector3.ZERO, colliders), "Pinned interior root step")
	expect(solver.positions[0] == rest[0] and solver.positions[1] == rest[1], "Pinned interior roots never move")
	solver.positions[2] = center + Vector3(0.005, 0, 0)
	expect(solver.max_penetration(colliders) > 0.019, "Pinned exception never masks free endpoint penetration")
	solver.step_colliders(DT, Transform3D.IDENTITY, Vector3.ZERO, colliders)
	expect(solver.max_penetration(colliders) <= TOLERANCE, "Free endpoint clears pinned-root obstacle")
	solver.reset()
	var edge_center := Vector3(0.15, 0.0, 0.0)
	var edge_obstacle: Array[Dictionary] = [{"a": edge_center, "b": edge_center, "radius": 0.015}]
	expect(solver.max_penetration(edge_obstacle) > 0.014, "Root-adjacent segment is measured when its pin is outside")
	solver.step_colliders(DT, Transform3D.IDENTITY, Vector3.ZERO, edge_obstacle)
	expect(solver.max_penetration(edge_obstacle) <= TOLERANCE, "Root-adjacent crossing is corrected")


func _test_friction() -> void:
	var sliding := Solver.new()
	var gripping := Solver.new()
	var rest: PackedVector3Array = _straight(0.025)
	sliding.initialize(rest)
	gripping.initialize(rest)
	sliding.collision_friction = 0.0
	gripping.collision_friction = 1.0
	for i: int in range(2, rest.size()):
		sliding.velocities[i] = Vector3(0, 0, 0.3)
		gripping.velocities[i] = Vector3(0, 0, 0.3)
	var colliders: Array[Dictionary] = [{"a": Vector3(0.15, 0, 0), "b": Vector3(0.55, 0, 0), "radius": 0.025}]
	for i: int in 12:
		sliding.step_colliders(DT, Transform3D.IDENTITY, Vector3.DOWN * 9.81, colliders)
		gripping.step_colliders(DT, Transform3D.IDENTITY, Vector3.DOWN * 9.81, colliders)
	var slide_speed: float = absf(sliding.velocities[-1].z)
	var grip_speed: float = absf(gripping.velocities[-1].z)
	print("Friction: free tip z speed=", slide_speed, " m/s; high friction=", grip_speed, " m/s")
	expect(grip_speed < slide_speed * 0.8, "Friction reduces tangential slip")
	expect(sliding.max_penetration(colliders) <= TOLERANCE and gripping.max_penetration(colliders) <= TOLERANCE, "Friction does not disable collision")


func _test_invalid_and_reset() -> void:
	var solver := Solver.new()
	var rest: PackedVector3Array = _straight()
	solver.initialize(rest)
	var snapshot: PackedVector3Array = solver.positions.duplicate()
	for invalid: Dictionary in [
		{}, {"a": Vector3.ZERO, "b": Vector3.ONE, "radius": -1.0},
		{"a": Vector3(NAN, 0, 0), "b": Vector3.ZERO, "radius": 0.1},
		{"a": Vector3.ZERO, "b": Vector3.ONE, "radius": INF},
		{"a": Vector3.ZERO, "b": Vector3.ONE, "radius": 0.1, "friction": NAN},
		{"a": "bad", "b": Vector3.ONE, "radius": 0.1}
	]:
		var bad: Array[Dictionary] = [invalid]
		expect(not solver.step_colliders(DT, Transform3D.IDENTITY, Vector3.ZERO, bad) and is_inf(solver.max_penetration(bad)), "Reject malformed collider: %s" % str(invalid))
	expect(not solver.step(DT, Transform3D.IDENTITY, Vector3.ZERO, Vector4(0, 0, 0, NAN)), "Reject non-finite legacy sphere")
	expect(not solver.step_colliders(NAN, Transform3D.IDENTITY, Vector3.ZERO, []), "Reject non-finite dt")
	expect(not solver.step_colliders(DT, Transform3D.IDENTITY, Vector3(INF, 0, 0), []), "Reject non-finite gravity")
	expect(solver.positions == snapshot, "Invalid step is transactional")
	var anchor := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(1, 2, 3))
	solver.velocities[2] = Vector3.RIGHT
	expect(solver.transform_state(anchor), "Transport pose and velocity")
	expect(solver.positions[2].is_equal_approx(anchor * rest[2]) and solver.velocities[2].is_equal_approx(anchor.basis * Vector3.RIGHT), "Rigid transport transforms point and rotates velocity")
	expect(solver.reset(anchor), "Reset in new anchor")
	expect(solver.positions == anchor * rest and solver.velocities[2] == Vector3.ZERO and solver.rest == rest, "Reset clears velocities and preserves rest data")
	expect(not solver.reset(Transform3D(Basis.IDENTITY, Vector3(NAN, 0, 0))), "Reject invalid reset anchor")


func _test_distant_colliders() -> void:
	var nearby := Solver.new()
	var mixed := Solver.new()
	var rest: PackedVector3Array = Fixture.curves()[0]
	nearby.initialize(rest)
	mixed.initialize(rest)
	var center: Vector3 = rest[5] + Vector3.DOWN * 0.02
	var close: Array[Dictionary] = [{"a": center, "b": center, "radius": 0.018}]
	var many: Array[Dictionary] = close.duplicate()
	for i: int in 12:
		var far := Vector3(2.0 + i * 0.1, 0.0, 0.0)
		many.append({"a": far, "b": far + Vector3.UP, "radius": 0.08})
	for i: int in 40:
		nearby.step_colliders(DT, Transform3D.IDENTITY, Vector3.DOWN * 9.81, close)
	var start: int = Time.get_ticks_usec()
	for i: int in 40:
		mixed.step_colliders(DT, Transform3D.IDENTITY, Vector3.DOWN * 9.81, many)
	print("13-collider broadphase fixture: ", (Time.get_ticks_usec() - start) / 1000.0, " ms for 40 steps")
	expect(mixed.positions == nearby.positions and mixed.velocities == nearby.velocities, "Distant colliders do not alter solution")
	expect(is_equal_approx(mixed.max_penetration(many), nearby.max_penetration(close)), "Distant colliders do not alter penetration metric")


func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
