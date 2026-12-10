class_name StaminaMeter
extends RefCounted

## Endurance budget of the movement abilities: sprinting drains it, a dodge roll,
## a slide entry and a jump spend it, and it recovers after a quiet delay.
##
## One authority for every cost and rate, so the four abilities cannot drift into
## four dialects of "tiredness". The state travels in the replicated motion
## contract (see FpsController.MotionField.STAMINA): the server and the client
## replay the same spend and the same recovery from the same restored budget, so a
## sprint or a roll refused on one side is refused on the other.
##
## `enabled` is the scene/test switch: a suite that asserts the pure movement
## contract turns the budget off instead of paying for it.

## Full bar, in stamina points. A rate below is points per second.
const MAXIMUM := 100.0
## Sprinting empties the bar in about five seconds.
const SPRINT_DRAIN := 18.0
## A dodge roll is the most expensive single move: roughly three per bar.
const ROLL_COST := 28.0
## Carrying a sprint into a slide costs less than the roll: it keeps momentum.
const SLIDE_COST := 18.0
const JUMP_COST := 12.0
const REGENERATION := 24.0
## Quiet time after the last spend before the bar recovers.
const REGENERATION_DELAY := 0.65
## A bar emptied by sprinting locks the abilities until this much has recovered,
## so the player feels the exhaustion instead of stuttering at zero.
const EXHAUSTED_THRESHOLD := 30.0

var enabled := true
var value := MAXIMUM
var stamina_base_capacity := MAXIMUM:
	set(next):
		var remaining := ratio()
		stamina_base_capacity = maxf(next, 1.0)
		value = remaining * capacity()
var stamina_unarmed_multiplier := 2.0:
	set(next):
		var remaining := ratio()
		stamina_unarmed_multiplier = maxf(next, 1.0)
		value = remaining * capacity()
var stamina_sprint_drain := SPRINT_DRAIN
var stamina_roll_cost := ROLL_COST
var stamina_slide_cost := SLIDE_COST
var stamina_jump_cost := JUMP_COST
var stamina_regeneration := REGENERATION
var stamina_regeneration_delay := REGENERATION_DELAY
var stamina_recovery_threshold := EXHAUSTED_THRESHOLD
var _armed := true
var _quiet := 0.0
var _exhausted := false


func ratio() -> float:
	return clampf(value / capacity(), 0.0, 1.0)


func capacity() -> float:
	return stamina_base_capacity * (1.0 if _armed else stamina_unarmed_multiplier)


func set_armed(armed: bool) -> void:
	if armed == _armed:
		return
	var remaining := ratio()
	_armed = armed
	value = remaining * capacity()


func is_exhausted() -> bool:
	return _exhausted


## @return true when an action costing `cost` may start right now.
func allows(cost: float = 0.0) -> bool:
	return not enabled or (not _exhausted and value >= cost)


## @return true when the cost was paid.
func spend(cost: float) -> bool:
	if not enabled:
		return true
	if not allows(cost):
		return false
	_consume(cost)
	return true


## Continuous drain, paid once per motion step by the sprint.
func drain(amount: float) -> void:
	if enabled and amount > 0.0:
		_consume(amount)


## @param sprinting true while the body actually sprints this step: it drains the
## bar and suspends the recovery until the sprint ends.
func advance(delta: float, sprinting: bool) -> void:
	if not enabled:
		return
	_quiet = maxf(0.0, _quiet - delta)
	if sprinting and value > 0.0:
		_consume(stamina_sprint_drain * delta)
	if sprinting or _quiet > 0.0:
		return
	value = minf(capacity(), value + stamina_regeneration * delta)
	if _exhausted and ratio() * 100.0 >= stamina_recovery_threshold:
		_exhausted = false


func refill() -> void:
	value = capacity()
	_quiet = 0.0
	_exhausted = false


func capture() -> Array:
	return [value, _quiet, _exhausted, _armed]


func restore(state: Array) -> void:
	value = state[0]
	_quiet = state[1]
	_exhausted = state[2]
	_armed = state[3]


func _consume(amount: float) -> void:
	value = maxf(0.0, value - amount)
	_quiet = stamina_regeneration_delay
	if value <= 0.0001:
		_exhausted = true
