class_name FpsSettingsPanel
extends CanvasLayer

## Live movement tuning panel, opened with F1.
##
## The panel only writes exported parameters of the player, its input node and
## the camera effects node. It contains no movement logic: physics stays in
## FpsController and the visual layer stays in FpsCameraEffects.
## Persistence is delegated to MovementSettingsStore; profile values live in
## MovementProfiles so tests can compare them without a scene.
##
## Rows stay a flat list in their historical order so saved settings keep
## matching by name; the category bar only filters their visibility.

const GROUP_MOVEMENT: StringName = &"movement"
const GROUP_POSTURE: StringName = &"posture"
const GROUP_SLIDE: StringName = &"slide"
const GROUP_CAMERA: StringName = &"camera"
const GROUP_ANIMATIONS: StringName = &"animations"

const MOVEMENT_CATEGORIES: Array[Dictionary] = [
	{"id": GROUP_MOVEMENT, "label": "Déplacements"},
	{"id": GROUP_POSTURE, "label": "Postures"},
	{"id": GROUP_SLIDE, "label": "Glissade"},
	{"id": GROUP_CAMERA, "label": "Caméra et immersion"},
	{"id": GROUP_ANIMATIONS, "label": "Animations"},
]

const MOVEMENT_ROWS: Array[Dictionary] = [
	{"key": &"walk_speed", "label": "Vitesse de marche (m/s)", "target": &"player", "min": 1.0, "max": 10.0, "step": 0.1, "decimals": 1, "group": GROUP_MOVEMENT},
	{"key": &"sprint_speed", "label": "Sprint sans arme (m/s)", "target": &"player", "min": 1.0, "max": 15.0, "step": 0.1, "decimals": 1, "group": GROUP_MOVEMENT},
	{"key": &"acceleration", "label": "Accélération (m/s²)", "target": &"player", "min": 1.0, "max": 60.0, "step": 0.5, "decimals": 1, "group": GROUP_MOVEMENT},
	{"key": &"deceleration", "label": "Décélération (m/s²)", "target": &"player", "min": 1.0, "max": 60.0, "step": 0.5, "decimals": 1, "group": GROUP_MOVEMENT},
	{"key": &"air_control", "label": "Contrôle aérien", "target": &"player", "min": 0.0, "max": 1.0, "step": 0.01, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"head_bob_intensity", "label": "Intensité head bob (m)", "target": &"camera", "min": 0.0, "max": 0.06, "step": 0.001, "decimals": 3, "group": GROUP_CAMERA},
	{"key": &"sprint_fov", "label": "FOV de sprint (°)", "target": &"camera", "min": 50.0, "max": 130.0, "step": 1.0, "decimals": 0, "group": GROUP_CAMERA},
	{"key": &"stair_camera_smoothing", "label": "Lissage caméra escaliers", "target": &"camera", "min": 0.0, "max": 1.0, "step": 0.05, "decimals": 2, "group": GROUP_CAMERA},
	{"key": &"armed_sprint_multiplier", "label": "Sprint armé (Lab, ×)", "target": &"player", "min": 0.60, "max": 1.0, "step": 0.01, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"slide_min_speed", "label": "Glissade : vitesse minimale (m/s)", "target": &"player", "min": 1.0, "max": 15.0, "step": 0.1, "decimals": 1, "group": GROUP_SLIDE},
	{"key": &"slide_duration", "label": "Glissade : durée maximale (s)", "target": &"player", "min": 0.1, "max": 3.0, "step": 0.05, "decimals": 2, "group": GROUP_SLIDE},
	{"key": &"slide_friction", "label": "Glissade : décélération (m/s²)", "target": &"player", "min": 0.0, "max": 15.0, "step": 0.1, "decimals": 1, "group": GROUP_SLIDE},
	{"key": &"slide_steering", "label": "Glissade : contrôle directionnel", "target": &"player", "min": 0.0, "max": 0.50, "step": 0.01, "decimals": 2, "group": GROUP_SLIDE},
	{"key": &"slide_slope_influence", "label": "Glissade : influence des pentes", "target": &"player", "min": 0.0, "max": 2.0, "step": 0.05, "decimals": 2, "group": GROUP_SLIDE},
	{"key": &"slide_input_buffer", "label": "Glissade : mémoire accroupissement (s)", "target": &"player", "min": 0.0, "max": 0.4, "step": 0.01, "decimals": 2, "group": GROUP_SLIDE},
	{"key": &"prone_height", "label": "Allongé : hauteur (m)", "target": &"player", "min": 0.30, "max": 0.65, "step": 0.01, "decimals": 2, "group": GROUP_POSTURE},
	{"key": &"prone_length", "label": "Allongé : longueur (m)", "target": &"player", "min": 1.0, "max": 2.2, "step": 0.05, "decimals": 2, "group": GROUP_POSTURE},
	{"key": &"prone_speed", "label": "Rampement : vitesse (m/s)", "target": &"player", "min": 0.2, "max": 4.0, "step": 0.1, "decimals": 1, "group": GROUP_POSTURE},
	{"key": &"prone_lower_time", "label": "Allongé : temps pour descendre (s)", "target": &"player", "min": 0.1, "max": 1.5, "step": 0.05, "decimals": 2, "group": GROUP_POSTURE},
	{"key": &"prone_rise_time", "label": "Allongé : temps pour se relever (s)", "target": &"player", "min": 0.1, "max": 1.5, "step": 0.05, "decimals": 2, "group": GROUP_POSTURE},
	{"key": &"movement_tilt_degrees", "label": "Inclinaison latérale (°)", "target": &"camera", "min": 0.0, "max": 5.0, "step": 0.1, "decimals": 1, "group": GROUP_CAMERA},
	{"key": &"landing_dip", "label": "Atterrissage : plongée caméra (m)", "target": &"camera", "min": 0.0, "max": 0.12, "step": 0.005, "decimals": 3, "group": GROUP_CAMERA},
	{"key": &"slide_camera_drop", "label": "Glissade : abaissement caméra (m)", "target": &"camera", "min": 0.0, "max": 0.4, "step": 0.01, "decimals": 2, "group": GROUP_CAMERA},
	{"key": &"slide_fov_boost", "label": "Glissade : gain de FOV (°)", "target": &"camera", "min": 0.0, "max": 15.0, "step": 0.5, "decimals": 1, "group": GROUP_CAMERA},
	{"key": &"vault_min_height", "label": "Franchissement : hauteur min. (m)", "target": &"player", "min": 0.20, "max": 0.80, "step": 0.01, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"vault_max_height", "label": "Franchissement : hauteur max. (m)", "target": &"player", "min": 0.60, "max": 1.50, "step": 0.01, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"vault_max_depth", "label": "Franchissement : profondeur max. (m)", "target": &"player", "min": 0.30, "max": 2.00, "step": 0.01, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"vault_detect_distance", "label": "Parkour : détection (m)", "target": &"player", "min": 0.40, "max": 3.00, "step": 0.01, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"vault_duration", "label": "Franchissement : durée de base (s)", "target": &"player", "min": 0.20, "max": 1.00, "step": 0.01, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"vault_momentum_keep", "label": "Franchissement : élan conservé", "target": &"player", "min": 0.25, "max": 1.00, "step": 0.01, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"vault_camera_weight", "label": "Parkour : cadrage caméra", "target": &"camera", "min": 0.0, "max": 1.0, "step": 0.05, "decimals": 2, "group": GROUP_CAMERA},
	{"key": &"mantle_max_height", "label": "Hissage : hauteur maximale (m)", "target": &"player", "min": 1.0, "max": 2.5, "step": 0.05, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"mantle_min_depth", "label": "Hissage : profondeur minimale (m)", "target": &"player", "min": 0.85, "max": 2.5, "step": 0.05, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"mantle_duration", "label": "Hissage : durée de base (s)", "target": &"player", "min": 0.35, "max": 1.20, "step": 0.01, "decimals": 2, "group": GROUP_MOVEMENT},
	{"key": &"ground_active_brake", "label": "Freinage actif au sol (m/s²)", "target": &"player", "min": 0.0, "max": 40.0, "step": 0.5, "decimals": 1, "group": GROUP_MOVEMENT},
	{"key": &"slide_active_brake", "label": "Glissade : freinage actif (m/s²)", "target": &"player", "min": 0.0, "max": 40.0, "step": 0.5, "decimals": 1, "group": GROUP_SLIDE},
	{"key": &"crawl_cadence_multiplier", "label": "Rampement : cadence (×)", "target": &"visual", "min": 0.35, "max": 1.8, "step": 0.05, "decimals": 2, "group": GROUP_ANIMATIONS},
	{"key": &"prone_visual_offset", "label": "Allongé : correction résiduelle (m)", "target": &"visual", "min": -0.06, "max": 0.12, "step": 0.005, "decimals": 3, "group": GROUP_ANIMATIONS},
	{"key": &"animation_fade", "label": "Fondus : durée (s)", "target": &"visual", "min": 0.04, "max": 0.30, "step": 0.01, "decimals": 2, "group": GROUP_ANIMATIONS},
	{"key": &"slide_exit_time", "label": "Glissade : sortie visuelle (s)", "target": &"visual", "min": 0.14, "max": 0.55, "step": 0.01, "decimals": 2, "group": GROUP_ANIMATIONS},
	{"key": &"prone_phase_smoothing", "label": "Allongé/debout : lissage", "target": &"visual", "min": 0.0, "max": 1.0, "step": 0.05, "decimals": 2, "group": GROUP_ANIMATIONS},
	{"key": &"jump_phase_sync", "label": "Saut : synchronisation (×)", "target": &"visual", "min": 0.7, "max": 1.4, "step": 0.05, "decimals": 2, "group": GROUP_ANIMATIONS},
	{"key": &"landing_phase_sync", "label": "Réception : synchronisation (×)", "target": &"visual", "min": 0.7, "max": 1.4, "step": 0.05, "decimals": 2, "group": GROUP_ANIMATIONS},
	{"key": &"mantle_phase_smoothing", "label": "Hissage : lissage", "target": &"visual", "min": 0.0, "max": 1.0, "step": 0.05, "decimals": 2, "group": GROUP_ANIMATIONS},
	{"key": &"animation_debug", "label": "Diagnostic animation (0/1)", "target": &"visual", "min": 0.0, "max": 1.0, "step": 1.0, "decimals": 0, "group": GROUP_ANIMATIONS},
]

