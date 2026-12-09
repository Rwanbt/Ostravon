extends SceneTree
## Headless invariant and port-parity check of reflection_budget.gd (no audio).
## Run: bash tools/acoustics/reflection_budget_check.sh <godot>, or by hand:
## copy reflection_budget.gd, reflection_budget_test.gd and reflection_budget.py into a
## scratch project, run --headless --import once, then run this script with --script.

const DT := 1.0 / 60.0
const TICKS := 1000
const SEED := 2026
const MAX_SOURCES := 12
const DRAWS_PER_SOURCE := 4
## WHY the seed advances per tick: every frame draws its own independent source set.
const SEED_STEP := 1315423911
## Staged copy of the reference; see vector() for why the source is written out.
const HELPER := "res://_reflection_budget_vector.py"
const PARITY_COUNTERS := ["peak", "partial", "full", "over_budget", "size_mismatch"]
var failures := 0


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", label)


## Local alias: a literal or const argument folded into a dynamic call may lose the flag.
func swap(enabled: bool) -> bool:
	return enabled


func check_budget_sources() -> void:
	# Spread-out phases so incumbents really change hands before sources vanish.
	for enabled in [false, true]:
		var budget := ReflectionBudget.new(1, 3.0, 0.5, 0.25, 0.3, 1 + int(enabled))
		for tick in TICKS:
			var scores := {}
			for index in 4:
				scores[index] = 12.0 - 10.0 * float((tick / 61 + index) % 5)
			var weights := budget.update(scores, DT)
			var active: int = weights.values().filter(func(w): return w > 0.0).size()
			check(active <= (2 if enabled else 1), "single-slot ceiling")
			check(weights.size() == 4, "single-slot frame reports every source")


func check_random_frames() -> void:
	for enabled in [false, true]:
		var budget := ReflectionBudget.new(2, 3.0, 0.5, 0.25, 0.3, 2 + int(enabled))
		for tick in TICKS:
			var weights := budget.random_frame(SEED + tick * SEED_STEP)
			var active := 0
			for w: float in weights.values():
				check(w >= 0.0 and w <= 1.0, "weight range")
				active += int(w > 0.0)
			check(active <= (3 if enabled else 2), "budget ceiling")


## One handoff: the overlap window runs while the replacement fades in over the released
## source. WHY the 1-based tick at which each owner first appears: it is the one signal that
## separates a selector which starts nothing, too early, or too late from a correct one.
func handoff(enabled: bool) -> Dictionary:
	var budget := ReflectionBudget.new(1, 3.0, 0.5, 0.25, 0.3, 1 + int(enabled))
	for tick in 60:
		budget.update({1: 0.0, 2: -40.0}, DT)
	var appeared := {}
	var both := 0
	for tick in 120:
		var weights := budget.update({1: 0.0, 2: 6.0}, DT)
		both += int(weights[1] > 0.0 and weights[2] > 0.0)
		for id in [1, 2]:
			if weights[id] > 0.0 and not appeared.has(id):
				appeared[id] = tick + 1
	return {"appeared": appeared, "both": both}


## WHY exact ticks: hold 0.5 s = 30 ticks; strict adds fade 0.25 s and settle 0.3 s (+34),
## overlap adds settle alone (+1 tick of fade-in), and both owners share exactly one fade (15).
func check_handoff() -> void:
	var strict := handoff(false)
	check(strict["appeared"].get(2) == 65, "strict handoff starts the incoming source after hold+fade+settle (got %s)" % strict["appeared"].get(2))
	check(strict["both"] == 0, "strict mode never doubles the budget")
	var relaxed := handoff(true)
	check(relaxed["appeared"].get(2) == 31, "overlap handoff starts the incoming source after hold+settle (got %s)" % relaxed["appeared"].get(2))
	check(relaxed["both"] == 15, "overlap keeps both owners for exactly one fade (got %d)" % relaxed["both"])


