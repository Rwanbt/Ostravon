class_name LeanController
extends RefCounted

## Normalised lean is part of authoritative movement; only intent is supplied
## by local controls. A player cannot choose their own reach or collision limit.
var lean_max_angle := 15.0
var lean_max_offset := 0.25
var lean_enter_time := 0.15
var lean_exit_time := 0.12
var lean_collision_margin := 0.05
var lean_cover_hysteresis := 0.10

var requested := 0
var amount := 0.0
var allowed_amount := 0.0
var _probe := LeanCoverProbe.new()


func set_intent(side: int) -> void:
	requested = clampi(side, -1, 1)


func advance(body: FpsController, delta: float, _direction: Vector2, sprinting: bool) -> void:
	if not permitted(body) or sprinting:
		amount = 0.0
		allowed_amount = 0.0
		return
	allowed_amount = _probe.clear_fraction(body, requested, lean_max_offset, lean_collision_margin)
	var target := float(requested) * allowed_amount
	var duration := lean_exit_time if absf(target) < absf(amount) else lean_enter_time
	amount = move_toward(amount, target, delta / maxf(duration, 0.001))
	# Revalidate the actual side even while returning to neutral or changing
	# direction: a moving body must never drag a leaned head through a wall.
	var safe := _probe.clear_fraction(body, int(signf(amount)), lean_max_offset, lean_collision_margin)
	amount = clampf(amount, -safe, safe)


static func permitted(body: FpsController) -> bool:
	return not body.swimming and not body.floating_prone and body.get_movement_state() in [
		FpsController.State.IDLE, FpsController.State.WALKING, FpsController.State.CROUCHED]


func offset() -> float:
	return amount * lean_max_offset


func angle() -> float:
	return deg_to_rad(lean_max_angle) * amount


## Upper body bends progressively from the pelvis, leaving leg zones planted.
func zone_offset(normalised_height: float) -> float:
	return offset() * clampf((normalised_height - 0.45) / 0.469, 0.0, 1.0)


func auto_candidate(body: FpsController, distance: float, preferred_side: int, smart: bool, active_side: int) -> int:
	if not permitted(body):
		return 0
	var reach := distance + (lean_cover_hysteresis if active_side != 0 else 0.0)
	return _probe.find_side(body, reach, preferred_side, smart, lean_max_offset, lean_collision_margin)


func capture() -> Array:
	return [requested, amount]


func restore(state: Array) -> void:
	requested = clampi(int(state[0]), -1, 1)
	amount = clampf(float(state[1]), -1.0, 1.0)
	allowed_amount = absf(amount)


func reset() -> void:
	requested = 0
	amount = 0.0
	allowed_amount = 0.0