const MOBILITY_CATEGORIES: Array[Dictionary] = [
	{"id": &"roll", "label": "Roulade"},
	{"id": &"stamina", "label": "Endurance"},
	{"id": &"lean", "label": "Inclinaison"},
	{"id": &"swim", "label": "Nage"},
]
const MOBILITY_ROWS: Array[Dictionary] = [
	{"key": &"jump_impulse", "label": "Saut : impulsion (m/s)", "target": &"player", "min": 1.0, "max": 10.0, "step": 0.1, "decimals": 1, "group": &"movement"},
	{"key": &"jump_ascent_gravity", "label": "Saut : gravité montée (×)", "target": &"player", "min": 0.5, "max": 3.0, "step": 0.05, "decimals": 2, "group": &"movement"},
	{"key": &"jump_descent_gravity", "label": "Saut : gravité descente (×)", "target": &"player", "min": 0.5, "max": 3.0, "step": 0.05, "decimals": 2, "group": &"movement"},
	{"key": &"free_fall_gravity", "label": "Chute : gravité (×)", "target": &"player", "min": 0.5, "max": 3.0, "step": 0.05, "decimals": 2, "group": &"movement"},
	{"key": &"roll_duration", "label": "Durée (s)", "target": &"player", "min": 0.2, "max": 1.2, "step": 0.01, "decimals": 2, "group": &"roll"},
	{"key": &"roll_speed", "label": "Vitesse (m/s)", "target": &"player", "min": 1.0, "max": 12.0, "step": 0.1, "decimals": 1, "group": &"roll"},
	{"key": &"roll_cooldown", "label": "Recharge de roulade (s)", "target": &"player", "min": 0.0, "max": 2.0, "step": 0.05, "decimals": 2, "group": &"roll"},
	{"key": &"dive_impulse", "label": "Impulsion plongeon (m/s)", "target": &"player", "min": 0.0, "max": 10.0, "step": 0.1, "decimals": 1, "group": &"roll"},
	{"key": &"roll_head_follow_weight", "label": "Suivi vertical tête (×)", "target": &"camera", "min": 0.0, "max": 1.0, "step": 0.05, "decimals": 2, "group": &"roll"},
	{"key": &"roll_head_follow_rate", "label": "Vitesse de suivi", "target": &"camera", "min": 0.0, "max": 60.0, "step": 1.0, "decimals": 0, "group": &"roll"},
	{"key": &"stamina_base_capacity", "label": "Capacité armée", "target": &"stamina", "min": 25.0, "max": 300.0, "step": 5.0, "decimals": 0, "group": &"stamina"},
	{"key": &"stamina_unarmed_multiplier", "label": "Bonus sans arme (×)", "target": &"stamina", "min": 1.0, "max": 4.0, "step": 0.1, "decimals": 1, "group": &"stamina"},
	{"key": &"stamina_sprint_drain", "label": "Sprint (pts/s)", "target": &"stamina", "min": 0.0, "max": 50.0, "step": 1.0, "decimals": 0, "group": &"stamina"},
	{"key": &"stamina_jump_cost", "label": "Coût saut", "target": &"stamina", "min": 0.0, "max": 50.0, "step": 1.0, "decimals": 0, "group": &"stamina"},
	{"key": &"stamina_slide_cost", "label": "Coût glissade", "target": &"stamina", "min": 0.0, "max": 50.0, "step": 1.0, "decimals": 0, "group": &"stamina"},
	{"key": &"stamina_roll_cost", "label": "Coût roulade", "target": &"stamina", "min": 0.0, "max": 80.0, "step": 1.0, "decimals": 0, "group": &"stamina"},
	{"key": &"stamina_regeneration", "label": "Récupération (pts/s)", "target": &"stamina", "min": 0.0, "max": 80.0, "step": 1.0, "decimals": 0, "group": &"stamina"},
	{"key": &"stamina_regeneration_delay", "label": "Délai récupération (s)", "target": &"stamina", "min": 0.0, "max": 3.0, "step": 0.05, "decimals": 2, "group": &"stamina"},
	{"key": &"stamina_recovery_threshold", "label": "Seuil épuisement (%)", "target": &"stamina", "min": 5.0, "max": 80.0, "step": 1.0, "decimals": 0, "group": &"stamina"},
	{"key": &"lean_max_angle", "label": "Angle maximal (°)", "target": &"lean", "min": 0.0, "max": 30.0, "step": 1.0, "decimals": 0, "group": &"lean"},
	{"key": &"lean_max_offset", "label": "Décalage maximal (m)", "target": &"lean", "min": 0.0, "max": 0.45, "step": 0.01, "decimals": 2, "group": &"lean"},
	{"key": &"lean_enter_time", "label": "Transition entrée (s)", "target": &"lean", "min": 0.03, "max": 0.5, "step": 0.01, "decimals": 2, "group": &"lean"},
	{"key": &"lean_exit_time", "label": "Transition sortie (s)", "target": &"lean", "min": 0.03, "max": 0.5, "step": 0.01, "decimals": 2, "group": &"lean"},
	{"key": &"lean_collision_margin", "label": "Marge collision (m)", "target": &"lean", "min": 0.02, "max": 0.15, "step": 0.01, "decimals": 2, "group": &"lean"},
	{"key": &"lean_cover_hysteresis", "label": "Hystérésis couverture (m)", "target": &"lean", "min": 0.0, "max": 0.3, "step": 0.01, "decimals": 2, "group": &"lean"},
	{"key": &"lean_camera_rotation_weight", "label": "Rotation caméra (×)", "target": &"camera", "min": 0.0, "max": 1.0, "step": 0.05, "decimals": 2, "group": &"lean"},
	{"key": &"swim_speed", "label": "Vitesse de nage (m/s)", "target": &"player", "min": 0.5, "max": 6.0, "step": 0.1, "decimals": 1, "group": &"swim"},
	{"key": &"swim_reload_multiplier", "label": "Vitesse en recharge (×)", "target": &"player", "min": 0.1, "max": 1.0, "step": 0.05, "decimals": 2, "group": &"swim"},
	{"key": &"swim_acceleration", "label": "Accélération (m/s²)", "target": &"player", "min": 1.0, "max": 20.0, "step": 0.5, "decimals": 1, "group": &"swim"},
]