## Sources 1 and 2 overtake the incumbent on one tick: exactly one opens the transient,
## and a never-selected source can never take it either. WHY the appeared map: a selector
## that starts 1 but never 2 keeps every per-tick count legal, so the handoff needs both ends.
func check_simultaneous_release() -> void:
	var budget := ReflectionBudget.new(1, 3.0, 0.5, 0.25, 0.3, 2)
	for tick in 60:
		budget.update({0: 12.0, 1: -20.0, 2: -20.0, 3: -40.0}, DT)
	var appeared := {}
	for tick in 150:
		var weights := budget.update({0: -20.0, 1: 12.0, 2: 12.0, 3: -40.0}, DT)
		var owners: Array = weights.keys().filter(func(id): return weights[id] > 0.0)
		check(owners.size() <= 2, "transient ceiling")
		for id in owners:
			if not appeared.has(id):
				appeared[id] = tick + 1
	check(appeared.get(1) == 31 and not appeared.has(2), "only the first newcomer starts the transient")
	check(appeared.keys().size() == 2, "both owners of the handoff appear (got %s)" % appeared)


## Owners alternate on a 3 dB lead with asymmetric phases: strict mode needs a silent gap
## (fade + settle) before the newcomer starts, overlap must show both owners instead.
func check_alternation(enabled: bool) -> void:
	var budget := ReflectionBudget.new(1, 3.0, 0.5, 0.25, 0.3, 1 + int(enabled))
	var silent := 0
	var appeared := {}
	for tick in 900:
		var owner := 1 if (tick / 80) % 2 == 0 else 2
		var weights := budget.update({1: 3.0 if owner == 1 else -3.0, 2: 3.0 if owner == 2 else -3.0}, DT)
		silent += int(weights[1] == 0.0 and weights[2] == 0.0)
		for id in [1, 2]:
			if weights[id] > 0.0 and not appeared.has(id):
				appeared[id] = tick + 1
	check(silent == (190 if not enabled else 0), "alternation gap matches fade+settle (got %d)" % silent)
	check(appeared.get(1) == 1, "the first owner keeps its reflections")
	check(appeared.get(2) == (145 if not enabled else 111), "the second owner appears (got %s)" % appeared.get(2))


func check_select() -> void:
	var loudest := ReflectionBudget.new(2)
	var weights := {}
	for tick in 60:
		weights = loudest.update({0: 0.0, 1: 1.0, 2: 2.0, 3: 3.0, 4: 4.0}, DT)
	check(weights[3] == 1.0 and weights[4] == 1.0, "loudest sources own the budget")
	var stable := ReflectionBudget.new(1)
	var owner = null
	var changes := 0
	for tick in 600:
		weights = stable.update({1: 0.0, 2: 2.0 if tick % 20 < 10 else -2.0}, DT)
		var current = 1 if weights[1] >= weights[2] else 2
		changes += int(owner != null and current != owner)
		owner = current
	check(changes == 0, "no flapping below margin")
	var swap_budget := ReflectionBudget.new(1)
	for tick in 60:
		swap_budget.update({1: 0.0, 2: -40.0}, DT)
	for tick in 90:
		weights = swap_budget.update({1: 0.0, 2: 6.0}, DT)
	check(weights[1] == 0.0 and weights[2] == 1.0, "sustained challenger replaces incumbent")
	var doubling := ReflectionBudget.audibility_db(2, 0, 0, false) - ReflectionBudget.audibility_db(4, 0, 0, false)
	check(is_equal_approx(doubling, 6.0206), "inverse square")


