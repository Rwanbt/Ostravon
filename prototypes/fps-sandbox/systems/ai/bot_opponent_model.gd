class_name BotOpponentModel
extends RefCounted
## Local, transient estimate derived only from direct visual samples. The
## model never reads the player's input, inventory, stats or hidden transform.
enum Style { UNKNOWN, STATIC, MOBILE, RUSHING, RETREATING }
const MIN_EVIDENCE := 1.2
const MAX_EVIDENCE := 5.0
const MAX_PREDICTION_DISTANCE := 3.0
const MAX_PREDICTION_AGE := 1.25

var evidence := 0.0
var speed := 0.0
var approach_speed := 0.0
var lateral_speed := 0.0
var _velocity := Vector3.ZERO
var _position := Vector3.ZERO
var _observation_age := INF


func reset() -> void:
	evidence = 0.0
	speed = 0.0
	approach_speed = 0.0
	lateral_speed = 0.0
	_velocity = Vector3.ZERO
	_position = Vector3.ZERO
	_observation_age = INF


func advance(delta: float) -> void:
	_observation_age += delta
	if _observation_age > 0.35:
		evidence = maxf(0.0, evidence - delta * 0.45)


func observe(sense: BotPerception, observer: Vector3, interval: float) -> void:
	if not sense.visible or sense.source != &"vision":
		return
	var movement := Vector3(sense.velocity.x, 0.0, sense.velocity.z).limit_length(12.0)
	var toward := observer - sense.position
	toward.y = 0.0
	var closing := movement.dot(toward.normalized())
	var lateral := (movement - toward.normalized() * closing).length()
	var blend := 1.0 - exp(-interval / 0.8)
	if evidence <= 0.0:
		speed = movement.length()
		approach_speed = closing
		lateral_speed = lateral
		_velocity = movement
	else:
		speed = lerpf(speed, movement.length(), blend)
		approach_speed = lerpf(approach_speed, closing, blend)
		lateral_speed = lerpf(lateral_speed, lateral, blend)
		_velocity = _velocity.lerp(movement, blend)
	evidence = minf(MAX_EVIDENCE, evidence + interval)
	_position = sense.position
	_observation_age = 0.0


func style() -> Style:
	if evidence < MIN_EVIDENCE:
		return Style.UNKNOWN
	if speed < 1.1:
		return Style.STATIC
	if approach_speed > 2.4:
		return Style.RUSHING
	if approach_speed < -2.4:
		return Style.RETREATING
	if speed >= 2.0:
		return Style.MOBILE
	return Style.UNKNOWN


func distance_multiplier(strength: float) -> float:
	var value := 1.0
	match style():
		Style.RUSHING: value = 1.25
		Style.RETREATING: value = 0.85
		Style.STATIC: value = 0.90
	return lerpf(1.0, value, clampf(strength, 0.0, 1.0))


func lateral_multiplier(strength: float) -> float:
	var value := 1.0
	match style():
		Style.STATIC: value = 1.15
		Style.RUSHING: value = 1.20
		Style.MOBILE: value = 0.85
	return lerpf(1.0, value, clampf(strength, 0.0, 1.0))


func predict(sense: BotPerception, horizon: float) -> Vector3:
	if not sense.known or sense.source != &"vision" or evidence < MIN_EVIDENCE:
		return sense.position
	if _observation_age > MAX_PREDICTION_AGE or _position.distance_to(sense.position) > 0.1:
		return sense.position
	# Bound extrapolation in time and space. This is a search hypothesis,
	# never a firing target.
	var duration := minf(MAX_PREDICTION_AGE, minf(sense.age + horizon, horizon * 2.0))
	return sense.position + (_velocity * duration).limit_length(MAX_PREDICTION_DISTANCE)