const CATEGORIES: Array[Dictionary] = MOVEMENT_CATEGORIES + MOBILITY_CATEGORIES + GunplayTuning.CATEGORIES
const ROW_SPECS: Array[Dictionary] = MOVEMENT_ROWS + MOBILITY_ROWS + GunplayTuning.ROWS

const SAVE_DEBOUNCE_SECONDS: float = 0.4
const LABEL_LAUNCH: String = "Profil : valeurs de lancement"
const LABEL_CUSTOM: String = "Profil : personnalisé"
const LABEL_CUSTOM_SAVED: String = "Profil : personnalisé (enregistré)"
const CATEGORY_ALL: StringName = &"all"

@export var player: FpsController

@onready var _layout: VBoxContainer = $Panel/Margin/Layout
@onready var _rows_box: VBoxContainer = $Panel/Margin/Layout/Parameters/Rows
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
var _visual: CharacterVisual
var _animation_defaults: Dictionary[StringName, float] = {}
var _animation_reset: Button
var _gunplay_reset: Button
var _aim_advanced: CheckButton
var _infinite_ammo_toggle: CheckButton
var _projectile_toggle: CheckButton
var _trajectory_toggle: CheckButton
var _projectile_scroll: ScrollContainer
var _projectile_parameters: VBoxContainer
var _projectile_category: Button
var _audio_mix_panel: LabAudioMixPanel
var _arena_ai_panel: ArenaAiTuningPanel
var _arena_session: ArenaTrainingSession
var _projectile_inputs: Dictionary[StringName, SpinBox] = {}
var _gunplay: GunplayConfig
var _weapon: GunplayWeapon
var _rows: Dictionary[StringName, HSlider] = {}
var _value_labels: Dictionary[StringName, Label] = {}
var _row_nodes: Dictionary[StringName, HBoxContainer] = {}
var _category_rail: VBoxContainer
var _category_title: Label
var _mobility_diagnostics: Label
var _mobility_reset: Button
var _mobility_export: Button
var _mobility_defaults: Dictionary[StringName, float] = {}
var _category_actions: HFlowContainer
var _category_buttons: Dictionary[StringName, Button] = {}
var _active_category: StringName = CATEGORY_ALL
var _open := false
var _restore_capture := false
var _loading := false
var _settings_dirty := false
var _current_profile: StringName = &""
var _custom_values: Dictionary[StringName, float] = {}
var _store: MovementSettingsStore
var _save_timer: Timer


