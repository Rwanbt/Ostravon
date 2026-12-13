class_name ArenaLab
extends Node3D

@export var solo_spawn: Marker3D
@export var training_enabled := false
@export var candidate_material_review := false
@export var runtime_material_review := false

const CandidateMaterials = preload("res://labs/arena_lab/arena_candidate_materials.gd")
const RuntimeMaterials = preload("res://labs/arena_lab/arena_runtime_materials.gd")
var _candidate_materials := CandidateMaterials.new()
var _runtime_materials := RuntimeMaterials.new()
var _network_mode := false

var training: ArenaTrainingSession

@onready var _player := get_node_or_null("Player") as FpsController
@onready var _local_input := get_node_or_null("Player/LocalInput") as LocalFpsInput


func _enter_tree() -> void:
	var weapon := get_node_or_null("Player/GunplayWeapon") as GunplayWeapon
	if weapon != null:
		weapon.arena_sniper = true


func _ready() -> void:
	if _player == null:
		return
	var candidate_requested := candidate_material_review \
			or OS.get_cmdline_user_args().has("--arena-material-review") \
			or OS.get_environment("OSTRAVON_ARENA_MATERIAL_REVIEW") == "1"
	var runtime_requested := runtime_material_review or OS.get_cmdline_user_args().has("--arena-runtime-material-review")
	if DisplayServer.get_name() != "headless":
		if candidate_requested and runtime_requested:
			_candidate_materials.reject("Conflicting material review modes.")
			_runtime_materials.reject("Conflicting material review modes.")
			push_warning("Conflicting material review modes; neither enabled.")
		elif runtime_requested:
			if not set_runtime_materials_enabled(true):
				push_warning(str(runtime_materials_report()["error"]))
		elif candidate_requested:
			if not set_candidate_materials_enabled(true):
				push_warning(str(candidate_materials_report()["error"]))
	_player.set_spawn_transform(solo_spawn.global_transform)
	_local_input.activate()
	var pause := PauseMenu.new()
	pause.setup(_local_input, get_node_or_null("FpsSettingsPanel") as FpsSettingsPanel)
	add_child(pause)
	var hud := PlayerHud.new()
	hud.player = _player
	hud.map_world = self
	hud.weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	add_child(hud)
	if training_enabled:
		training = ArenaTrainingSession.new()
		training.name = "ArenaTrainingSession"
		add_child(training)
		var calibration := get_node_or_null("FpsSettingsPanel") as FpsSettingsPanel
		training.setup(self, _player, solo_spawn.global_transform, hud, pause, calibration)
		if calibration != null:
			calibration.install_arena_ai_panel(training)
		var config := ArenaTrainingConfig.load_saved()
		training.request_config(config)
		pause.configure_training(training, config)
		pause.open_training.call_deferred()


func set_candidate_materials_enabled(enabled: bool) -> bool:
	if enabled:
		if _network_mode:
			return _candidate_materials.reject("Candidate materials disabled in network mode.")
		if _runtime_materials.report()["enabled"]:
			return _candidate_materials.reject("Disable native runtime review first.")
		return _candidate_materials.enable(self)
	return _candidate_materials.disable()


func candidate_materials_report() -> Dictionary:
	return _candidate_materials.report()


func set_runtime_materials_enabled(enabled: bool) -> bool:
	if enabled:
		if _network_mode:
			return _runtime_materials.reject("Native runtime materials disabled in network mode.")
		if _candidate_materials.report()["enabled"]:
			return _runtime_materials.reject("Disable candidate review first.")
		return _runtime_materials.enable(self)
	return _runtime_materials.disable()


func runtime_materials_report() -> Dictionary:
	return _runtime_materials.report()


func configure_network_mode() -> void:
	_network_mode = true
	_candidate_materials.disable()
	_runtime_materials.disable()
	for path in ["Player", "FpsDebugHud", "FpsSettingsPanel", "GunplayHud"]:
		var solo_node := get_node(path)
		remove_child(solo_node)
		solo_node.queue_free()
