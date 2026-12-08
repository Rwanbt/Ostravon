extends Node3D

const InventoryOverlay = preload("res://ui/inventory/inventory_overlay.gd")

@onready var _player: FpsController = $Player
@onready var _spawn: Marker3D = $Zones/Spawn/PlayerSpawn
@onready var _local_input: LocalFpsInput = $Player/LocalInput


func _ready() -> void:
	_player.set_spawn_transform(_spawn.global_transform)
	_local_input.activate()
	var pause := PauseMenu.new()
	pause.setup(_local_input, get_node_or_null("FpsSettingsPanel") as FpsSettingsPanel)
	add_child(pause)
	var hud := PlayerHud.new()
	hud.weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	add_child(hud)
	var inventory := InventoryOverlay.new()
	inventory.setup(_local_input, pause, get_node_or_null("FpsSettingsPanel") as FpsSettingsPanel, hud.weapon)
	add_child(inventory)
