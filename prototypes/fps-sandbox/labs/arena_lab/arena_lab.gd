class_name ArenaLab
extends Node3D

@export var solo_spawn: Marker3D

@onready var _player := get_node_or_null("Player") as FpsController
@onready var _local_input := get_node_or_null("Player/LocalInput") as LocalFpsInput


func _enter_tree() -> void:
	var weapon := get_node_or_null("Player/GunplayWeapon") as GunplayWeapon
	if weapon != null:
		weapon.arena_sniper = true


func _ready() -> void:
	if _player == null:
		return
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


func configure_network_mode() -> void:
	for path in ["Player", "FpsDebugHud", "FpsSettingsPanel", "GunplayHud"]:
		var solo_node := get_node(path)
		remove_child(solo_node)
		solo_node.queue_free()
