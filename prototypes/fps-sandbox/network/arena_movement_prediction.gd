class_name ArenaMovementPrediction
extends RefCounted

const HISTORY_SIZE := 128
const REPLAY_LIMIT := 32
const POSITION_TOLERANCE := 0.07
const VELOCITY_TOLERANCE := 0.50
const Field = FpsController.MotionField

var corrections := 0
var correction_sum := 0.0
var max_correction := 0.0
var last_replay := 0
var pending_commands: int:
	get: return maxi(0, _latest - _confirmed)

var _body: FpsController
var _history: Array[Array] = []
var _latest := 0
var _confirmed := 0
var _pending: Array = []
var _must_reset := false


func setup(body: FpsController) -> void:
	_body = body
	_history.resize(HISTORY_SIZE)


func receive(ack: int, state: Array, reset: bool) -> void:
	_pending = [ack, state]
	_must_reset = _must_reset or reset


func clear() -> void:
	_history.clear()
	_history.resize(HISTORY_SIZE)
	_latest = 0
	_confirmed = 0
	_pending.clear()
	_must_reset = false
	last_replay = 0
	_camera().network_view_offset = Vector3.ZERO


func advance(sequence: int, input: Array, delta: float) -> void:
	if not _pending.is_empty():
		_reconcile(delta)
	_simulate(input, delta, false)
	_latest = sequence
	_history[sequence % HISTORY_SIZE] = [sequence, input, _body.capture_network_motion()]


func _reconcile(delta: float) -> void:
	var ack: int = _pending[0]
	var state: Array = _pending[1]
	_pending.clear()
	_confirmed = maxi(_confirmed, ack)
	if _must_reset:
		_must_reset = false
		clear()
		_confirmed = ack
		_body.restore_network_motion(state)
		_body.reset_physics_interpolation()
		return

	var predicted: Variant = _history[ack % HISTORY_SIZE]
	if predicted is Array and not predicted.is_empty() and predicted[0] == ack and _matches(predicted[2], state):
		last_replay = 0
		return

	var camera := _camera()
	var before := camera.global_position
	_body.restore_network_motion(state)
	last_replay = 0
	var oldest := maxi(ack + 1, _latest - REPLAY_LIMIT + 1)
	for sequence in range(oldest, _latest + 1):
		var item: Variant = _history[sequence % HISTORY_SIZE]
		if not item is Array or item.is_empty() or item[0] != sequence:
			continue
		_simulate(item[1], delta, true)
		item[2] = _body.capture_network_motion()
		last_replay += 1
	var offset := before - camera.global_position
	var distance := offset.length()
	corrections += 1
	correction_sum += distance
	max_correction = maxf(distance, max_correction)
	camera.network_view_offset = (camera.network_view_offset + offset).limit_length(0.23) if distance < 0.80 else Vector3.ZERO


func _matches(predicted: Array, state: Array) -> bool:
	var position_error: Vector3 = predicted[Field.POSITION] - state[Field.POSITION]
	var speed_error: Vector3 = predicted[Field.VELOCITY] - state[Field.VELOCITY]
	return position_error.length_squared() <= POSITION_TOLERANCE * POSITION_TOLERANCE \
		and speed_error.length_squared() <= VELOCITY_TOLERANCE * VELOCITY_TOLERANCE \
		and predicted[Field.POSTURE] == state[Field.POSTURE] and predicted[Field.GROUNDED] == state[Field.GROUNDED] \
		and absf(predicted[Field.HEIGHT] - state[Field.HEIGHT]) <= 0.06 \
		and absf(predicted[Field.SLIDE_TIME] - state[Field.SLIDE_TIME]) <= 0.05 \
		and absf(predicted[Field.STAMINA][0] - state[Field.STAMINA][0]) <= 0.05 \
		and predicted[Field.STAMINA][2] == state[Field.STAMINA][2] \
		and predicted[Field.STAMINA][3] == state[Field.STAMINA][3] \
		and predicted[Field.AIR_SOURCE] == state[Field.AIR_SOURCE] \
		and absf(predicted[Field.LEAN][1] - state[Field.LEAN][1]) <= 0.01 \
		and (predicted[Field.JUMP_PAD] as Vector2).is_equal_approx(state[Field.JUMP_PAD])


func _simulate(input: Array, delta: float, replayed: bool) -> void:
	var look: Vector2 = input[1]
	_body.set_network_intent(input[0], look.x, look.y, input[2], input[3], input[4], input[5], input[6], input[7])
	# A reconcile can restore an older equipment state. Resimulated ticks keep
	# the authoritative snapshot budget; the new live tick uses the latest
	# confirmed equipment, even if its change signal arrived before replay.
	if not replayed:
		var weapon := _body.get_node_or_null("GunplayWeapon") as GunplayWeapon
		if weapon != null:
			_body.stamina.set_armed(weapon.equipped)
	_body.lean.set_intent(int(input[8]) if input.size() > 8 else 0)
	_body.advance_network_motion(delta, replayed)


func _camera() -> FpsCameraEffects:
	return _body.first_person_camera as FpsCameraEffects
