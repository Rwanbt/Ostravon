class_name ArenaTrainingPanel
extends PanelContainer

signal applied(config: ArenaTrainingConfig)
signal cancelled

const MENU_THEME := preload("res://ui/design_system/ostravon_theme.tres")
## The results view has no focusable row, so its focused scroll consumes the
## D-pad itself; the step keeps one press readable on a 648p viewport.
const RESULTS_SCROLL_STEP := 64.0

var _fields: Dictionary[String, Control] = {}
var _rows: VBoxContainer
var _report: Label
var _apply: Button
var _cancel: Button
var _exercise_description: Label
var _config_scroll: ScrollContainer
var _results_scroll: ScrollContainer
var _results_rows: VBoxContainer
var _metrics: GridContainer
var _config_tab: Button
var _results_tab: Button
var _reset: Button
var _results_active := false
var _comparison: Label
var _result_title: Label
var _details: VBoxContainer


func _ready() -> void:
	MenuFocus.install_gamepad_ui_actions()
	theme = MENU_THEME
	theme_type_variation = &"MenuPanel"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 48
	offset_right = -48
	offset_top = 30
	offset_bottom = -30
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)
	var header := preload("res://ui/design_system/menu_header.tscn").instantiate() as Control
	header.set("context_text", "ARENA / SOLO")
	header.custom_minimum_size.y = 58
	layout.add_child(header)
	var tabs := HBoxContainer.new()
	layout.add_child(tabs)
	var group := ButtonGroup.new()
	_config_tab = _tab("Configuration", group, tabs)
	_results_tab = _tab("Résultats", group, tabs)
	_config_tab.pressed.connect(func(): _show_results(false))
	_results_tab.pressed.connect(func(): _show_results(true))
	_config_scroll = _scroll(layout)
	_rows = _column(_config_scroll)
	_heading("EXERCICE")
	_option("exercise", "Objectif", ArenaTrainingConfig.EXERCISE_LABELS)
	_exercise_description = Label.new()
	_exercise_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_exercise_description.theme_type_variation = &"MutedLabel"
	_rows.add_child(_exercise_description)
	_number("duration_seconds", "Durée (secondes)", 30.0, 300.0, 15.0)
	_heading("CONFIGURATION DU COMBAT")
	_option("bot_count", "Adversaires", ["Exploration libre", "1 vs 1", "1 vs 2", "1 vs 3"])
	_option("difficulty", "Difficulté", BotDifficulty.LABELS)
	_option("rounds", "Format", ["Combat continu", "Manches — élimination"])
	_option("arsenal", "Arsenal adverse", ["Aléatoire", "Pistolet", "SMG", "Fusil de précision", "Identique au joueur"])
	_check("projectiles", "Projectiles simulés (balistique)")
	_heading("RÉAPPARITION")
	_number("respawn_delay", "Délai (secondes)")
	_number("protection_time", "Immunité (secondes)")
	_check("safe_random_spawn", "Réapparition aléatoire sécurisée")
	_check("full_health", "Vie complète (sinon 50 %)")
	_check("restore_ammo", "Restaurer les munitions")
	_heading("COMPORTEMENT DE L’IA")
	_check("squad_coordination", "Coordination du squad")
	_check("advanced_mobility", "Déplacements avancés")
	_check("audio_perception", "Perception acoustique")
	(_fields["exercise"] as OptionButton).item_selected.connect(_exercise_changed)
	_exercise_changed(0)
	# The focusable configuration scroll sits between the tab strip and the
	# fields, so automatic Down navigation stops on it and never enters the
	# form. Point the tab straight at the first field.
	_config_tab.focus_neighbor_bottom = _config_tab.get_path_to(_fields["exercise"])
	_build_results(layout)
	var actions := HBoxContainer.new()
	layout.add_child(actions)
	_reset = Button.new()
	_reset.text = "Valeurs par défaut"
	_reset.pressed.connect(func(): _load_fields(ArenaTrainingConfig.new()))
	actions.add_child(_reset)
	_cancel = Button.new()
	_cancel.text = "Retour"
	_cancel.pressed.connect(func(): cancelled.emit())
	actions.add_child(_cancel)
	_apply = Button.new()
	_apply.text = "Démarrer / recommencer"
	_apply.theme_type_variation = &"PrimaryButton"
	_apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply.pressed.connect(_submit)
	actions.add_child(_apply)
	_show_results(false, false)
	hide()


func open(config: ArenaTrainingConfig, report: String, results: Dictionary = {}) -> void:
	_load_fields(config)
	_populate_results(config, report, results)
	show()
	_show_results(bool(results.get("completed", false)), false)
	if _results_active:
		_results_tab.grab_focus()
	else:
		(_fields["exercise"] as OptionButton).grab_focus()


func _tab(caption: String, group: ButtonGroup, parent: HBoxContainer) -> Button:
	var button := Button.new()
	button.text = caption
	button.theme_type_variation = &"NavigationButton"
	button.toggle_mode = true
	button.button_group = group
	button.custom_minimum_size.y = 40
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


