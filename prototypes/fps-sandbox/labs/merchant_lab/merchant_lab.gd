extends Node3D

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Merchant = preload("res://systems/inventory/inventory_merchant.gd")
const ShopPanel = preload("res://labs/merchant_lab/shop_panel.gd")
const INTERACT: StringName = &"inventory_merchant_interact"
const REACH_METERS: float = 2.5
const TEST_PRICES := {
	"lab_component": {"buy": 20, "sell": 10},
	"lab_bandage": {"buy": 15, "sell": 8},
	"lab_cell": {"buy": 40, "sell": 20},
	"lab_tool": {"buy": 100, "sell": 50},
	"lab_shield_cell": {"buy": 45, "sell": 22},
	"lab_ammo": {"buy": 2, "sell": 1},
	"lab_pistol": {"buy": 250, "sell": 125},
}

var _catalog := Catalog.new()
var _bag := Bag.new()
var _stock := Bag.new()
var _merchant := Merchant.new()
var _panel: ShopPanel
var _pending_open: bool = false
var _initialized: bool = false

@onready var _player: FpsController = $Player
@onready var _local_input: LocalFpsInput = $Player/LocalInput
@onready var _prompt: Label = $Hud/Prompt
@onready var _crosshair: Label = $Hud/Crosshair


func _ready() -> void:
	if not _seed():
		_prompt.text = "Erreur d'initialisation du commerce."
		return
	_panel = ShopPanel.new()
	$Hud.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	_panel.configure(_bag, _stock, _catalog, _merchant)
	_panel.close_requested.connect(_close_shop)
	_panel.hide()
	if not InputMap.has_action(INTERACT):
		InputMap.add_action(INTERACT)
		var event := InputEventKey.new()
		event.keycode = KEY_E
		InputMap.action_add_event(INTERACT, event)
	_player.set_spawn_transform($Spawn.global_transform)
	_local_input.activate()
	_initialized = true


func _seed() -> bool:
	if _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		return false
	if _bag.configure(_catalog, 16, 30000) != OK or _stock.configure(_catalog, 16, 30000) != OK:
		return false
	if _bag.insert(0, 1, "lab_component", 12) != Bag.Result.ACCEPTED:
		return false
	if _bag.insert(1, 2, "lab_bandage", 2) != Bag.Result.ACCEPTED:
		return false
	var items: Array[String] = ["lab_bandage", "lab_cell", "lab_tool", "lab_shield_cell", "lab_ammo", "lab_pistol"]
	var amounts: Array[int] = [5, 3, 1, 2, 60, 1]
	for index in range(items.size()):
		if _stock.insert(index, index + 10, items[index], amounts[index]) != Bag.Result.ACCEPTED:
			return false
	return _merchant.configure(_bag, _stock, TEST_PRICES, 500, 3000) == OK


func _input(event: InputEvent) -> void:
	if _initialized and _panel.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_shop()


func _unhandled_input(event: InputEvent) -> void:
	if not _initialized or _panel.visible or not _local_input.is_captured():
		return
	if event.is_action_pressed(INTERACT, false, true):
		_pending_open = true
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if not _initialized:
		return
	var reachable := _can_interact()
	if _panel.visible:
		if not reachable:
			_close_shop()
		return
	_prompt.text = "%s — Commercer" % _interaction_hint() if reachable else "Approchez-vous du marchand."
	if _pending_open:
		_pending_open = false
		if reachable and _local_input.is_captured():
			_open_shop()


func _interaction_hint() -> String:
	var events := InputMap.action_get_events(INTERACT)
	return events[0].as_text() if not events.is_empty() else "Interaction"


func _can_interact() -> bool:
	var camera := _player.first_person_camera
	if not camera.current:
		return false
	var origin := camera.global_position
	var endpoint := origin - camera.global_basis.z * REACH_METERS
	var query := PhysicsRayQueryParameters3D.create(origin, endpoint, 1, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider") == $Merchant


func _open_shop() -> void:
	_local_input.set_capture(false)
	_local_input.set_suspended(true)
	_panel.refresh("Choisissez une pile à acheter ou à vendre.")
	_prompt.hide()
	_crosshair.hide()
	_panel.show()


func _close_shop() -> void:
	_panel.hide()
	_prompt.show()
	_crosshair.show()
	_local_input.set_suspended(false)
	_local_input.set_capture(true)
