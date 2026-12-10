class_name LeanInput
extends RefCounted

## Shoulder press arbitration is isolated from InputMap so timing, toggles
## and cancellation can be tested without synthetic device events.
var shoulder_down := false
var shoulder_elapsed := 0.0
var shoulder_long := false
var toggled_side := 0
var toggled_context := false
var auto_side := 0
var _candidate := 0
var _candidate_time := 0.0


func press_shoulder() -> void:
	if not shoulder_down:
		shoulder_down = true
		shoulder_elapsed = 0.0
		shoulder_long = false


func release_shoulder() -> bool:
	var swap := shoulder_down and not shoulder_long
	shoulder_down = false
	shoulder_elapsed = 0.0
	shoulder_long = false
	return swap


func advance_shoulder(delta: float, threshold: float, toggle: bool) -> void:
	if not shoulder_down or shoulder_long:
		return
	shoulder_elapsed += delta
	if shoulder_elapsed >= threshold:
		shoulder_long = true
		if toggle:
			toggle_context()


func toggle_direction(side: int) -> void:
	toggled_context = false
	toggled_side = 0 if toggled_side == side else side


func toggle_context() -> void:
	toggled_side = 0
	toggled_context = not toggled_context


func manual_side(left: bool, right: bool, context: bool, shoulder: int, toggle: bool) -> int:
	if toggle:
		return shoulder if toggled_context else toggled_side
	if left or right:
		return int(right) - int(left)
	return shoulder if context or shoulder_long else 0


func update_auto(candidate: int, delta: float, delay: float) -> int:
	if candidate != _candidate:
		_candidate = candidate
		_candidate_time = 0.0
	_candidate_time += delta
	if candidate == 0 or candidate != auto_side:
		auto_side = candidate if _candidate_time >= delay else 0
	return auto_side


func reset() -> void:
	shoulder_down = false
	shoulder_elapsed = 0.0
	shoulder_long = false
	toggled_side = 0
	toggled_context = false
	auto_side = 0
	_candidate = 0
	_candidate_time = 0.0
