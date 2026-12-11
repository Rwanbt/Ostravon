class_name ArenaAiTuningPanel
extends VBoxContainer

var _session: ArenaTrainingSession
var _fields: Dictionary[String, SpinBox] = {}
var _title: Label
var _status: Label
var _diagnostics: Label
var _debug: CheckButton
var _profile_navigation: CheckButton
var _navigation_status: Label


func setup(session: ArenaTrainingSession) -> void:
	_session = session
	_title = Label.new()
	add_child(_title)
	_diagnostics = Label.new()
	_diagnostics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diagnostics.theme_type_variation = &"MutedLabel"
	add_child(_diagnostics)
	_debug = CheckButton.new()
	_debug.text = "Afficher les trajectoires et décisions IA"
	_debug.toggled.connect(_session.set_ai_debug)
	add_child(_debug)
	var legend := Label.new()
	legend.text = "Tracés : couleur du bot = trajet · vert = raccourci prévu · rouge = contact visuel · jaune = dernière observation."
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend.theme_type_variation = &"MutedLabel"
	add_child(legend)
	_profile_navigation = CheckButton.new()
	_profile_navigation.text = "Profiler la navigation (CPU)"
	_profile_navigation.toggled.connect(_toggle_navigation_profile)
	add_child(_profile_navigation)
	_navigation_status = Label.new()
	_navigation_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_navigation_status.theme_type_variation = &"MutedLabel"
	add_child(_navigation_status)
	for spec: Array in BotDifficulty.TUNING:
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = spec[1]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(label)
		var field := SpinBox.new()
		field.min_value = spec[2]
		field.max_value = spec[3]
		field.step = spec[4]
		field.custom_minimum_size.x = 100
		field.value_changed.connect(_change.bind(String(spec[0])))
		row.add_child(field)
		_fields[spec[0]] = field
		add_child(row)
	var actions := HBoxContainer.new()
	var reset := Button.new()
	reset.text = "Valeurs par défaut"
	reset.pressed.connect(_reset)
	actions.add_child(reset)
	var save := Button.new()
	save.text = "Enregistrer ce niveau"
	save.pressed.connect(_save)
	actions.add_child(save)
	add_child(actions)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	refresh()


func refresh() -> void:
	var profile := _session.ai_profile
	_title.text = "IA · %s — calibration appliquée aux bots actuels" % BotDifficulty.LABELS[profile.level]
	_diagnostics.text = _session.ai_diagnostics()
	_debug.set_pressed_no_signal(is_instance_valid(_session.ai_debug) and _session.ai_debug.enabled)
	_profile_navigation.set_pressed_no_signal(_session.navigation_profiling_enabled())
	_navigation_status.text = _session.navigation_diagnostics()
	for key: String in _fields:
		_fields[key].set_value_no_signal(profile.value(key))


func _toggle_navigation_profile(enabled: bool) -> void:
	_session.set_navigation_profiling(enabled)
	_navigation_status.text = _session.navigation_diagnostics()


func _change(value: float, key: String) -> void:
	_session.ai_profile.set_value(key, value)
	refresh()
	_status.text = "Réglage actif (non enregistré)."


func _reset() -> void:
	_session.set_ai_profile(BotDifficulty.from_level(_session.config.difficulty))
	refresh()
	_status.text = "Valeurs par défaut rétablies."


func _save() -> void:
	_status.text = "Profil enregistré." if _session.ai_profile.save_profile() == OK else "Échec de l’enregistrement."