func _scroll(parent: VBoxContainer) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.focus_mode = Control.FOCUS_ALL
	parent.add_child(scroll)
	return scroll


func _column(parent: Container) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	parent.add_child(column)
	return column


## The results cards are read-only labels, so the D-pad scrolls the focused
## results view directly. At either edge the focus returns to the active tab:
## letting the viewport navigate would land on the action bar below instead.
## The configuration view delegates pad left/right to the shared numeric hook.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not _results_active:
		if PadNumeric.handle(self, event):
			get_viewport().set_input_as_handled()
		return
	if not _results_scroll.has_focus():
		return
	var direction := 0
	if event.is_action_pressed(&"ui_down"):
		direction = 1
	elif event.is_action_pressed(&"ui_up"):
		direction = -1
	if direction == 0:
		return
	var bar := _results_scroll.get_v_scroll_bar()
	var limit := int(maxf(0.0, bar.max_value - bar.page))
	var target := clampi(_results_scroll.scroll_vertical + direction * int(RESULTS_SCROLL_STEP), 0, limit)
	if target == _results_scroll.scroll_vertical:
		# The action bar is the geometric neighbour below the view; return to
		# the active tab so A cannot restart the exercise by accident.
		_results_tab.grab_focus()
		get_viewport().set_input_as_handled()
		return
	_results_scroll.scroll_vertical = target
	get_viewport().set_input_as_handled()


func _show_results(active: bool, move_focus: bool = true) -> void:
	_results_active = active
	_config_scroll.visible = not active
	_results_scroll.visible = active
	_reset.visible = not active
	_config_tab.set_pressed_no_signal(not active)
	_results_tab.set_pressed_no_signal(active)
	if move_focus:
		(_results_tab if active else _config_tab).grab_focus()


func _label(parent: Container, value: String, variation: StringName = &"MutedLabel") -> Label:
	var label := Label.new()
	label.text = value
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label


func _build_results(parent: VBoxContainer) -> void:
	_results_scroll = _scroll(parent)
	_results_rows = _column(_results_scroll)
	_result_title = _label(_results_rows, "Résultats", &"HeadingLabel")
	_result_title.add_theme_font_size_override("font_size", 22)
	_metrics = GridContainer.new()
	_metrics.columns = 4
	_metrics.add_theme_constant_override("h_separation", 8)
	_metrics.add_theme_constant_override("v_separation", 8)
	_results_rows.add_child(_metrics)
	_details = _column(_results_rows)
	_label(_results_rows, "COMPARAISON HISTORIQUE", &"AccentLabel")
	_comparison = _label(_results_rows, "")
	_report = _label(_results_rows, "")
	_results_scroll.resized.connect(_update_metric_columns)


func _update_metric_columns() -> void:
	_metrics.columns = 4 if _results_scroll.size.x >= 780.0 else 2


func _clear_children(parent: Container) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _metric(caption: String, value: String, detail: String) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = &"AnalyticPanel"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_metrics.add_child(card)
	var column := _column(card)
	column.add_theme_constant_override("separation", 2)
	_label(column, caption, &"AccentLabel")
	var number := _label(column, value, &"MetricLabel")
	number.add_theme_font_size_override("font_size", 22)
	_label(column, detail)


func _populate_results(config: ArenaTrainingConfig, report: String, results: Dictionary) -> void:
	_clear_children(_metrics)
	_clear_children(_details)
	var metrics: Dictionary = results.get("metrics", {})
	var completed := bool(results.get("completed", false))
	_result_title.text = "%s / %s" % [ArenaTrainingConfig.EXERCISE_LABELS[config.exercise],
		"Terminé" if completed else "Session en cours" if not metrics.is_empty() else "Résultats"]
	var comparison := String(results.get("comparison", ""))
	_comparison.text = comparison if not comparison.is_empty() else ("Aucune comparaison disponible." if completed else "Comparaison disponible après un exercice chronométré terminé et comparable.")
	_report.visible = metrics.is_empty()
	_report.text = report if not report.is_empty() else "Aucun résultat disponible. Lancez une session depuis Configuration."
	if metrics.is_empty():
		return
	_build_metric_cards(metrics)
	_build_details(metrics, results, config)
	_update_metric_columns()


func _build_metric_cards(metrics: Dictionary) -> void:
	var shots := int(metrics.get("shots", 0))
	var hits := int(metrics.get("hits", 0))
	var deaths := int(metrics.get("deaths", 0))
	var kills := int(metrics.get("kills", 0))
	var elapsed := int(metrics.get("elapsed", 0))
	_metric("TEMPS", "%02d:%02d" % [elapsed / 60, elapsed % 60], "Durée effective")
	_metric("PRÉCISION", "%.1f %%" % float(metrics.get("accuracy", 0)) if shots > 0 else "—", "%d touches / %d tirs" % [hits, shots])
	_metric("ÉLIMINATIONS", str(kills), "%d morts · K/D %s" % [deaths, "%.2f" % (float(kills) / deaths) if deaths > 0 else "—"])
	_metric("DÉGÂTS / MIN", "%.0f" % float(metrics.get("damage_per_minute", 0)), "%.0f infligés / %.0f reçus" % [metrics.get("damage_dealt", 0), metrics.get("damage_received", 0)])
	_metric("TIRS À LA TÊTE", "%.1f %%" % float(metrics.get("headshot_rate", 0)) if hits > 0 else "—", "%d touches tête" % int(metrics.get("head_hits", 0)))
	_metric("SURVIE", "%.1f s" % float(metrics.get("best_survival", 0)), "Moy. %s" % ("%.1f s" % float(metrics.get("mean_survival", 0)) if deaths > 0 else "—"))
	_metric("DÉPLACEMENT", "%.0f m" % float(metrics.get("distance", 0)), "%.1f s en mouvement" % float(metrics.get("moving_seconds", 0)))
	_metric("SÉRIE MAX.", str(int(metrics.get("best_streak", 0))), "Éliminations consécutives")


