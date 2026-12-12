extends SceneTree

const ZONE := preload("res://systems/lighting/cinematic_zone.gd")
const BOX := AABB(Vector3(-2.0, -1.0, -3.0), Vector3(4.0, 2.0, 6.0))
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, label: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.00001


func _same(a: Dictionary, b: Dictionary) -> bool:
	return _near(a["weight"], b["weight"]) and _near(a["exposure_ev"], b["exposure_ev"]) and _near(a["fog_multiplier"], b["fog_multiplier"])


func _run() -> void:
	_test_geometry()
	_test_blending()
	_test_invalid()
	_test_transition()
	print("Cinematic zone: %d passed, %d failed." % [checks - failed, failed])
	quit(0 if failed == 0 else 1)


func _test_geometry() -> void:
	_expect(ZONE.weight_at(Vector3.ZERO, BOX, 2.0) == 1.0, "Inside fully weighted")
	_expect(ZONE.weight_at(BOX.end, BOX, 2.0) == 1.0, "Closed inner boundary")
	_expect(_near(ZONE.weight_at(Vector3(3.0, 0.0, 0.0), BOX, 2.0), 0.5), "Half margin")
	_expect(_near(ZONE.weight_at(Vector3(2.5, 0.0, 0.0), BOX, 2.0), 0.84375), "Cubic falloff")
	_expect(_near(ZONE.weight_at(Vector3(2.6, 1.8, 0.0), BOX, 2.0), 0.5), "Euclidean corner distance")
	_expect(ZONE.weight_at(Vector3(4.0, 0.0, 0.0), BOX, 2.0) == 0.0, "Outer edge")
	_expect(ZONE.weight_at(Vector3(2.01, 0.0, 0.0), BOX, 0.0) == 0.0, "Zero margin is hard boundary")
	_expect(ZONE.weight_at(Vector3(2.001, 0.0, 0.0), BOX, 2.0) > 0.99999, "Continuous inner edge")
	_expect(ZONE.weight_at(Vector3(3.999, 0.0, 0.0), BOX, 2.0) < 0.00001, "Continuous outer edge")


func _test_blending() -> void:
	var local := {"bounds": BOX, "margin": 2.0, "exposure_ev": 2.0, "fog_multiplier": 0.2}
	var full := ZONE.sample(Vector3.ZERO, [local])
	_expect(_same(full, {"weight": 1.0, "exposure_ev": 2.0, "fog_multiplier": 0.2}), "Full local profile")
	var half := ZONE.sample(Vector3(3.0, 0.0, 0.0), [local])
	_expect(_same(half, {"weight": 0.5, "exposure_ev": 1.0, "fog_multiplier": 0.6}), "Margin blends toward neutral")
	_expect(_same(ZONE.sample(Vector3(5.0, 0.0, 0.0), [local]), ZONE.neutral()), "Exterior neutral")
	var other := {"bounds": BOX, "margin": 2.0, "exposure_ev": -2.0, "fog_multiplier": 1.8}
	var equal := ZONE.sample(Vector3(3.0, 0.0, 0.0), [local, other])
	_expect(_same(equal, {"weight": 0.5, "exposure_ev": 0.0, "fog_multiplier": 1.0}), "Equal priorities share the layer")
	_expect(_same(equal, ZONE.sample(Vector3(3.0, 0.0, 0.0), [other, local])), "Equal priority order independent")
	_expect(_same(half, ZONE.sample(Vector3(3.0, 0.0, 0.0), [local, local])), "Duplicate identical zone does not amplify")
	var background := {"bounds": BOX.grow(10.0), "exposure_ev": -2.0, "fog_multiplier": 2.0}
	var high := local.duplicate()
	high["priority"] = 1
	var overlap := ZONE.sample(Vector3(3.0, 0.0, 0.0), [high, background])
	_expect(_same(overlap, {"weight": 1.0, "exposure_ev": 0.0, "fog_multiplier": 1.1}), "Higher priority fades over lower")
	_expect(_same(ZONE.sample(Vector3.ZERO, [background, high]), full), "Higher priority dominates inside")
	_expect(not local.has("priority"), "Input profiles unchanged")


func _test_invalid() -> void:
	_expect(ZONE.weight_at(Vector3(INF, 0.0, 0.0), BOX, 1.0) == 0.0, "Nonfinite position rejected")
	_expect(ZONE.weight_at(Vector3.ZERO, AABB(Vector3.ZERO, Vector3(-1.0, 1.0, 1.0)), 1.0) == 0.0, "Negative box rejected")
	_expect(ZONE.weight_at(Vector3.ZERO, BOX, NAN) == 0.0, "Nonfinite margin rejected")
	_expect(ZONE.weight_at(Vector3.ZERO, BOX, -1.0) == 0.0, "Negative margin rejected")
	var malformed := [null, 4, {}, {"bounds": BOX, "exposure_ev": "2"}, {"bounds": BOX, "fog_multiplier": INF}, {"bounds": BOX, "priority": 2.5}, {"bounds": BOX, "margin": NAN}]
	_expect(_same(ZONE.sample(Vector3.ZERO, malformed), ZONE.neutral()), "Invalid profiles ignored")
	var excessive := ZONE.sample(Vector3.ZERO, [{"bounds": BOX, "exposure_ev": 100.0, "fog_multiplier": -100.0}])
	_expect(_same(excessive, {"weight": 1.0, "exposure_ev": 4.0, "fog_multiplier": 0.0}), "Finite profile values bounded")


func _test_transition() -> void:
	var start := ZONE.neutral()
	var goal := {"weight": 1.0, "exposure_ev": 2.0, "fog_multiplier": 0.25}
	var one := ZONE.transition(start, goal, 1.0, 2.0, 1.0)
	var sixty := start
	for frame in range(60):
		sixty = ZONE.transition(sixty, goal, 1.0 / 60.0, 2.0, 1.0)
	_expect(_same(one, sixty), "One second equals 60 steps")
	_expect(_near(one["exposure_ev"], 2.0 * (1.0 - exp(-2.0))), "Brighten exponential")
	var dark := ZONE.transition(goal, start, 1.0, 2.0, 1.0)
	_expect(_near(dark["exposure_ev"], 2.0 * exp(-1.0)), "Darken has separate rate")
	var thirty := goal
	for frame in range(30):
		thirty = ZONE.transition(thirty, start, 1.0 / 30.0, 2.0, 1.0)
	_expect(_same(thirty, dark), "Darkening invariant at 30 FPS")
	_expect(_same(ZONE.transition(start, goal, 0.0), start), "Zero delta holds")
	_expect(_same(ZONE.transition(start, goal, NAN), start), "Invalid delta holds")
	_expect(_same(ZONE.transition(start, goal, 1.0, INF), start), "Invalid rate holds")
	_expect(_same(ZONE.transition(start, goal, 1.0, 0.0), start), "Zero rate holds")
	_expect(_same(ZONE.transition(start, goal, 1.0e20), goal), "Long delta converges without overshoot")
	_expect(_same(ZONE.transition({"weight": NAN, "exposure_ev": INF, "fog_multiplier": -1.0}, goal, 0.0), {"weight": 0.0, "exposure_ev": 0.0, "fog_multiplier": 0.0}), "Malformed state sanitized")
