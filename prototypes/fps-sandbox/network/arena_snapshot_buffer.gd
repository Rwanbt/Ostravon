class_name ArenaSnapshotBuffer
extends RefCounted

const LIMIT := 12
const INTERPOLATION_TICKS := 6.0

var before: Array = []
var after: Array = []
var weight := 0.0

var _samples: Array[Array] = []
var _cursor := 0.0


func add(tick: int, sample: Array, reset: bool) -> void:
	if reset:
		_samples.clear()
	if _samples.is_empty():
		_cursor = float(tick) - INTERPOLATION_TICKS
	elif tick <= int(_samples.back()[0]):
		return
	_samples.append([tick, sample])
	if _samples.size() > LIMIT:
		_samples.pop_front()


func advance(delta: float) -> bool:
	if _samples.is_empty():
		return false
	var newest := float(_samples.back()[0])
	_cursor = clampf(_cursor + delta * Engine.physics_ticks_per_second,
		newest - INTERPOLATION_TICKS * 2.0, newest)
	while _samples.size() > 2 and float(_samples[1][0]) <= _cursor:
		_samples.pop_front()
	var left: Array = _samples[0]
	var right: Array = _samples[1] if _samples.size() > 1 else left
	before = left[1]
	after = right[1]
	var span := float(right[0]) - float(left[0])
	weight = clampf((_cursor - float(left[0])) / span, 0.0, 1.0) if span > 0.0 else 0.0
	return true
