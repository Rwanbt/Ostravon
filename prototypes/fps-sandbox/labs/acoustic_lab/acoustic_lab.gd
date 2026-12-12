class_name AcousticLab
extends Node3D
## Standalone presentation-only recipe. Fixed samples, no damage,
## network events, global input changes or persisted calibration values.

enum Mode { CLEAR, OCCLUSION, REFLECTIONS, DETOURS, FULL, UNCACHED, LEGACY_REFLECTIONS, LATE }
const MODES := ["Direct sans occlusion", "Occlusion seule", "Réflexions + matériaux",
	"Occlusion + contournements", "Propagation complète", "Propagation complète sans cache",
	"Réflexions sans matériaux", "Occlusion + champ tardif"]
const MENU := "res://ui/menus/main_menu.tscn"
const CAPTURE_SECONDS := 1.6
const SETTLE_SECONDS := 0.5

@onready var geometry: AcousticLabGeometry = $Geometry
@onready var camera: Camera3D = $Camera
@onready var source: Node3D = $Source
@onready var feedback: GunplayFeedback = $Feedback
@onready var _panel: VBoxContainer = $Interface/Panel/Margin/Scroll/Content
var _capture: AudioEffectCapture
var _busy := false
var _mode := Mode.FULL
var _bank := AudioStreamRandomizer.new()
var _sample_index := 0
var _report: Label
var _scene_controls: Array[BaseButton] = []
var _distance: OptionButton
var _side: OptionButton
var _door: CheckButton
var _outside: CheckButton
var _reflector: CheckButton
var _material: OptionButton
var _samples: OptionButton
var _scenario: OptionButton
var _fire: Button
var _last_measurement: Dictionary = {}
var _baseline_peak := 0.0
var _hud: PlayerHud


func _ready() -> void:
	MenuFocus.install_gamepad_ui_actions()
	($Interface/Panel as Control).theme = load("res://ui/design_system/ostravon_theme.tres") as Theme
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	feedback.attach_observed_source(source)
	_bank.random_pitch = 1.0
	_bank.random_volume_offset_db = 0.0
	_build_ui()
	select_scenario(AcousticLabGeometry.Scenario.FIELD)
	select_mode(Mode.FULL)
	_install_capture()
	_hud = PlayerHud.new()
	_hud.observer_mode = true
	_hud.map_world = geometry
	add_child(_hud)
	var scroll := $Interface/Panel/Margin/Scroll as ScrollContainer
	scroll.follow_focus = true
	_scenario.grab_focus()


## B (or Escape) leaves the recipe. The engine popups keep their own cancel
## handling while they are open, so this only fires on the panel itself.
func _unhandled_input(event: InputEvent) -> void:
	if MenuFocus.is_back_event(event):
		# Consume before leaving so the handler never touches a detached viewport.
		get_viewport().set_input_as_handled()
		_return_to_menu()


func select_scenario(index: int) -> void:
	geometry.configure(index)
	_scenario.select(index)
	_sync_positions()
	_distance.select(1)
	_side.select(1)
	var door_open: Variant = geometry.snapshot().door_open
	_door.set_pressed_no_signal(true if door_open == null else bool(door_open))
	_outside.set_pressed_no_signal(false)
	_reflector.set_pressed_no_signal(true)
	_material.select(1 if index == AcousticLabGeometry.Scenario.REFLECTION else 0)
	_update_controls()
	_refresh_map()
	_report.text = "Configuration prête. Attendre la fin du retour précédent avant de comparer."


func select_mode(index: int) -> void:
	_mode = index as Mode
	var full := index == Mode.FULL or index == Mode.UNCACHED
	feedback.set_occlusion_enabled(index != Mode.CLEAR)
	LabEarlyReflections.set_enabled(self, full or index == Mode.REFLECTIONS or index == Mode.LEGACY_REFLECTIONS)
	LabEarlyReflections.set_detours_enabled(self, full or index == Mode.DETOURS)
	LabEarlyReflections.set_materials_enabled(self, index != Mode.LEGACY_REFLECTIONS)
	LabEarlyReflections.set_late_enabled(self, full or index == Mode.LATE)
	LabEarlyReflections.set_cache_enabled(self, index != Mode.UNCACHED)


func _refresh_map() -> void:
	if is_instance_valid(_hud):
		_hud.refresh_minimap_geometry.call_deferred()


