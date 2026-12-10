extends RefCounted
## Dynamic-profile source layouts for nexus/load.gd, extracted so the load script stays within
## its size budget. Every layout here mirrors a generator in reflection_budget.py;
## nexus/load_scenarios_parity.gd replays the reference frames through scores() and fails on drift.

const HZ := 60
const REALISTIC_SOURCES := 32
const REALISTIC_RING_M := 10.0
const REALISTIC_SWEEP_S := Vector2(2.5, 4.5)
const REALISTIC_EXTENT_M := Vector2(2.0, 4.0)
const REALISTIC_LISTENER_M := Vector2(3.0, 2.0)
const REALISTIC_LISTENER_X_S := 14.0
const REALISTIC_LISTENER_Y_S := 19.0
const REALISTIC_IMPORTANCE := [0.05, 1.0, 0.05, 0.05, 0.05, 0.5, 0.05, 0.05]
const AGITATED_RADIUS_M := 14.0
const AGITATED_DRIFT_M := 11.0
const AGITATED_PERIOD_S := 8.0
const LISTENER_RADIUS_M := 0.7
const LISTENER_PERIOD_TICKS := 240

## WHY preloaded rather than injected: a preloaded constant carries a known script type, so the
## compiler checks every selector member used below. An injected field would be dynamic and a
## misspelled member would only fail at runtime.
const _budget := preload("res://reflection_budget.gd")

var _players: Array[AudioStreamPlayer3D]
var _camera: Camera3D
var _count := 0
## Layout of the dynamic profile: "agitated" radial drift (default) or "realistic" slow orbit.
var scenario := "agitated"
# WHY cached: GDScript cannot recover a seed from its generator, and reusing the
# stream would reshuffle the layout every frame.
var sweeps: Array[float] = []
var extents: Array[float] = []


func _init(players: Array[AudioStreamPlayer3D], camera: Camera3D, count: int) -> void:
	_players = players
	_camera = camera
	_count = count


## Scores of the selected dynamic layout; "realistic" keeps a few important sources.
func scores(absolute: int) -> Dictionary:
	return realistic_scores(absolute) if scenario == "realistic" else agitated_scores(absolute)


## Sources drift radially (3-25 m, 8 s period, per-source phase) so audibility ranks change;
## mirrors agitated_sources() in the reference.
func agitated_scores(absolute: int) -> Dictionary:
	var scores := {}
	for index in _count:
		var angle := TAU * index / _count
		var radius := AGITATED_RADIUS_M + AGITATED_DRIFT_M * sin(TAU * (float(absolute) / (AGITATED_PERIOD_S * HZ) + float(index) / _count))
		var player := _players[index] as Node3D
		player.position = Vector3(radius * cos(angle), player.position.y, radius * sin(angle))
		# WHY in the plane: load.gd lifts the camera to y = 1.4, so a 3D distance adds a 1.4 m
		# term no source height can justify and departs from agitated_sources() in the reference.
		var flat := Vector2(player.position.x - _camera.position.x, player.position.z - _camera.position.z)
		scores[index] = _budget.audibility_db(maxf(1.0, flat.length()), 0.0, 0.0, false)
	return scores


## Slow orbit with gameplay importance; mirrors realistic_sources() in the reference.
func realistic_scores(absolute: int) -> Dictionary:
	if sweeps.is_empty():
		_seed_layout()
	var listener_x := REALISTIC_LISTENER_M.x * sin(TAU * absolute / (REALISTIC_LISTENER_X_S * HZ))
	var listener_y := REALISTIC_LISTENER_M.y * cos(TAU * absolute / (REALISTIC_LISTENER_Y_S * HZ))
	var listener := Vector2(listener_x, listener_y)
	var scores := {}
	for index in _count:
		var angle := TAU * index / _count
		var radius := REALISTIC_RING_M + extents[index] * sin(TAU * absolute / (sweeps[index] * HZ) + angle)
		var player := _players[index] as Node3D
		player.position = Vector3(radius * cos(angle), player.position.y, radius * sin(angle))
		# WHY not distance_to(): the reference measures in the plane, and the rig keeps
		# sources 1.4 m above the listener, so a 3D distance would reorder the ring.
		var flat := listener - Vector2(player.position.x, player.position.z)
		var importance: float = REALISTIC_IMPORTANCE[index % REALISTIC_IMPORTANCE.size()]
		scores[index] = _budget.audibility_db(maxf(1.0, flat.length()), 0.0, importance, false)
	return scores


## Draws the layout parameters once per run, in the reference's order: one sweep and one extent
## per source, interleaved (draws[2i] / draws[2i + 1]). Mirrors realistic_sources() there.
func _seed_layout() -> void:
	var draws: Array = _budget.lcg(_budget.LCG_SEED, 2 * REALISTIC_SOURCES)
	for index in REALISTIC_SOURCES:
		var sweep: float = _budget.unit(draws[2 * index])
		var extent: float = _budget.unit(draws[2 * index + 1])
		sweeps.append(lerpf(REALISTIC_SWEEP_S.x, REALISTIC_SWEEP_S.y, sweep))
		extents.append(lerpf(REALISTIC_EXTENT_M.x, REALISTIC_EXTENT_M.y, extent))
