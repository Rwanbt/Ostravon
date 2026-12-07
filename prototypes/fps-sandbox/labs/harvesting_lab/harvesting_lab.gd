extends Node3D

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const Equipment = preload("res://systems/inventory/inventory_tool_equipment.gd")
const ToolView = preload("res://labs/harvesting_lab/tool_view.gd")
const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")
const Harvest = preload("res://systems/harvesting/harvest_transaction.gd")
const REACH_METERS: float = Harvest.REACH_METERS
const SWING_INTERVAL: float = 0.6
const WOOD_REGENERATION: float = 20.0
const STONE_REGENERATION: float = 30.0
const IRON_REGENERATION: float = 45.0
const EQUIP_TOOL: StringName = &"inventory_equip_tool"
const EQUIP_FREE: StringName = &"inventory_equip_free"
const HOLSTER: StringName = &"inventory_holster_tool"
const USE_TOOL: StringName = &"inventory_use_tool"

var _catalog := Catalog.new()
var _bag := Bag.new()
var _bar: Quickbar
var _equipment: Equipment
var _view: ToolView
var _ready_for_input: bool = false
var _harvest := Harvest.new()
var _next_instance_id: int = 3
var _pending_swing: bool = false
var _cooldown: float = 0.0

@onready var _player: FpsController = $Player
@onready var _local_input: LocalFpsInput = $Player/LocalInput
@onready var _status: Label = $Hud/Status
@onready var _resource_prompt: Label = $Hud/ResourcePrompt


func _ready() -> void:
	if not _seed():
		_status.text = "Initialisation du sac impossible."
		return
	if not _spawn_resources():
		_status.text = "Initialisation des gisements impossible."
		return
	_install_key(EQUIP_TOOL, KEY_3)
	_install_key(EQUIP_FREE, KEY_6)
	_install_key(HOLSTER, KEY_0)
	if not InputMap.has_action(USE_TOOL):
		InputMap.add_action(USE_TOOL)
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event(USE_TOOL, mouse)
	# No firearm may handle the same input in this isolated tool laboratory.
	_player.get_node("GunplayWeapon/Input").process_mode = Node.PROCESS_MODE_DISABLED
	var weapon := _player.get_node("GunplayWeapon") as GunplayWeapon
	weapon.set_equipped(false)
	_player.set_spawn_transform($Spawn.global_transform)
	_local_input.activate()
	_view = ToolView.new()
	_player.first_person_camera.add_child(_view)
	_ready_for_input = true
	_update_view()


func _seed() -> bool:
	if _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		return false
	if _bag.configure(_catalog, 16, 30000) != OK:
		return false
	if _bag.insert(0, 1, "lab_axe", 1) != Bag.Result.ACCEPTED:
		return false
	if _bag.insert(1, 2, "lab_pickaxe", 1) != Bag.Result.ACCEPTED:
		return false
	_bar = Quickbar.new(_bag)
	_equipment = Equipment.new(_bag, _bar)
	return _bar.bind_slot(2, 1) == Quickbar.Result.ACCEPTED \
		and _bar.bind_slot(5, 2) == Quickbar.Result.ACCEPTED


