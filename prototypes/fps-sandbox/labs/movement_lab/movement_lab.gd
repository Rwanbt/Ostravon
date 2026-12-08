extends Node3D

const InventoryOverlay = preload("res://ui/inventory/inventory_overlay.gd")
const WorldField = preload("res://systems/inventory/world_item_field.gd")
const Catalog = preload("res://systems/inventory/item_catalog.gd")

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
	var world := WorldField.new()
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		push_error("Shared inventory catalog failed to load")
		return
	world.name = "WorldItemField"
	world.setup(_local_input, _player.first_person_camera, _player.get_rid(),
		Vector3(_player.global_position.x, 0.0, _player.global_position.z), catalog)
	add_child(world)
	var inventory := InventoryOverlay.new()
	inventory.setup(_local_input, pause, get_node_or_null("FpsSettingsPanel") as FpsSettingsPanel,
		hud.weapon, world, catalog)
	add_child(inventory)