## Asks the reference for its vectors. WHY a written helper: OS.execute runs its
## arguments through /bin/sh, which would re-parse a Python source passed to -c.
func vector(action: String) -> Dictionary:
	var source := FileAccess.get_file_as_string("res://reflection_budget.py")
	var file := FileAccess.open(HELPER, FileAccess.WRITE)
	if source.is_empty() or file == null:
		printerr("cannot stage the reference")
		return {}
	file.store_string(source)
	file.close()
	var arguments := PackedStringArray([ProjectSettings.globalize_path(HELPER), action, "--ticks=" + str(TICKS)])
	var output: Array = []
	if OS.execute("python3", arguments, output) != 0:
		printerr("python helper ", action, " failed")
		return {}
	var parsed: Variant = JSON.parse_string("".join(output))
	return parsed if parsed is Dictionary else {}


func counters(weights: Dictionary, ceiling: int) -> Dictionary:
	var active := 0
	var partial := 0
	var full := 0
	for w: float in weights.values():
		check(w >= 0.0 and w <= 1.0, "parity weight range")
		active += int(w > 0.0)
		partial += int(w > 0.0 and w < 1.0)
		full += int(w >= 1.0)
	return {"peak": float(active), "partial": float(partial), "full": float(full),
		"over_budget": float(maxi(0, active - ceiling)) / TICKS, "size_mismatch": 0.0}


func accumulate(into: Dictionary, row: Dictionary) -> void:
	into["peak"] = maxf(into["peak"], row["peak"])
	for key in ["partial", "full", "over_budget"]:
		into[key] += row[key]


func advance_random(enabled: bool) -> Dictionary:
	var budget := ReflectionBudget.new(2, 3.0, 0.5, 0.25, 0.3, 2 + int(enabled))
	var totals := {"peak": 0.0, "partial": 0.0, "full": 0.0, "over_budget": 0.0, "size_mismatch": 0.0}
	var final := {}
	for tick in TICKS:
		var scores := ReflectionBudget.random_scores(SEED + tick * SEED_STEP)
		var weights := budget.update(scores, DT)
		var row := counters(weights, budget.enabled_ceiling)
		row["size_mismatch"] = float(int(weights.size() != scores.size()))
		accumulate(totals, row)
		final = weights
	return {"counters": totals, "final": final}


func advance_realistic(frames: Array, enabled: bool) -> Dictionary:
	var budget := ReflectionBudget.new(1, 3.0, 0.5, 0.25, 0.3, 1 + int(enabled))
	var totals := {"peak": 0.0, "partial": 0.0, "full": 0.0, "over_budget": 0.0, "size_mismatch": 0.0}
	var final := {}
	for frame in frames:
		var scores := {}
		for entry in frame:
			scores[int(entry[0])] = float(entry[1])
		var weights := budget.update(scores, DT)
		var row := counters(weights, budget.enabled_ceiling)
		row["size_mismatch"] = float(int(weights.size() != scores.size()))
		accumulate(totals, row)
		final = weights
	return {"counters": totals, "final": final}


## WHY assert the selector parameters: the previous port compared two different selectors
## (budget picked by the flag on one side, fixed per vector on the other) and reported the
## mismatch as a parity failure. These checks make that class of drift fail on its own line.
func check_selector_matches(want: Dictionary, budget: int, ceiling: int, label: String) -> void:
	check(int(want.get("budget", -1)) == budget, label + " parity budget")
	check(int(want.get("ceiling", -1)) == ceiling, label + " parity ceiling")


func check_parity() -> void:
	var random_vector := vector("parity")
	var realistic_vector := vector("realistic")
	if random_vector.is_empty() or realistic_vector.is_empty():
		printerr("FAIL parity reference unavailable")
		failures += 1
		return
	for index in 2:
		var enabled := index == 1
		var random_want: Dictionary = random_vector["runs"][index]
		check_selector_matches(random_want, 2, 2 + int(enabled), "random")
		var random_got := advance_random(enabled)
		for counter: String in PARITY_COUNTERS:
			check(is_equal_approx(float(random_got["counters"][counter]), float(random_want["counters"][counter])),
				"random parity " + counter)
		for key in random_want["final"]:
			check(is_equal_approx(float(random_got["final"].get(int(key), -1.0)), float(random_want["final"][key])),
				"random parity final weight")
		var real_want: Dictionary = realistic_vector["runs"][index]
		check_selector_matches(real_want, 1, 1 + int(enabled), "realistic")
		var real_got := advance_realistic(realistic_vector.get("frames", []), enabled)
		for counter: String in PARITY_COUNTERS:
			check(is_equal_approx(float(real_got["counters"][counter]), float(real_want["counters"][counter])),
				"realistic parity " + counter)
		for key in real_want["final"]:
			check(is_equal_approx(float(real_got["final"].get(int(key), -1.0)), float(real_want["final"][key])),
				"realistic parity final weight")


