class_name FpsSettingsPanel
extends CanvasLayer

## Live movement tuning panel, opened with F1.
##
## The panel only writes exported parameters of the player, its input node and
## the camera effects node. It contains no movement logic: physics stays in
## FpsController and the visual layer stays in FpsCameraEffects.
## Persistence is delegated to MovementSettingsStore; profile values live in
## MovementProfiles so tests can compare them without a scene.

const ROW_SPECS: Array[Dictionary] = [
	{"key": &"walk_speed", "label": "Vitesse de marche (m/s)", "target": &"player", "min": 1.0, "max": 10.0, "step": 0.1, "decimals": 1},
	{"key": &"sprint_speed", "label": "Vitesse de sprint (m/s)", "target": &"player", "min": 1.0, "max": 15.0, "step": 0.1, "decimals": 1},
	{"key": &"acceleration", "label": "Accélération (m/s²)", "target": &"player", "min": 1.0, "max": 60.0, "step": 0.5, "decimals": 1},
	{"key": &"deceleration", "label": "Décélération (m/s²)", "target": &"player", "min": 1.0, "max": 60.0, "step": 0.5, "decimals": 1},
	{"key": &"mouse_sensitivity", "label": "Sensibilité souris (deg/px)", "target": &"input", "min": 0.01, "max": 1.0, "step": 0.01, "decimals": 2},
	{"key": &"air_control", "label": "Contrôle aérien", "target": &"player", "min": 0.0, "max": 1.0, "step": 0.01, "decimals": 2},
	{"key": &"base_fov", "label": "Champ de vision (°)", "target": &"camera", "min": 50.0, "max": 120.0, "step": 1.0, "decimals": 0},
	{"key": &"head_bob_intensity", "label": "Intensité head bob (m)", "target": &"camera", "min": 0.0, "max": 0.06, "step": 0.001, "decimals": 3},
	{"key": &"sprint_fov", "label": "FOV de sprint (°)", "target": &"camera", "min": 50.0, "max": 130.0, "step": 1.0, "decimals": 0},
	{"key": &"stair_camera_smoothing", "label": "Lissage caméra escaliers", "target": &"camera", "min": 0.0, "max": 1.0, "step": 0.05, "decimals": 2},
]

const SAVE_DEBOUNCE_SECONDS: float = 0.4
const LABEL_LAUNCH: String = "Profil : valeurs de lancement"
const LABEL_CUSTOM: String = "Profil : personnalisé"
const LABEL_CUSTOM_SAVED: String = "Profil : personnalisé (enregistré)"

@export var player: FpsController

@onready var _rows_box: VBoxContainer = $Panel/Margin/Layout/Rows
@onready var _profile_label: Label = $Panel/Margin/Layout/ProfileLabel
@onready var _reset_button: Button = $Panel/Margin/Layout/Actions/ResetButton
@onready var _original_button: Button = $Panel/Margin/Layout/Actions/OriginalButton
@onready var _dynamic_button: Button = $Panel/Margin/Layout/Actions/DynamicButton
@onready var _realistic_button: Button = $Panel/Margin/Layout/Actions/RealisticButton
@onready var _hybrid_button: Button = $Panel/Margin/Layout/Actions/HybridButton
@onready var _save_custom_button: Button = $Panel/Margin/Layout/CustomActions/SaveCustomButton
@onready var _load_custom_button: Button = $Panel/Margin/Layout/CustomActions/LoadCustomButton

var _input: LocalFpsInput
var _camera: FpsCameraEffects
var _rows: Dictionary[StringName, HSlider] = {}
var _value_labels: Dictionary[StringName, Label] = {}
var _open := false
var _restore_capture := false
var _loading := false
var _current_profile: StringName = &""
var _custom_values: Dictionary[StringName, float] = {}
var _store: MovementSettingsStore
var _save_timer: Timer


