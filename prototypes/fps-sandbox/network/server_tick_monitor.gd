class_name ServerTickMonitor
extends Node

## Logs the dedicated server's per-tick compute time as P50/P95/P99 over a
## sliding window. Budgets: P95 <= 12 ms, P99 <= one 60 Hz tick (16.67 ms).
## A tick spans every node's _physics_process, from this node (first) to its
## TickEnd child (last), so the simulation code stays untouched. Godot's own
## TIME_PHYSICS_PROCESS monitor is a per-second maximum, logged as engine_max_ms.

const WINDOW_TICKS := 600
const REPORT_EVERY_TICKS := 600
const P95_BUDGET_MS := 12.0
const P99_BUDGET_MS := 1000.0 / 60.0
const LOG_PREFIX := "TICK_STATS"
const FIRST_PRIORITY := -1000000
const LAST_PRIORITY := 1000000

var _samples := PackedFloat32Array()
var _next_sample := 0
var _ticks_since_report := 0
var _tick_start_usec := 0


class TickEnd extends Node:
	var monitor: ServerTickMonitor

	func _physics_process(_delta: float) -> void:
		monitor._end_tick()


func _ready() -> void:
	process_physics_priority = FIRST_PRIORITY
	var end := TickEnd.new()
	end.monitor = self
	end.process_physics_priority = LAST_PRIORITY
	add_child(end)


func _physics_process(_delta: float) -> void:
	_tick_start_usec = Time.get_ticks_usec()


func _end_tick() -> void:
	record((Time.get_ticks_usec() - _tick_start_usec) / 1000.0)
	_ticks_since_report += 1
	if _ticks_since_report >= REPORT_EVERY_TICKS:
		_ticks_since_report = 0
		var engine_max := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		print("%s engine_max_ms=%.3f" % [format_report(summary()), engine_max])


func record(milliseconds: float) -> void:
	if _samples.size() < WINDOW_TICKS:
		_samples.append(milliseconds)
	else:
		_samples[_next_sample] = milliseconds
	_next_sample = (_next_sample + 1) % WINDOW_TICKS


## Returns p50, p95, p99, max (milliseconds) and the sample count.
func summary() -> Dictionary:
	var sorted := _samples.duplicate()
	sorted.sort()
	return {
		"p50": percentile(sorted, 0.50), "p95": percentile(sorted, 0.95),
		"p99": percentile(sorted, 0.99), "max": sorted[-1] if not sorted.is_empty() else 0.0,
		"samples": sorted.size(),
	}


## Nearest-rank percentile of an ascending array; 0 when empty.
static func percentile(sorted: PackedFloat32Array, fraction: float) -> float:
	if sorted.is_empty():
		return 0.0
	var rank := clampi(ceili(fraction * sorted.size()), 1, sorted.size())
	return sorted[rank - 1]


static func within_budget(stats: Dictionary) -> bool:
	return stats["p95"] <= P95_BUDGET_MS and stats["p99"] <= P99_BUDGET_MS


static func format_report(stats: Dictionary) -> String:
	return "%s p50_ms=%.3f p95_ms=%.3f p99_ms=%.3f max_ms=%.3f samples=%d budget=%s" % [
		LOG_PREFIX, stats["p50"], stats["p95"], stats["p99"], stats["max"], stats["samples"],
		"ok" if within_budget(stats) else "exceeded"]
