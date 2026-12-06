class_name ArenaNetworkConditions
extends RefCounted

const MAX_MESSAGES := 256

var rtt_ms := 0
var jitter_ms := 0
var loss_percent := 0.0
var dropped := 0

var _random := RandomNumberGenerator.new()
var _pending: Array[Array] = []
var _reliable_due := [0, 0]


func configure(round_trip: int, jitter: int, loss: float) -> void:
	rtt_ms = clampi(round_trip, 0, 150)
	jitter_ms = clampi(jitter, 0, 60)
	loss_percent = clampf(loss, 0.0, 50.0)


func is_active() -> bool:
	return rtt_ms > 0 or jitter_ms > 0 or loss_percent > 0.0


func offer(deliver: Callable, incoming: bool, reliable: bool = false) -> void:
	if not reliable and loss_percent > 0.0 and _random.randf() * 100.0 < loss_percent:
		dropped += 1
		return
	if rtt_ms == 0 and jitter_ms == 0:
		deliver.call()
		return
	if _pending.size() >= MAX_MESSAGES:
		if not reliable:
			dropped += 1
			return
		var discard := _first_unreliable()
		if discard < 0:
			# Preserve already scheduled reliable messages and release them in order.
			for message: Array in _pending:
				message[1].call()
			_pending.clear()
			_reliable_due = [0, 0]
		else:
			_pending.remove_at(discard)
			dropped += 1
	var delay := maxi(0, int(rtt_ms * 0.5) + _random.randi_range(-jitter_ms, jitter_ms))
	var due := Time.get_ticks_msec() + delay
	if reliable:
		var direction := int(incoming)
		due = maxi(due, _reliable_due[direction])
		_reliable_due[direction] = due
	_pending.append([due, deliver, reliable])


func _first_unreliable() -> int:
	for index in _pending.size():
		if not _pending[index][2]:
			return index
	return -1


func advance() -> void:
	var now := Time.get_ticks_msec()
	var index := 0
	while index < _pending.size():
		var message := _pending[index]
		if int(message[0]) > now:
			index += 1
			continue
		_pending.remove_at(index)
		message[1].call()


func clear() -> void:
	_pending.clear()
	_reliable_due = [0, 0]
	dropped = 0