func _ready() -> void:
	visible = false
	_open = false
	_store = MovementSettingsStore.new()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DEBOUNCE_SECONDS
	_save_timer.timeout.connect(_save_settings)
	add_child(_save_timer)
	if not is_instance_valid(player):
		return
	_input = player.get_node_or_null("LocalInput") as LocalFpsInput
	_camera = player.get_node_or_null("ViewPivot/FirstPersonCamera") as FpsCameraEffects
	_build_rows()
	_connect_buttons()
	_restore_settings()


func _exit_tree() -> void:
	_save_settings()


func is_open() -> bool:
	return _open


func parameter_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for spec in ROW_SPECS:
		keys.append(spec["key"])
	return keys


func get_parameter(key: StringName) -> float:
	var target := _target_object(_spec(key)["target"])
	if target != null:
		return float(target.get(key))
	var slider: HSlider = _rows.get(key)
	return slider.value if slider != null else 0.0


func current_values() -> Dictionary[StringName, float]:
	var values: Dictionary[StringName, float] = {}
	for spec in ROW_SPECS:
		var key: StringName = spec["key"]
		values[key] = get_parameter(key)
	return values


func set_parameter(key: StringName, value: float) -> void:
	var spec := _spec(key)
	if spec.is_empty():
		return
	var clamped := clampf(value, float(spec["min"]), float(spec["max"]))
	var target := _target_object(spec["target"])
	if target != null:
		target.set(key, clamped)
	var slider: HSlider = _rows.get(key)
	if slider != null:
		slider.set_value_no_signal(clamped)
	_update_value_label(key, clamped)
	if not _loading:
		_current_profile = MovementProfiles.CUSTOM
		_profile_label.text = LABEL_CUSTOM
		_schedule_save()


func apply_profile(profile_id: StringName) -> void:
	var values := MovementProfiles.values(profile_id)
	if values.is_empty():
		return
	_loading = true
	_apply_values(values)
	_loading = false
	_update_all_rows()
	_current_profile = profile_id
	_profile_label.text = "Profil : %s (expérimental)" % MovementProfiles.display_name(profile_id)
	_schedule_save()


func reset_to_p02() -> void:
	apply_profile(MovementProfiles.ORIGINAL)
	_profile_label.text = "Réinitialisé : P0.2 (effets visuels neutres)"


func save_custom_profile() -> void:
	_custom_values = current_values()
	_current_profile = MovementProfiles.CUSTOM
	_profile_label.text = LABEL_CUSTOM_SAVED
	_update_custom_buttons()
	_save_settings()


func load_custom_profile() -> void:
	if _custom_values.is_empty():
		return
	_loading = true
	_apply_values(_custom_values)
	_loading = false
	_update_all_rows()
	_current_profile = MovementProfiles.CUSTOM
	_profile_label.text = LABEL_CUSTOM_SAVED
	_schedule_save()


func has_custom_profile() -> bool:
	return not _custom_values.is_empty()


func toggle() -> void:
	_open = not _open
	visible = _open
	_apply_input_state()
	if not _open:
		_save_settings()


func _apply_input_state() -> void:
	if _input == null:
		return
	if _open:
		_restore_capture = _input.is_captured()
		_input.set_suspended(true)
		_input.set_capture(false)
	else:
		_input.set_suspended(false)
		_input.set_capture(_restore_capture)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_settings"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if _open and event.is_action_pressed(&"release_mouse"):
		toggle()
		get_viewport().set_input_as_handled()


func _restore_settings() -> void:
	var saved := _store.load_settings()
	if saved.is_empty():
		_refresh_all()
		_profile_label.text = LABEL_LAUNCH
		_update_custom_buttons()
		return
	_loading = true
	_apply_values(saved["values"])
	_loading = false
	_update_all_rows()
	_custom_values = saved["custom"]
	_current_profile = saved["last_profile"]
	_profile_label.text = _restored_label(_current_profile)
	_update_custom_buttons()