func _ready() -> void:
	($Panel as Control).theme = load("res://ui/design_system/ostravon_theme.tres") as Theme
	visible = false
	_open = false
	get_viewport().size_changed.connect(_resize_suite)
	_resize_suite()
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
	_visual = player.get_node_or_null("CharacterVisual") as CharacterVisual
	_weapon = player.get_node_or_null("GunplayWeapon") as GunplayWeapon
	if _weapon != null:
		_gunplay = _weapon.config
		_weapon.weapon_changed.connect(_refresh_weapon_rows)
	_build_rows()
	for spec in MOBILITY_ROWS:
		_mobility_defaults[spec["key"]] = get_parameter(spec["key"])
	for spec in ROW_SPECS:
		if spec["group"] == GROUP_ANIMATIONS:
			_animation_defaults[spec["key"]] = get_parameter(spec["key"])
	_animation_reset = Button.new()
	_animation_reset.theme_type_variation = &"CompactButton"
	_animation_reset.text = "Rétablir les réglages d’animation"
	_animation_reset.pressed.connect(reset_animation_defaults)
	_animation_reset.hide()
	_gunplay_reset = Button.new()
	_gunplay_reset.theme_type_variation = &"CompactButton"
	_gunplay_reset.text = "Rétablir les réglages du tir"
	_gunplay_reset.pressed.connect(reset_gunplay_defaults)
	_gunplay_reset.hide()
	if _gunplay != null:
		_gunplay_reset.text = "Rétablir les réglages : %s" % _gunplay.display_name
	_aim_advanced = CheckButton.new()
	_aim_advanced.text = "Calibration avancée"
	_aim_advanced.toggled.connect(set_aim_advanced)
	_aim_advanced.hide()
	_build_category_bar()
	_build_lab_toggle()
	_build_projectile_toggles()
	_build_audio_mix()
	_build_slide_actions()
	set_category_filter(CATEGORY_ALL)
	_connect_buttons()
	_restore_settings()


func _reset_mobility_category() -> void:
	for spec in MOBILITY_ROWS:
		if spec["group"] == _active_category:
			set_parameter(spec["key"], _mobility_defaults[spec["key"]])


func _process(_delta: float) -> void:
	if not _open or not is_instance_valid(player) or _mobility_diagnostics == null or not _mobility_diagnostics.visible:
		return
	match _active_category:
		&"movement":
			_mobility_diagnostics.text = "Dernier saut : %.3f s · hauteur %.2f m · vitesse Y %.2f m/s" % [player.last_jump_airtime, player.last_jump_height, player.velocity.y]
		&"stamina":
			_mobility_diagnostics.text = "Endurance : %.1f / %.1f pts · sprint théorique restant %.1f s" % [player.stamina.value, player.stamina.capacity(), player.stamina.value / maxf(player.stamina.stamina_sprint_drain, 0.001)]
		&"roll":
			var head := _visual.get_head_global_position().y if _visual != null else 0.0
			_mobility_diagnostics.text = "Phase %.0f %% · tête Y %.2f m · caméra Y %.2f m" % [player.get_roll_progress() * 100.0, head, _camera.global_position.y if _camera != null else 0.0]
		&"lean":
			_mobility_diagnostics.text = "Inclinaison : intention %d · angle %.1f° · décalage %.2f m" % [player.lean.requested, rad_to_deg(player.lean.angle()), player.lean.offset()]
		&"swim":
			_mobility_diagnostics.text = "Nage : %.2f m/s · recharge %s" % [player.horizontal_speed if player.swimming else 0.0, "active" if _weapon != null and _weapon.reload_remaining > 0.0 else "inactive"]