func _install_key(action: StringName, default_key: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var key := InputEventKey.new()
	key.keycode = default_key
	InputMap.action_add_event(action, key)


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_for_input or not _local_input.is_captured() or not _player.first_person_camera.current:
		return
	if event.is_action_pressed(EQUIP_TOOL, false, true):
		_equip(2)
	elif event.is_action_pressed(EQUIP_FREE, false, true):
		_equip(5)
	elif event.is_action_pressed(HOLSTER, false, true):
		_equipment.holster()
		_update_view()
	elif event.is_action_pressed(USE_TOOL, false, true):
		_pending_swing = true
	else:
		return
	get_viewport().set_input_as_handled()


func _equip(index: int) -> void:
	if _equipment.equip(index) != Equipment.Result.ACCEPTED:
		_status.text = "Outil absent ou incompatible."
		return
	_update_view()


func _update_view() -> void:
	var stack := _equipment.active_tool()
	_view.present(stack.get("item_id", ""))
	var active: String = "Rangé" if stack.is_empty() else _catalog.definition(stack["item_id"])["display_name"]
	_status.text = "Outil : %s | Sac : %.2f kg" % [active, _bag.weight_grams() / 1000.0]


func _spawn_resources() -> bool:
	var layouts: Array[Dictionary] = [
		{"resource": "lab_wood", "tool": "lab_axe", "capacity": 12, "regeneration": WOOD_REGENERATION, "position": Vector3(-3, 0, 0)},
		{"resource": "lab_wood", "tool": "lab_axe", "capacity": 12, "regeneration": WOOD_REGENERATION, "position": Vector3(-4, 0, -3)},
		{"resource": "lab_stone", "tool": "lab_pickaxe", "capacity": 10, "regeneration": STONE_REGENERATION, "position": Vector3(2, 0, 0)},
		{"resource": "lab_stone", "tool": "lab_pickaxe", "capacity": 10, "regeneration": STONE_REGENERATION, "position": Vector3(4, 0, -2)},
		{"resource": "lab_iron_ore", "tool": "lab_pickaxe", "capacity": 8, "regeneration": IRON_REGENERATION, "position": Vector3(0, 0, -4)},
	]
	for layout: Dictionary in layouts:
		var node := ResourceNode.new()
		if node.configure(_catalog, layout["resource"], layout["tool"], layout["capacity"],
				layout["regeneration"]) != OK:
			node.free()
			return false
		$Resources.add_child(node)
		node.position = layout["position"]
	return true


func _resource_hit() -> Dictionary:
	var camera := _player.first_person_camera
	var origin := camera.global_position
	var endpoint := origin - camera.global_basis.z * REACH_METERS
	var query := PhysicsRayQueryParameters3D.create(origin, endpoint, 1, [_player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)


func _harvest_swing(hit: Dictionary) -> void:
	if _cooldown > 0.0:
		return
	if _equipment.active_tool().is_empty():
		_status.text = "Équipez un outil."
		return
	if not _view.swing():
		return
	_cooldown = SWING_INTERVAL
	var node := hit.get("collider") as ResourceNode
	if node == null:
		_status.text = "Aucun gisement à portée."
		return
	var point: Vector3 = hit["position"]
	var distance := _player.first_person_camera.global_position.distance_to(point)
	var result := _harvest.harvest(_bag, _equipment, node.deposit, distance, true, _next_instance_id)
	if result == Harvest.Result.ACCEPTED:
		_next_instance_id += 1
		node.refresh_visual()
		var name_text: String = _catalog.definition(node.deposit.resource_id())["display_name"]
		_status.text = "+1 %s | Sac : %.2f / %.2f kg" % [
			name_text, _bag.weight_grams() / 1000.0, _bag.max_weight_grams() / 1000.0]
		return
	match result:
		Harvest.Result.WRONG_TOOL:
			_status.text = "Outil incompatible."
		Harvest.Result.DEPLETED:
			_status.text = "Gisement épuisé."
		Harvest.Result.INVENTORY_REFUSED:
			_status.text = "Récolte refusée : " + str(Bag.Result.keys()[_harvest.last_inventory_result])
		_:
			_status.text = "Récolte impossible."


func _physics_process(delta: float) -> void:
	if not _ready_for_input:
		return
	for child: Node in $Resources.get_children():
		var resource := child as ResourceNode
		if resource != null:
			resource.advance(delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	var swing_requested := _pending_swing
	_pending_swing = false
	if not _local_input.is_captured() or not _player.first_person_camera.current:
		_resource_prompt.text = ""
		return
	var hit := _resource_hit()
	if swing_requested:
		_harvest_swing(hit)
	var node := hit.get("collider") as ResourceNode
	if node == null:
		_resource_prompt.text = ""
		return
	var deposit := node.deposit
	var tool := _catalog.definition(deposit.required_tool_id())
	var compatible := _equipment.matches_tool(deposit.required_tool_id())
	_resource_prompt.text = "%s | %d/%d\nOutil : %s — %s" % [
		_catalog.definition(deposit.resource_id())["display_name"],
		deposit.remaining(), deposit.capacity(), tool["display_name"],
		"compatible" if compatible else "requis"]
	if deposit.is_depleted():
		if deposit.regeneration_enabled():
			_resource_prompt.text += "\nÉpuisé — retour dans %d s" % ceili(deposit.regeneration_left())
		else:
			_resource_prompt.text += "\nGisement épuisé."
