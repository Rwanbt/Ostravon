extends SceneTree
## Headless parity check of reflection_budget.gd invariants (no audio).
## godot --headless --audio-driver Dummy --path <acoustics dir> --script reflection_budget_test.gd

const DT := 1.0 / 60.0
var failures := 0


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var budget := ReflectionBudget.new(2)
	for tick in 1000:
		var scores := {}
		for id in rng.randi_range(0, 12):
			scores[id] = ReflectionBudget.audibility_db(rng.randf_range(0.5, 80.0), rng.randf_range(-20.0, 10.0), rng.randf(), rng.randf() < 0.3)
		var weights := budget.update(scores, DT)
		var active := 0
		for w: float in weights.values():
			check(w >= 0.0 and w <= 1.0, "weight range")
			active += int(w > 0.0)
		check(active <= 2, "strict budget")
		check(weights.size() == scores.size(), "every source reported")
	var stable := ReflectionBudget.new(1)
	var owner = null
	var changes := 0
	for tick in 600:
		var weights := stable.update({1: 0.0, 2: 2.0 if tick % 20 < 10 else -2.0}, DT)
		var current = 1 if weights[1] >= weights[2] else 2
		changes += int(owner != null and current != owner)
		owner = current
	check(changes == 0, "no flapping below margin")
	var swap := ReflectionBudget.new(1)
	for tick in 60:
		swap.update({1: 0.0, 2: -40.0}, DT)
	var w := {}
	for tick in 90:
		w = swap.update({1: 0.0, 2: 6.0}, DT)
	check(w[1] == 0.0 and w[2] == 1.0, "sustained challenger replaces incumbent")
	check(is_equal_approx(ReflectionBudget.audibility_db(2, 0, 0, false) - ReflectionBudget.audibility_db(4, 0, 0, false), 6.0206), "inverse square")
	print("reflection_budget_test: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