func _resize_suite() -> void:
	var panel := $Panel as PanelContainer
	panel.offset_right = minf(1320.0, get_viewport().get_visible_rect().size.x - 24.0)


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
	if key == &"sprint_speed":
		_update_value_label(&"armed_sprint_multiplier", player.armed_sprint_multiplier)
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


func apply_slide_preset(preset_id: StringName) -> void:
	var values := MovementProfiles.slide_values(preset_id)
	if values.is_empty():
		return
	_loading = true
	_apply_values(values)
	_loading = false
	_update_all_rows()
	_current_profile = MovementProfiles.CUSTOM
	_profile_label.text = "Glissade : %s" % MovementProfiles.slide_display_name(preset_id)
	_schedule_save()


func neutralise_immersion() -> void:
	for key: StringName in [&"movement_tilt_degrees", &"landing_dip",
			&"slide_camera_drop", &"slide_fov_boost", &"vault_camera_weight"]:
		set_parameter(key, 0.0)
	_profile_label.text = "Immersion neutre (effets visuels désactivés)"


func install_arena_ai_panel(session: ArenaTrainingSession) -> void:
	_arena_session = session
	_arena_ai_panel = ArenaAiTuningPanel.new()
	_arena_ai_panel.setup(session)
	_rows_box.add_child(_arena_ai_panel)
	_arena_ai_panel.hide()
	_category_rail.add_child(_category_button(&"arena_ai", "IA & Combat"))


func category_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for category in CATEGORIES:
		ids.append(category["id"])
	if _arena_ai_panel != null:
		ids.append(&"arena_ai")
	return ids


func active_category() -> StringName:
	return _active_category


func set_category_filter(category: StringName) -> void:
	_active_category = category
	if _arena_ai_panel != null:
		_arena_ai_panel.visible = category == &"arena_ai"
		if _arena_ai_panel.visible:
			_arena_ai_panel.refresh()
	for category_id in _category_buttons:
		_category_buttons[category_id].set_pressed_no_signal(category_id == category)
	for spec in ROW_SPECS:
		var row: HBoxContainer = _row_nodes.get(spec["key"])
		if row != null:
			var advanced := category == &"aim" and bool(spec.get("advanced", false))
			row.visible = (category == CATEGORY_ALL or spec["group"] == category) 				and (not advanced or _aim_advanced.button_pressed)
	_animation_reset.visible = category == GROUP_ANIMATIONS
	_aim_advanced.visible = category == &"aim"
	_gunplay_reset.visible = category in [&"weapon", &"aim", &"combat_motion", &"damage", &"dummy"]
	_sync_projectile_parameters()
	var profile_visible := category in [CATEGORY_ALL, GROUP_MOVEMENT, GROUP_POSTURE, GROUP_SLIDE, GROUP_CAMERA, &"roll", &"stamina", &"lean", &"swim"]
	for node_name in ["Actions", "CustomActions", "ProfileLabel"]:
		(_layout.get_node(node_name) as Control).visible = profile_visible
	(_layout.get_node("SlideActions") as Control).visible = category in [CATEGORY_ALL, GROUP_SLIDE, GROUP_CAMERA]
	var slide_actions := _layout.get_node("SlideActions")
	for child in slide_actions.get_children():
		(child as Control).visible = category != GROUP_CAMERA if child.name != "NeutralImmersion" else category != GROUP_SLIDE
	_category_title.text = _category_buttons[category].text if _category_buttons.has(category) else "Réglages"
	var mobility := category in [&"movement", &"roll", &"stamina", &"lean", &"swim"]
	_mobility_diagnostics.visible = mobility
	_mobility_reset.visible = mobility
	_mobility_export.visible = mobility or category == CATEGORY_ALL
	_category_actions.visible = _animation_reset.visible or _gunplay_reset.visible or _aim_advanced.visible or _mobility_export.visible


func set_aim_advanced(enabled: bool) -> void:
	_aim_advanced.set_pressed_no_signal(enabled)
	if _active_category == &"aim":
		set_category_filter(_active_category)


## One lab switch shared by every carried weapon: the magazine still empties and
## must be reloaded, only the reserve stops running out.
func _set_infinite_ammo(enabled: bool) -> void:
	if is_instance_valid(_weapon):
		_weapon.infinite_ammo = 1.0 if enabled else 0.0


## The scene decides the starting value (the combined lab arms it by default), so
## the switch reads the weapon each time the panel opens instead of trusting the
## state it built in _ready, which runs before the lab's own setup.
func _sync_lab_toggle() -> void:
	if _infinite_ammo_toggle == null or not is_instance_valid(_weapon):
		return
	_infinite_ammo_toggle.set_pressed_no_signal(_weapon.infinite_ammo >= 0.5)
	if _projectile_toggle != null:
		var manager := _weapon.projectile_manager
		var available := is_instance_valid(manager)
		_projectile_toggle.visible = available and _active_category in [CATEGORY_ALL, &"projectiles"]
		_trajectory_toggle.visible = _projectile_toggle.visible
		_projectile_category.visible = available
		if available:
			_projectile_toggle.set_pressed_no_signal(manager.enabled)
			_trajectory_toggle.set_pressed_no_signal(manager.debug_trajectories)
		_sync_projectile_parameters()


func _refresh_weapon_rows(_slot: GunplayWeapon.Slot) -> void:
	_gunplay = _weapon.config
	_gunplay_reset.text = "Rétablir les réglages : %s" % _gunplay.display_name
	_update_all_rows()
	_sync_projectile_parameters()