func _sync_positions() -> void:
	camera.position = geometry.listener_position()
	source.position = geometry.source_position - Vector3.UP * 1.4
	$Source/Marker.position.y = 1.4


func _build_ui() -> void:
	var title := Label.new()
	title.text = "Laboratoire acoustique · A3.8 (comparaison)"
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 22)
	_panel.add_child(title)
	_label("Écoute volontaire uniquement. Commencer à faible volume ; conserver le même niveau pour A/B.")
	_scenario = _option("Scène", AcousticLabGeometry.LABELS, select_scenario)
	_option("Traitement", MODES, select_mode).select(Mode.FULL)
	var distance_names: Array[String] = []
	for metres in AcousticLabGeometry.DISTANCES:
		distance_names.append("%d m" % int(metres))
	_distance = _option("Distance (terrain)", distance_names, func(index: int):
		geometry.set_distance_index(index)
		_sync_positions())
	_side = _option("Direction (terrain)", ["Gauche", "Centre", "Droite"], func(index: int):
		geometry.set_source_side(index - 1)
		_sync_positions())
	_door = _toggle("Porte ouverte", true, func(value: bool):
		geometry.set_door_open(value)
		_refresh_map())
	_outside = _toggle("Auditeur à l'extérieur", false, func(value: bool):
		geometry.set_outside(value)
		_sync_positions())
	_reflector = _toggle("Paroi réfléchissante présente", true, func(value: bool):
		geometry.set_reflector_enabled(value)
		_refresh_map())
	_material = _option("Matériau de la paroi", ["Béton", "Métal", "Bois", "Roche", "Tissu"], func(index: int):
		geometry.set_reflector_material([&"concrete", &"metal", &"wood", &"stone", &"fabric"][index]))
	_toggle("Masquer le repère sonore", false, func(value: bool): $Source/Marker.visible = not value)
	_samples = _option("Enregistrement fixe", ["Pistolet 1", "Pistolet 2", "Pistolet 3", "Pistolet 4",
		"SMG 1", "SMG 2", "SMG 3"], func(index: int): _sample_index = index)
	_fire = _button("Jouer un tir de référence", play_reference)
	_fire.theme_type_variation = &"PrimaryButton"
	_report = _label("Configuration prête.")
	_report.theme_type_variation = &"DataLabel"
	_button("Copier le dernier relevé JSON", _copy_measurement)
	_button("Retour au menu", _return_to_menu)


