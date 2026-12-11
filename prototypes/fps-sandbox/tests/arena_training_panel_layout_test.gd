extends SceneTree

var _failures := 0
var _checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var panel := ArenaTrainingPanel.new()
	root.add_child(panel)
	var config := ArenaTrainingConfig.new()
	config.exercise = ArenaTrainingConfig.Exercise.SURVIVAL
	config.normalize()
	var stats := ArenaTrainingStats.new()
	stats.elapsed = 60.0
	stats.shots = 20
	stats.hits = 10
	stats.kills = 3
	stats.deaths = 1
	stats.weapon_stats[0] = {"shots": 20, "hits": 10, "damage": 100.0, "kills": 3, "head_hits": 0}
	var results := {"metrics": stats.snapshot(), "completed": true,
		"comparison": "Session comparable précédente : précision +2.0 points", "wins": 0, "losses": 0}
	for resolution: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.content_scale_size = resolution
		root.size = resolution
		panel.open(config, "Legacy report", results)
		await _settle()
		_expect(panel._results_scroll.visible and not panel._config_scroll.visible, "Completed selects results")
		_expect(root.gui_get_focus_owner() == panel._results_tab, "Results keyboard focus")
		_expect(panel._metrics.get_child_count() == 8 and panel._comparison.text == results.comparison, "Eight cards and real history")
		_expect(panel._results_scroll.size.y >= 240.0, "Results viewport usable")
		_expect(panel._metrics.size.x <= panel._results_scroll.size.x, "Metrics fit scroll width")
		_expect(panel._apply.get_global_rect().end.y <= float(resolution.y), "Actions inside viewport")
		print("RESULTS ", resolution, " panel=", panel.size, " scroll=", panel._results_scroll.size, " grid=", panel._metrics.size, " columns=", panel._metrics.columns)
		panel._config_tab.pressed.emit()
		await _settle()
		_expect(panel._config_scroll.visible and not panel._results_scroll.visible, "Config tab switches")
		_expect(root.gui_get_focus_owner() == panel._config_tab, "Config keyboard focus")
		_expect(panel._rows.size.x <= panel._config_scroll.size.x and panel._config_scroll.size.y >= 240.0, "Config scroll fits")
		_expect((panel._fields["bot_count"] as OptionButton).disabled and (panel._fields["bot_count"] as OptionButton).selected == 3, "Survival lock retained")
		print("CONFIG ", resolution, " scroll=", panel._config_scroll.size, " rows=", panel._rows.size)
	panel.open(config, "Legacy report")
	await _settle()
	_expect(root.gui_get_focus_owner() == panel._fields["exercise"], "Legacy open config focus")
	panel._results_tab.pressed.emit()
	await _settle()
	_expect(panel._report.visible and panel._report.text == "Legacy report" and panel._metrics.get_child_count() == 0, "Legacy fallback and stale cards cleared")
	var emitted: Array[ArenaTrainingConfig] = []
	panel.applied.connect(func(value: ArenaTrainingConfig): emitted.append(value))
	panel._apply.pressed.emit()
	_expect(emitted.size() == 1 and emitted[0].exercise == config.exercise and emitted[0].bot_count == 3, "Submit retains config contract")
	panel.queue_free()
	await process_frame
	print("Arena panel layout: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)

func _settle() -> void:
	for frame in 5:
		await process_frame

func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)
