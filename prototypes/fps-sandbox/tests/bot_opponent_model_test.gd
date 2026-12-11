extends SceneTree
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var model := BotOpponentModel.new()
	var sense := BotPerception.new()
	sense.known = true
	sense.visible = true
	sense.source = &"vision"
	sense.position = Vector3(0, 0, 10)
	sense.velocity = Vector3(0, 0, -6)
	sense.age = 0.0
	for i in 5:
		model.observe(sense, Vector3.ZERO, 0.1)
	_expect(model.style() == BotOpponentModel.Style.UNKNOWN, "Insufficient evidence does not classify the player")
	for i in 20:
		model.observe(sense, Vector3.ZERO, 0.1)
	_expect(model.style() == BotOpponentModel.Style.RUSHING, "Sustained approach is recognized")
	_expect(model.distance_multiplier(1.0) > 1.0 and model.distance_multiplier(0.0) == 1.0,
		"Approaching opponent increases desired distance only when adaptation is enabled")
	var previous := sense.position
	sense.visible = false
	sense.age = 0.3
	model.advance(0.3)
	var prediction := model.predict(sense, 0.75)
	_expect(prediction.z < previous.z and prediction.distance_to(previous) <= 3.0001,
		"Search hypothesis uses bounded observed movement")
	_expect(model.predict(sense, 0.0) == previous, "Zero anticipation yields exactly the last seen position")
	sense.velocity = Vector3(20, 0, 0)
	model.observe(sense, Vector3.ZERO, 1.0)
	_expect(model.predict(sense, 0.75) == prediction, "Invisible target velocity cannot update the model")
	sense.source = &"sound"
	_expect(model.predict(sense, 0.75) == previous, "Sound cannot create a predicted visual trajectory")
	sense.source = &"squad"
	_expect(model.predict(sense, 0.75) == previous, "Squad relay does not invent a trajectory")
	sense.source = &"vision"
	model.advance(2.0)
	_expect(model.predict(sense, 0.75) == previous, "Stale direction cannot drive the search")
	model.advance(20.0)
	_expect(model.style() == BotOpponentModel.Style.UNKNOWN, "Style evidence decays without observations")
	model.reset()
	sense.visible = true
	sense.velocity = Vector3(6, 0, 0)
	for i in 30:
		model.observe(sense, Vector3.ZERO, 0.1)
	_expect(model.style() == BotOpponentModel.Style.MOBILE, "Lateral motion is recognized")
	sense.velocity = Vector3.ZERO
	for i in 50:
		model.observe(sense, Vector3.ZERO, 0.1)
	_expect(model.style() == BotOpponentModel.Style.STATIC, "Model adapts to a changed movement pattern")
	model.reset()
	sense.velocity = Vector3(0, 0, 6)
	for i in 30:
		model.observe(sense, Vector3.ZERO, 0.1)
	_expect(model.style() == BotOpponentModel.Style.RETREATING, "Retreating movement is recognized")
	model.reset()
	_expect(model.style() == BotOpponentModel.Style.UNKNOWN and model.predict(sense, 1.0) == previous,
		"Life reset clears learned style and positional hypothesis")
	print("Opponent model: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