func _label(value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(label)
	return label


func _option(title: String, choices: Array, action: Callable) -> OptionButton:
	var group := VBoxContainer.new()
	_panel.add_child(group)
	var label := Label.new()
	label.text = title
	group.add_child(label)
	var control := OptionButton.new()
	for choice in choices:
		control.add_item(str(choice))
	control.item_selected.connect(action)
	group.add_child(control)
	_scene_controls.append(control)
	return control


func _toggle(title: String, value: bool, action: Callable) -> CheckButton:
	var control := CheckButton.new()
	control.text = title
	control.button_pressed = value
	control.toggled.connect(action)
	_panel.add_child(control)
	_scene_controls.append(control)
	return control


func _button(title: String, action: Callable) -> Button:
	var control := Button.new()
	control.text = title
	control.custom_minimum_size.y = 38
	control.pressed.connect(action)
	_panel.add_child(control)
	return control


func _update_controls() -> void:
	var field := geometry.scenario == AcousticLabGeometry.Scenario.FIELD
	var door := geometry.scenario in [AcousticLabGeometry.Scenario.DOOR, AcousticLabGeometry.Scenario.ROOM, AcousticLabGeometry.Scenario.NARROW_DOOR, AcousticLabGeometry.Scenario.OBLIQUE_ROOM]
	var reflector := geometry.scenario == AcousticLabGeometry.Scenario.FACADE or geometry.scenario == AcousticLabGeometry.Scenario.REFLECTION
	_distance.get_parent().visible = field
	_side.get_parent().visible = field
	_door.visible = door
	_outside.visible = geometry.scenario == AcousticLabGeometry.Scenario.ROOM
	_reflector.visible = reflector
	_material.get_parent().visible = reflector


func _install_capture() -> void:
	var bus := AudioServer.get_bus_index(&"Effects")
	if bus < 0:
		_report.text = "Bus Effects absent : mesure indisponible."
		return
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 3.0
	AudioServer.add_bus_effect(bus, _capture)


func play_reference() -> void:
	if _busy:
		return
	_busy = true
	_fire.disabled = true
	for control in _scene_controls:
		control.disabled = true
	# Flush old wet inputs, not the native decay state. The reference
	# interval is fixed and only starts on an explicit button press.
	feedback.reset()
	var clips: Array = RecordedAudio.BANKS[&"pistol_shot"] if _sample_index < 4 else RecordedAudio.BANKS[&"smg_shot"]
	var clip: AudioStream = clips[_sample_index % 4]
	while _bank.streams_count > 0:
		_bank.remove_stream(0)
	_bank.add_stream(0, clip, 1.0)
	_report.text = "Décroissance du retour précédent…"
	if _capture != null:
		_capture.clear_buffer()
	await get_tree().create_timer(SETTLE_SECONDS).timeout
	await get_tree().physics_frame
	await get_tree().physics_frame
	_baseline_peak = 0.0
	if _capture != null:
		var baseline := _capture.get_buffer(_capture.get_frames_available())
		for frame in baseline:
			_baseline_peak = maxf(_baseline_peak, maxf(absf(frame.x), absf(frame.y)))
		_capture.clear_buffer()
	feedback._play_reflective_shot(_bank, 1.0, 1.0, geometry.source_position)
	_report.text = "Mesure en cours…"
	await get_tree().create_timer(CAPTURE_SECONDS).timeout
	_collect_measurement(clip)
	_busy = false
	_fire.disabled = false
	for control in _scene_controls:
		control.disabled = false


func _collect_measurement(clip: AudioStream) -> void:
	var samples := PackedVector2Array()
	if _capture != null:
		samples = _capture.get_buffer(_capture.get_frames_available())
	var peak := 0.0
	var energy := Vector2.ZERO
	for sample in samples:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		energy += sample * sample
	var renderer := LabEarlyReflections.existing(self)
	var paths: Array = []
	var late: Dictionary = {}
	var stats: Dictionary = {}
	if renderer != null:
		# Direct-only modes may still have the prior renderer in the scene.
		if LabEarlyReflections.any_enabled(self):
			paths = renderer.last_paths.duplicate(true)
			late = renderer.last_late.duplicate(true)
		stats = renderer.diagnostics()
	_last_measurement = {"schema_version": 1, "scenario": geometry.scenario, "mode": _mode,
		"mode_label": MODES[_mode], "geometry": geometry.snapshot(), "sample": clip.resource_path,
		"os": OS.get_name(), "godot": Engine.get_version_info().string,
		"master_db": AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Master")),
		"mix": LabAudioMix.snapshot(), "effects_db": AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Effects")),
		"frames": samples.size(), "mix_rate": AudioServer.get_mix_rate(), "peak": peak,
		"baseline_peak": _baseline_peak, "capture_seconds": CAPTURE_SECONDS,
		"left_norm": sqrt(energy.x), "right_norm": sqrt(energy.y), "paths": paths, "late": late, "diagnostics": stats}
	_report.text = "Crête %.5f · norme G %.5f / D %.5f\n%d trajets précoces · %d trajets tardifs connectés\n%d échantillons stéréo (fenêtre %.1f s)" % [
		peak, sqrt(energy.x), sqrt(energy.y), paths.size(), int(late.get("connected", 0)), samples.size(), CAPTURE_SECONDS]
	if samples.is_empty():
		_report.text += "\nCapture indisponible ; ne pas interpréter comme du silence."
	elif _baseline_peak > maxf(peak * 0.01, 0.00001):
		_report.text += "\nRetour résiduel détecté avant le tir ; attendre et répéter pour une comparaison isolée."


func _copy_measurement() -> void:
	if not _last_measurement.is_empty():
		DisplayServer.clipboard_set(JSON.stringify(_last_measurement, "  "))


func _return_to_menu() -> void:
	var error := get_tree().change_scene_to_file(MENU)
	if error != OK:
		_report.text = "Retour impossible : %s" % error_string(error)


func _exit_tree() -> void:
	if _capture == null:
		return
	var bus := AudioServer.get_bus_index(&"Effects")
	if bus >= 0:
		for index in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
			if AudioServer.get_bus_effect(bus, index) == _capture:
				AudioServer.remove_bus_effect(bus, index)
				break
