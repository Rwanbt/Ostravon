class_name SquadEngagement
extends RefCounted
## A short engagement plan, based on the squad's own readiness and observed
## contact. No mandatory firing window: local visibility and weapon rules win.
enum Order { FREE, PRESSURE, APPROACH, HOLD, CROSS, RELAY, RELOAD_COVER }
const CONTACT_GRACE := 1.5
const MAX_HOLD := 0.8
const CROSS_DOT := 0.70710678
const CLOSE_RANGE := 5.0

var _contact_age := INF
var _hold_age := 0.0
var _contact_started := false
var _released := false
var _roster: Array[int] = []


func reset() -> void:
	_contact_age = INF
	_hold_age = 0.0
	_contact_started = false
	_released = false
	_roster.clear()


func plan(pressure: Dictionary, flank: Dictionary, support: Dictionary,
		delta: float, intensity: float) -> Dictionary:
	var roster: Array[int] = []
	for member: Dictionary in [pressure, flank, support]:
		if not member.is_empty():
			roster.append(int(member.id))
	roster.sort()
	if roster != _roster:
		reset()
		_roster = roster
	var orders := {}
	for id: int in roster:
		orders[id] = Order.FREE
	if intensity <= 0.0 or pressure.is_empty() or flank.is_empty():
		reset()
		return orders
	var any_contact := bool(pressure.visible) or bool(flank.visible) or bool(support.get("visible", false))
	_contact_age = 0.0 if any_contact else _contact_age + delta
	if _contact_age >= CONTACT_GRACE:
		_contact_started = false
		_released = false
		_hold_age = 0.0
		return orders
	if not _contact_started:
		_contact_started = true
		_hold_age = 0.0
	else:
		_hold_age += delta
	orders[pressure.id] = Order.PRESSURE
	orders[flank.id] = Order.APPROACH
	if _needs_relay(pressure):
		_released = true
		var alternate := support if bool(support.get("ready", false)) and bool(support.get("visible", false)) else flank
		if bool(alternate.ready) and bool(alternate.visible):
			orders[alternate.id] = Order.RELAY
			orders[pressure.id] = Order.RELOAD_COVER
		return orders
	if _cross_ready(pressure, flank) or _hold_age >= MAX_HOLD * intensity:
		_released = true
	if _released:
		orders[flank.id] = Order.CROSS
		if not support.is_empty() and bool(support.ready) and bool(support.visible):
			orders[support.id] = Order.PRESSURE
	elif bool(pressure.ready) and bool(pressure.visible) and bool(pressure.recent_fire) \
			and bool(flank.ready) and bool(flank.visible) and float(flank.distance) > CLOSE_RANGE:
		orders[flank.id] = Order.HOLD
	return orders


func _needs_relay(member: Dictionary) -> bool:
	return bool(member.reloading) or not bool(member.ready)


func _cross_ready(pressure: Dictionary, flank: Dictionary) -> bool:
	if not bool(pressure.visible) or not bool(flank.visible):
		return false
	var observed: Vector3 = pressure.observed
	var first: Vector3 = pressure.position - observed
	var second: Vector3 = flank.position - observed
	first.y = 0.0
	second.y = 0.0
	if first.length() < CLOSE_RANGE or second.length() < CLOSE_RANGE:
		return true
	return first.normalized().dot(second.normalized()) <= CROSS_DOT
