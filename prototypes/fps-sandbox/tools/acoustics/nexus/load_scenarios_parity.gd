extends SceneTree
## Replays the dynamic-profile layouts of nexus/load_scenarios.gd and compares them frame by
## frame with reference frames exported by reflection_budget.py (`layouts`). Run by
## reflection_budget_check.sh; any tick above tolerance fails the run.

const TICKS := 1000
const SOURCES := 32
## Listener phase length of _phase() in load.gd; the agitated camera track restarts on it.
const LISTENER_PERIOD := 240
## Tolerance: load.gd stores positions in f32 node transforms while the reference stays in
## float64 (measured gap about 2e-6 dB), so this bound absorbs storage rounding only.
const TOLERANCE := 1e-4

const LoadScenarios := preload("res://load_scenarios.gd")

var _frames := {}
var _failures := 0


func _initialize() -> void:
	_frames = _load_frames().get("frames", {})
	if not _frames.has("agitated") or not _frames.has("realistic"):
		_fail("reference layout frames unavailable or missing a scenario")
	for scenario in ["agitated", "realistic"]:
		if not _frames.has(scenario):
			continue
		var rig := _rig()
		var layouts: LoadScenarios = rig["layouts"]
		layouts.scenario = scenario
		_compare(scenario, rig)
	_report()


func _rig() -> Dictionary:
	var camera := Camera3D.new()
	root.add_child(camera)
	var players: Array[AudioStreamPlayer3D] = []
	for index in SOURCES:
		var player := AudioStreamPlayer3D.new()
		# Mirrors the starting rig of _setup_players() in load.gd.
		var ring := TAU * index / SOURCES
		player.position = Vector3(10.0 * cos(ring), 1.4 if index % 2 == 0 else 3.0, 10.0 * sin(ring))
		root.add_child(player)
		players.append(player)
	return {"camera": camera, "layouts": LoadScenarios.new(players, camera, SOURCES)}


## Never returns early: one report line per scenario, with the first diverging tick.
func _compare(scenario: String, rig: Dictionary) -> void:
	var worst_tick := -1
	var worst_gap := 0.0
	for tick in TICKS:
		# Mirrors _phase() in load.gd, which moves the camera before scoring the tick.
		var angle := TAU * float(tick % LISTENER_PERIOD) / LISTENER_PERIOD
		var camera: Camera3D = rig["camera"]
		camera.position = Vector3(0.7 * cos(angle), 1.4, 0.7 * sin(angle))
		var scores: Dictionary = rig["layouts"].scores(tick)
		var gap := _gap(_frames[scenario][tick], scores)
		if gap > worst_gap:
			worst_tick = tick
			worst_gap = gap
	if worst_gap > TOLERANCE:
		_fail("%s: tick %d deviates by %.6f dB (tolerance %.6f)" % [scenario, worst_tick, worst_gap, TOLERANCE])
	else:
		print(scenario, " layout replay: ", TICKS, " ticks match, largest gap ", str(worst_gap), " dB")


func _gap(expected: Array, scores: Dictionary) -> float:
	if scores.size() != expected.size():
		return INF
	var gap := 0.0
	for row: Array in expected:
		if not scores.has(int(row[0])):
			return INF
		gap = maxf(gap, absf(float(scores[int(row[0])]) - float(row[1])))
	return gap


func _fail(message: String) -> void:
	_failures += 1
	print("FAIL ", message)


func _report() -> void:
	print("reflection_budget_parity: ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _load_frames() -> Dictionary:
	var path := "res://_reflection_layout_frames.json"
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