func reset_gunplay_defaults() -> void:
	var defaults := _weapon.defaults_for(_weapon.current_slot) if _weapon != null else GunplayConfig.new()
	var pistol_selected := _weapon == null or _weapon.current_slot == GunplayWeapon.Slot.PISTOL
	for spec in GunplayTuning.ROWS:
		var key: StringName = spec["key"]
		if spec["target"] != &"gunplay_dummies" or pistol_selected or _active_category == &"dummy":
			_write_parameter(key, float(defaults.get(key)))
	_update_all_rows()
	_schedule_save()


func reset_animation_defaults() -> void:
	_apply_values(_animation_defaults)
	_update_all_rows()
	_schedule_save()


func reset_to_p02() -> void:
	apply_profile(MovementProfiles.ORIGINAL)
	apply_slide_preset(MovementProfiles.SLIDE_P03)
	neutralise_immersion()
	_current_profile = MovementProfiles.ORIGINAL
	_profile_label.text = "Réinitialisé : P0.2 + glissade P0.3 (effets visuels neutres)"


func save_custom_profile() -> void:
	_custom_values = current_values()
	_current_profile = MovementProfiles.CUSTOM
	_profile_label.text = LABEL_CUSTOM_SAVED
	_update_custom_buttons()
	_settings_dirty = true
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
	if _open:
		_sync_lab_toggle()
		if _arena_ai_panel != null:
			_arena_ai_panel.refresh()
		if _audio_mix_panel != null:
			_audio_mix_panel.refresh()
	elif _audio_mix_panel != null:
		_audio_mix_panel.stop_preview()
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
	if _open and (event.is_action_pressed(&"release_mouse") or event.is_action_pressed(&"pause")):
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
	if _weapon != null:
		var p90 := _weapon.config_for(GunplayWeapon.Slot.SMG)
		var values: Dictionary = saved["smg"]
		for spec in GunplayTuning.ROWS:
			var key: StringName = spec["key"]
			if spec["target"] == &"gunplay" and values.has(key):
				p90.set(key, clampf(values[key], float(spec["min"]), float(spec["max"])))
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
	_settings_dirty = true
	_save_timer.start()


func _save_settings() -> void:
	if _loading or _store == null or not _settings_dirty:
		return
	var values := current_values()
	var p90_values: Dictionary[StringName, float] = {}
	if is_instance_valid(_weapon):
		var pistol := _weapon.config_for(GunplayWeapon.Slot.PISTOL)
		var p90 := _weapon.config_for(GunplayWeapon.Slot.SMG)
		for spec in GunplayTuning.ROWS:
			var key: StringName = spec["key"]
			values[key] = float(pistol.get(key))
			if spec["target"] == &"gunplay":
				p90_values[key] = float(p90.get(key))
	_settings_dirty = _store.save_settings(values, _custom_values, _current_profile, p90_values) != OK


func _update_custom_buttons() -> void:
	if _load_custom_button != null:
		_load_custom_button.disabled = _custom_values.is_empty()