func _build_details(metrics: Dictionary, results: Dictionary, config: ArenaTrainingConfig) -> void:
	if config.rounds:
		_label(_details, "Manches : %d gagnées / %d perdues" % [results.get("wins", 0), results.get("losses", 0)], &"DataLabel")
	_label(_details, "PERFORMANCE PAR ARME", &"AccentLabel")
	var weapons: Dictionary = metrics.get("weapons", {})
	var has_weapons := false
	for slot: int in [0, 1, 2, -1]:
		var row: Dictionary = weapons.get(str(slot), {})
		var shots := int(row.get("shots", 0))
		if shots <= 0:
			continue
		has_weapons = true
		var caption: String = ["Pistolet", "SMG", "Fusil de précision"][slot] if slot >= 0 else "Arme non attribuée"
		var hits := int(row.get("hits", 0))
		_label(_details, "%s  ·  %d/%d  ·  %.1f %%  ·  %.0f dégâts  ·  %d élim." % [caption, hits, shots, 100.0 * hits / shots, row.get("damage", 0), row.get("kills", 0)], &"DataLabel")
	if not has_weapons:
		_label(_details, "Aucun tir enregistré.")
	if int(metrics.get("melee_hits", 0)) > 0:
		_label(_details, "Corps à corps : %d touches / %d éliminations" % [metrics.melee_hits, metrics.get("melee_kills", 0)])
	if int(metrics.get("unresolved", 0)) > 0:
		_label(_details, "%d projectile(s) interrompu(s), inclus dans les tirs." % int(metrics.unresolved))


func _heading(value: String) -> void:
	var label := Label.new()
	label.text = value
	label.theme_type_variation = &"AccentLabel"
	_rows.add_child(label)


func _row(key: String, caption: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	control.custom_minimum_size.x = 230 if not control is CheckButton else 0
	row.add_child(control)
	_rows.add_child(row)
	_fields[key] = control


func _option(key: String, caption: String, options: Array) -> void:
	var option := OptionButton.new()
	for item: String in options:
		option.add_item(item)
	_row(key, caption, option)


func _number(key: String, caption: String, minimum: float = 0.0,
		maximum: float = 5.0, step: float = 0.1) -> void:
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	_row(key, caption, spin)


func _check(key: String, caption: String) -> void:
	var check := CheckButton.new()
	_row(key, caption, check)


func _load_fields(config: ArenaTrainingConfig) -> void:
	for key: String in _fields:
		var field := _fields[key]
		if field is OptionButton:
			field.select(int(config.get(key)))
		elif field is SpinBox:
			field.value = float(config.get(key))
		elif field is CheckButton:
			field.button_pressed = bool(config.get(key))
	_exercise_changed(int(config.exercise))


func _exercise_changed(index: int) -> void:
	var exercise := index as ArenaTrainingConfig.Exercise
	_exercise_description.text = ArenaTrainingConfig.EXERCISE_DESCRIPTIONS[index]
	var duration := _fields["duration_seconds"] as SpinBox
	duration.editable = exercise != ArenaTrainingConfig.Exercise.FREE
	var count := _fields["bot_count"] as OptionButton
	count.disabled = exercise in [ArenaTrainingConfig.Exercise.DUEL, ArenaTrainingConfig.Exercise.SURVIVAL]
	count.set_item_disabled(0, exercise != ArenaTrainingConfig.Exercise.FREE)
	if exercise == ArenaTrainingConfig.Exercise.DUEL:
		count.select(1)
	elif exercise == ArenaTrainingConfig.Exercise.SURVIVAL:
		count.select(3)
	elif exercise == ArenaTrainingConfig.Exercise.AIM and count.selected == 0:
		count.select(1)
	var format := _fields["rounds"] as OptionButton
	format.disabled = exercise != ArenaTrainingConfig.Exercise.FREE
	if format.disabled:
		format.select(0)


func _submit() -> void:
	var data := {}
	for key: String in _fields:
		var field := _fields[key]
		if field is OptionButton:
			data[key] = field.selected if key != "rounds" else field.selected == 1
		elif field is SpinBox:
			data[key] = field.value
		elif field is CheckButton:
			data[key] = field.button_pressed
	applied.emit(ArenaTrainingConfig.from_data(data))