## WHY a probe that reads the peak off the real selector: forcing the flag on/off and
## inflating the ceiling are the three mutations a port can hide, and each one moves a
## different observable (strict silence, handoff latency, peak count). A test that only
## checks "no failure" cannot tell them apart, so each mutation is detected separately.
func probe_peak_and_silence(ceiling: int) -> Dictionary:
	var budget := ReflectionBudget.new(1, 3.0, 0.5, 0.25, 0.3, ceiling)
	var silence := 0
	var peak := 0
	for tick in 60:
		budget.update({0: 5.0, 1: -40.0}, DT)
	var handoff := 60
	for tick in handoff:
		var weights := budget.update({0: -40.0, 1: 5.0}, DT)
		var active := 0
		for w: float in weights.values():
			active += int(w > 0.0)
		peak = maxi(peak, active)
		silence += int(active == 0)
	return {"peak": peak, "silence": silence}


## The three mutations the harness must reject. WHY separate checks: the ceiling change is
## only observable in the peak, the strict/loose swap only in silence, so one probe of both
## numbers discriminates all three at once.
func check_ceiling_mutations() -> void:
	var strict := probe_peak_and_silence(1)
	check(strict["peak"] == 1, "strict ceiling keeps the peak at K")
	check(strict["silence"] > 0, "strict handoff really waits (overlap forced on would zero it)")
	var loose := probe_peak_and_silence(2)
	check(loose["peak"] == 2, "raised ceiling reaches exactly K + 1")
	check(loose["silence"] == 0, "raised ceiling removes the handoff silence (overlap forced off keeps it)")
	check(strict["peak"] < loose["peak"] and strict["silence"] > loose["silence"],
		"ceiling change is observable in both signals")


## WHY a second discriminator: the raise must stop at K+1, which is the case where an
## inflated ceiling would silently allow K+2. WHY only ONE incumbent is released: two
## releases at K=2 already spend the whole K+1 ceiling and could not tell a correct
## ceiling from a cap.
func check_ceiling_never_doubles() -> void:
	for ceiling in [1, 2]:
		var budget := ReflectionBudget.new(1, 3.0, 0.5, 0.25, 0.3, ceiling)
		var peak := 0
		for tick in 90:
			budget.update({0: 30.0, 1: -40.0, 2: -30.0, 3: -20.0}, DT)
		for tick in 120:
			var weights := budget.update({0: -40.0, 1: 40.0, 2: -30.0, 3: -20.0}, DT)
			var active := 0
			for w: float in weights.values():
				active += int(w > 0.0)
			check(active <= ceiling, "peak never exceeds the constructed ceiling")
			peak = maxi(peak, active)
		check(peak == ceiling, "handoff reaches the ceiling and no further")


func _initialize() -> void:
	check_budget_sources()
	check_random_frames()
	check_handoff()
	check_simultaneous_release()
	check_alternation(false)
	check_alternation(true)
	check_select()
	check_ceiling_mutations()
	check_ceiling_never_doubles()
	check_parity()
	# WHY a machine-readable status: reflection_budget_check.sh judges this line, not a PASS word.
	print("reflection_budget_test: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	print("---json:\n", JSON.stringify({"suite": "reflection_budget_test", "passed": int(failures == 0), "failed": failures}))
	quit(0 if failures == 0 else 1)