func _build_rows() -> void:
	for spec in ROW_SPECS:
		var key: StringName = spec["key"]
		var line := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = String(spec["label"])
		name_label.custom_minimum_size = Vector2(240.0, 0.0)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.add_theme_font_size_override("font_size", 14)
		line.add_child(name_label)
		var slider := HSlider.new()
		slider.min_value = float(spec["min"])
		slider.max_value = float(spec["max"])
		slider.step = float(spec["step"])
		slider.custom_minimum_size = Vector2(120.0, 22.0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.value_changed.connect(_on_slider_changed.bind(key))
		line.add_child(slider)
		var value_label := Label.new()
		value_label.custom_minimum_size = Vector2(78.0, 0.0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.theme_type_variation = &"MetricLabel"
		value_label.add_theme_font_size_override("font_size", 14)
		line.add_child(value_label)
		_rows_box.add_child(line)
		_rows[key] = slider
		_value_labels[key] = value_label
		_row_nodes[key] = line


func _build_category_bar() -> void:
	var margin := $Panel/Margin as MarginContainer
	var panel := $Panel as PanelContainer
	var rail_margin := MarginContainer.new()
	rail_margin.name = "RailMargin"
	rail_margin.add_theme_constant_override("margin_left", 16)
	rail_margin.add_theme_constant_override("margin_top", 12)
	rail_margin.add_theme_constant_override("margin_bottom", 12)
	rail_margin.add_theme_constant_override("margin_right", 16)
	panel.add_child(rail_margin)
	var rail_outer := HBoxContainer.new()
	rail_margin.add_child(rail_outer)
	var rail_scroll := ScrollContainer.new()
	rail_scroll.custom_minimum_size.x = 218
	rail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rail_outer.add_child(rail_scroll)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_outer.add_child(spacer)
	rail_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 254)
	_category_rail = VBoxContainer.new()
	_category_rail.name = "CategoryBar"
	_category_rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_category_rail.add_theme_constant_override("separation", 4)
	rail_scroll.add_child(_category_rail)
	var caption := Label.new()
	caption.text = "LABORATOIRE / F1"
	caption.theme_type_variation = &"AccentLabel"
	_category_rail.add_child(caption)
	_category_rail.add_child(_category_button(CATEGORY_ALL, "Tout"))
	for category in CATEGORIES:
		_category_rail.add_child(_category_button(category["id"], String(category["label"])))
	_category_title = Label.new()
	_category_title.theme_type_variation = &"HeadingLabel"
	_category_title.add_theme_font_size_override("font_size", 20)
	_layout.add_child(_category_title)
	var parameters := _layout.get_node("Parameters") as Control
	_layout.move_child(_category_title, parameters.get_index())
	_mobility_diagnostics = Label.new()
	_mobility_diagnostics.theme_type_variation = &"MutedLabel"
	_mobility_diagnostics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_layout.add_child(_mobility_diagnostics)
	_layout.move_child(_mobility_diagnostics, parameters.get_index())
	_category_actions = HFlowContainer.new()
	_mobility_reset = Button.new()
	_mobility_reset.text = "Valeurs mobilité par défaut"
	_mobility_reset.theme_type_variation = &"CompactButton"
	_mobility_reset.pressed.connect(_reset_mobility_category)
	_category_actions.add_child(_mobility_reset)
	_mobility_export = Button.new()
	_mobility_export.text = "Copier calibration JSON"
	_mobility_export.theme_type_variation = &"CompactButton"
	_mobility_export.pressed.connect(func(): DisplayServer.clipboard_set(JSON.stringify(current_values(), "  ")))
	_category_actions.add_child(_mobility_export)
	_category_actions.add_child(_animation_reset)
	_category_actions.add_child(_gunplay_reset)
	_category_actions.add_child(_aim_advanced)
	_layout.add_child(_category_actions)
	_layout.move_child(_category_actions, parameters.get_index())


## Lab convenience next to the title: the reserve never runs out, but the
## magazine still empties and must be reloaded. Session-only by design, so it is
## not one of the persisted tuning rows.
func _category_button(category: StringName, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.theme_type_variation = &"NavigationButton"
	button.toggle_mode = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 34
	button.set_pressed_no_signal(category == _active_category)
	button.pressed.connect(set_category_filter.bind(category))
	_category_buttons[category] = button
	return button


func _build_lab_toggle() -> void:
	_infinite_ammo_toggle = CheckButton.new()
	_infinite_ammo_toggle.name = "InfiniteAmmoToggle"
	_infinite_ammo_toggle.text = "Munitions infinies"
	_infinite_ammo_toggle.tooltip_text = (
		"Le chargeur se vide et se recharge normalement ; la réserve ne s'épuise jamais.")
	_infinite_ammo_toggle.visible = is_instance_valid(_weapon)
	_infinite_ammo_toggle.toggled.connect(_set_infinite_ammo)
	_sync_lab_toggle()
	var title := _layout.get_node_or_null("Title") as Label
	if title == null:
		_layout.add_child(_infinite_ammo_toggle)
		return
	var row := HBoxContainer.new()
	row.name = "TitleRow"
	_layout.add_child(row)
	_layout.move_child(row, title.get_index())
	_layout.remove_child(title)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	row.add_child(_infinite_ammo_toggle)


func _build_projectile_toggles() -> void:
	_projectile_toggle = CheckButton.new()
	_projectile_toggle.name = "LabProjectileToggle"
	_projectile_toggle.text = "Projectiles simulés (solo)"
	_projectile_toggle.toggled.connect(func(value: bool):
		if is_instance_valid(_weapon) and is_instance_valid(_weapon.projectile_manager):
			if is_instance_valid(_arena_session):
				_arena_session.set_projectiles(value)
			else:
				_weapon.projectile_manager.enabled = value
			if value:
				set_category_filter(&"projectiles")
			else:
				set_category_filter(CATEGORY_ALL))
	_trajectory_toggle = CheckButton.new()
	_trajectory_toggle.name = "LabTrajectoryToggle"
	_trajectory_toggle.text = "Historique des trajectoires"
	_trajectory_toggle.toggled.connect(func(value: bool):
		if is_instance_valid(_weapon) and is_instance_valid(_weapon.projectile_manager):
			_weapon.projectile_manager.debug_trajectories = value)
	var row := HFlowContainer.new()
	_layout.add_child(row)
	var parameters := _layout.get_node("Parameters") as Control
	_layout.move_child(row, parameters.get_index())
	row.add_child(_projectile_toggle)
	row.add_child(_trajectory_toggle)
	_projectile_toggle.hide()
	_trajectory_toggle.hide()
	_projectile_category = _category_button(&"projectiles", "Balistique & physique")
	_category_rail.add_child(_projectile_category)
	_projectile_category.hide()
	_projectile_scroll = ScrollContainer.new()
	_projectile_scroll.name = "LabProjectileScroll"
	_projectile_scroll.custom_minimum_size = parameters.custom_minimum_size
	_projectile_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_projectile_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_layout.add_child(_projectile_scroll)
	_layout.move_child(_projectile_scroll, parameters.get_index())
	_projectile_parameters = VBoxContainer.new()
	_projectile_parameters.name = "LabProjectileParameters"
	_projectile_parameters.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_projectile_scroll.add_child(_projectile_parameters)
	_add_projectile_parameter(&"initial_speed", "Vitesse (m/s)", 5.0, 1000.0, 5.0)
	_add_projectile_parameter(&"gravity", "Gravité (m/s²)", 0.0, 25.0, 0.01)
	_add_projectile_parameter(&"damping", "Amortissement (1/s)", 0.0, 2.0, 0.01)
	_add_projectile_parameter(&"maximum_distance", "Limite de vol (m)", 1.0, 250.0, 1.0)
	var reset := Button.new()
	reset.theme_type_variation = &"CompactButton"
	reset.text = "Rétablir le profil de vol"
	reset.pressed.connect(_reset_projectile_profile)
	_projectile_parameters.add_child(reset)
	var replay := Button.new()
	replay.theme_type_variation = &"CompactButton"
	replay.name = "LabReplayButton"
	replay.text = "Rejouer le dernier vol (3 s)"
	replay.pressed.connect(func():
		if is_instance_valid(_weapon) and is_instance_valid(_weapon.projectile_manager):
			if _weapon.projectile_manager.replay_last():
				toggle())
	_projectile_parameters.add_child(replay)
	for entry: Array in [["Pas de tir long", "WorldPhysics/LongFiringLine"], ["Pas de tir court", "FiringLine"], ["Piscine", "WorldPhysics/PoolEntrySpawn"]]:
		var go := Button.new()
		go.theme_type_variation = &"CompactButton"
		go.text = entry[0]
		go.pressed.connect(_teleport_lab.bind(String(entry[1])))
		_projectile_parameters.add_child(go)
	var reset_world := Button.new()
	reset_world.theme_type_variation = &"CompactButton"
	reset_world.text = "Réinitialiser les objets"
	reset_world.pressed.connect(func():
		var course := get_tree().current_scene.get_node_or_null("Zones/GunplayLab/WorldPhysics") as LabWorldPhysics
		if course != null:
			course.reset_props())
	_projectile_parameters.add_child(reset_world)
	_projectile_scroll.hide()


func _teleport_lab(path: String) -> void:
	var marker := get_tree().current_scene.get_node_or_null("Zones/GunplayLab/" + path) as Marker3D
	if marker != null and is_instance_valid(player):
		player.set_spawn_transform(marker.global_transform)
		toggle()


func _add_projectile_parameter(key: StringName, caption: String, minimum: float,
		maximum: float, increment: float) -> void:
	var row := HBoxContainer.new()
	_projectile_parameters.add_child(row)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var input := SpinBox.new()
	input.name = String(key)
	input.min_value = minimum
	input.max_value = maximum
	input.step = increment
	input.value_changed.connect(func(value: float):
		if is_instance_valid(_weapon) and is_instance_valid(_weapon.projectile_manager):
			_weapon.config.projectile_profile.set(key, value))
	row.add_child(input)
	_projectile_inputs[key] = input


func _reset_projectile_profile() -> void:
	if not is_instance_valid(_weapon):
		return
	var defaults := _weapon.defaults_for(_weapon.current_slot)
	for key in _projectile_inputs:
		_weapon.config.projectile_profile.set(key, defaults.projectile_profile.get(key))
	_sync_projectile_parameters()


func _build_audio_mix() -> void:
	var button := _category_button(&"audio_lab", "Audio")
	_category_rail.add_child(button)
	_audio_mix_panel = LabAudioMixPanel.new()
	_audio_mix_panel.name = "LabAudioMix"
	var parameters := _layout.get_node("Parameters") as Control
	_audio_mix_panel.custom_minimum_size = parameters.custom_minimum_size
	_audio_mix_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout.add_child(_audio_mix_panel)
	_layout.move_child(_audio_mix_panel, parameters.get_index())
	_audio_mix_panel.hide()


func _sync_projectile_parameters() -> void:
	if _projectile_parameters == null or not is_instance_valid(_weapon):
		return
	var manager := _weapon.projectile_manager
	var showing := is_instance_valid(manager) and _active_category == &"projectiles"
	_projectile_scroll.visible = showing
	_projectile_toggle.visible = is_instance_valid(manager) and _active_category in [CATEGORY_ALL, &"projectiles"]
	_trajectory_toggle.visible = _projectile_toggle.visible
	var audio_showing := _audio_mix_panel != null and _active_category == &"audio_lab"
	if _audio_mix_panel != null:
		_audio_mix_panel.visible = audio_showing
		if not audio_showing:
			_audio_mix_panel.stop_preview()
	(_layout.get_node("Parameters") as Control).visible = not showing and not audio_showing
	if showing:
		for key in _projectile_inputs:
			_projectile_inputs[key].set_value_no_signal(float(_weapon.config.projectile_profile.get(key)))


func _build_slide_actions() -> void:
	var bar := HFlowContainer.new()
	bar.name = "SlideActions"
	var hint := Label.new()
	hint.text = "C · Accroupissement / glissade"
	bar.add_child(hint)
	for preset: StringName in [MovementProfiles.SLIDE_P03, MovementProfiles.SLIDE_P031]:
		var button := Button.new()
		button.theme_type_variation = &"CompactButton"
		button.text = "Glissade : %s" % MovementProfiles.slide_display_name(preset)
		button.pressed.connect(apply_slide_preset.bind(preset))
		bar.add_child(button)
	var neutral_button := Button.new()
	neutral_button.theme_type_variation = &"CompactButton"
	neutral_button.name = "NeutralImmersion"
	neutral_button.text = "Immersion neutre"
	neutral_button.pressed.connect(neutralise_immersion)
	bar.add_child(neutral_button)
	var actions := _layout.get_node("Actions") as Control
	_layout.add_child(bar)
	_layout.move_child(bar, actions.get_index())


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
	match key:
		&"dummy_mode":
			label.text = ["Par cible", "Statique", "Marche", "Course"][clampi(roundi(value), 0, 3)]
		&"show_hitboxes", &"viewmodel_debug", &"trigger_debug", &"motion_gunplay_debug":
			label.text = "Oui" if value >= 0.5 else "Non"
		&"armed_sprint_multiplier":
			label.text = "%.2f× / %.2f m/s" % [value, player.sprint_speed * value]
		&"aim_speed":
			label.text = "%.2f" % (GunplayHandling.ADS_TIME_SCALE / maxf(value, 0.1))
		_:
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
		&"stamina":
			return player.stamina if is_instance_valid(player) else null
		&"lean":
			return player.lean if is_instance_valid(player) else null
		&"input":
			return _input
		&"camera":
			return _camera
		&"visual":
			return _visual
		&"gunplay":
			return _gunplay
		&"gunplay_dummies":
			return _weapon.config_for(GunplayWeapon.Slot.PISTOL) if _weapon != null else null
	return null


func _spec(key: StringName) -> Dictionary:
	for spec in ROW_SPECS:
		if spec["key"] == key:
			return spec
	return {}
