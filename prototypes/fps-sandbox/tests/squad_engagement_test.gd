extends SceneTree
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var squad := SquadEngagement.new()
	var pressure := _member(2, Vector3(0, 0, 10))
	var flank := _member(3, Vector3(2, 0, 12))
	var support := _member(4, Vector3(-8, 0, 8))
	var orders := squad.plan(pressure, flank, support, 0.0, 1.0)
	_expect(orders[2] == SquadEngagement.Order.PRESSURE and orders[3] == SquadEngagement.Order.HOLD,
		"Visible active pressure permits a short flank hold")
	orders = squad.plan(pressure, flank, support, 0.4, 1.0)
	_expect(orders[3] == SquadEngagement.Order.HOLD, "Hold persists for its bounded interval")
	orders = squad.plan(pressure, flank, support, 0.4, 1.0)
	_expect(orders[3] == SquadEngagement.Order.CROSS, "Flank released at the deadline")
	orders = squad.plan(pressure, flank, support, 0.4, 1.0)
	_expect(orders[3] == SquadEngagement.Order.CROSS, "Continuous contact cannot restart the hold")
	pressure.reloading = true
	pressure.ready = false
	orders = squad.plan(pressure, flank, support, 0.4, 1.0)
	_expect(orders[4] == SquadEngagement.Order.RELAY and orders[2] == SquadEngagement.Order.RELOAD_COVER,
		"Ready support takes over while pressure reloads")
	support.visible = false
	orders = squad.plan(pressure, flank, support, 0.4, 1.0)
	_expect(orders[3] == SquadEngagement.Order.RELAY, "Flanker can relay if support cannot see")
	pressure = _member(2, Vector3(0, 0, 10))
	flank = _member(3, Vector3(10, 0, 0))
	squad.reset()
	orders = squad.plan(pressure, flank, {}, 0.0, 1.0)
	_expect(orders[3] == SquadEngagement.Order.CROSS, "Separated firing angles release immediately")
	squad.reset()
	flank = _member(3, Vector3(2, 0, 12))
	pressure.recent_fire = false
	orders = squad.plan(pressure, flank, {}, 0.0, 1.0)
	_expect(orders[3] != SquadEngagement.Order.HOLD, "No hold without actual pressure fire")
	squad.reset()
	pressure.recent_fire = true
	flank.distance = 4.0
	orders = squad.plan(pressure, flank, {}, 0.0, 1.0)
	_expect(orders[3] != SquadEngagement.Order.HOLD, "No hold at close range")
	orders = squad.plan(pressure, flank, {}, 0.4, 0.0)
	_expect(orders[2] == SquadEngagement.Order.FREE and orders[3] == SquadEngagement.Order.FREE,
		"Zero coordination strength releases all orders")
	pressure.visible = false
	flank.visible = false
	orders = squad.plan(pressure, flank, {}, 2.0, 1.0)
	_expect(orders[2] == SquadEngagement.Order.FREE and orders[3] == SquadEngagement.Order.FREE,
		"Lost contact clears coordination")
	print("Squad engagement: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _member(id: int, position: Vector3) -> Dictionary:
	return {"id": id, "position": position, "observed": Vector3.ZERO,
		"distance": position.length(), "ready": true, "visible": true,
		"recent_fire": true, "reloading": false}


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