func _restored_label(profile_id: StringName) -> String:
	if profile_id == MovementProfiles.CUSTOM:
		return LABEL_CUSTOM_SAVED if not _custom_values.is_empty() else LABEL_CUSTOM
	if MovementProfiles.values(profile_id).is_empty():
		return LABEL_CUSTOM
	return "Profil : %s (expérimental)" % MovementProfiles.display_name(profile_id)


func _apply_values(values: Dictionary) -> void:
	for key: StringName in values:
		var spec := _spec(key)
		if spec.is_empty():
			continue
		_write_parameter(key, float(values[key]))


func _schedule_save() -> void:
	if _loading or _save_timer == null:
		return
	_save_timer.start()


func _save_settings() -> void:
	if _loading or _store == null:
		return
	_store.save_settings(current_values(), _custom_values, _current_profile)


func _update_custom_buttons() -> void:
	if _load_custom_button != null:
		_load_custom_button.disabled = _custom_values.is_empty()


func _build_rows() -> void:
	for spec in ROW_SPECS:
		var key: StringName = spec["key"]
		var line := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = String(spec["label"])
		name_label.custom_minimum_size = Vector2(250.0, 0.0)
		line.add_child(name_label)
		var slider := HSlider.new()
		slider.min_value = float(spec["min"])
		slider.max_value = float(spec["max"])
		slider.step = float(spec["step"])
		slider.custom_minimum_size = Vector2(220.0, 22.0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.value_changed.connect(_on_slider_changed.bind(key))
		line.add_child(slider)
		var value_label := Label.new()
		value_label.custom_minimum_size = Vector2(78.0, 0.0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(value_label)
		_rows_box.add_child(line)
		_rows[key] = slider
		_value_labels[key] = value_label


func _connect_buttons() -> void:
	_reset_button.pressed.connect(reset_to_p02)
	_original_button.pressed.connect(apply_profile.bind(MovementProfiles.ORIGINAL))
	_dynamic_button.pressed.connect(apply_profile.bind(MovementProfiles.DYNAMIC))
	_realistic_button.pressed.connect(apply_profile.bind(MovementProfiles.REALISTIC))
	_hybrid_button.pressed.connect(apply_profile.bind(MovementProfiles.HYBRID))
	_save_custom_button.pressed.connect(save_custom_profile)
	_load_custom_button.pressed.connect(load_custom_profile)


func _on_slider_changed(value: float, key: StringName) -> void:
	set_parameter(key, value)


func _refresh_all() -> void:
	for spec in ROW_SPECS:
		_update_row(spec["key"])


func _update_all_rows() -> void:
	for spec in ROW_SPECS:
		var key: StringName = spec["key"]
		var slider: HSlider = _rows.get(key)
		if slider == null:
			continue
		slider.set_value_no_signal(get_parameter(key))
		_update_value_label(key, get_parameter(key))


func _update_row(key: StringName) -> void:
	var slider: HSlider = _rows.get(key)
	if slider == null:
		return
	var value := get_parameter(key)
	slider.set_value_no_signal(value)
	_update_value_label(key, value)


func _update_value_label(key: StringName, value: float) -> void:
	var label: Label = _value_labels.get(key)
	if label == null:
		return
	label.text = ("%." + str(int(_spec(key)["decimals"])) + "f") % value


func _write_parameter(key: StringName, value: float) -> void:
	var spec := _spec(key)
	if spec.is_empty():
		return
	var target := _target_object(spec["target"])
	if target != null:
		target.set(key, clampf(value, float(spec["min"]), float(spec["max"])))


func _target_object(target: StringName) -> Object:
	match target:
		&"player":
			return player if is_instance_valid(player) else null
		&"input":
			return _input
		&"camera":
			return _camera
	return null


func _spec(key: StringName) -> Dictionary:
	for spec in ROW_SPECS:
		if spec["key"] == key:
			return spec
	return {}
