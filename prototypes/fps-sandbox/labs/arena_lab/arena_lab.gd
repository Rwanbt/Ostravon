class_name ArenaLab
extends Node3D

@export var solo_spawn: Marker3D
@export var training_enabled := false
@export var candidate_material_review := false

const CandidateMaterials = preload("res://labs/arena_lab/arena_candidate_materials.gd")
var _candidate_materials := CandidateMaterials.new()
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
	if DisplayServer.get_name() != "headless" and (candidate_material_review \
			or OS.get_cmdline_user_args().has("--arena-material-review") \
			or OS.get_environment("OSTRAVON_ARENA_MATERIAL_REVIEW") == "1"):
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
		return _candidate_materials.enable(self)
	return _candidate_materials.disable()


func candidate_materials_report() -> Dictionary:
	return _candidate_materials.report()


func configure_network_mode() -> void:
	_network_mode = true
	_candidate_materials.disable()
	for path in ["Player", "FpsDebugHud", "FpsSettingsPanel", "GunplayHud"]:
		var solo_node := get_node(path)
		remove_child(solo_node)
		solo_node.queue_free()
