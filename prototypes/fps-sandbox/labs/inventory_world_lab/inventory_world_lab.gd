extends Node3D

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const Drops = preload("res://systems/inventory/inventory_world_drops.gd")
const REACH_METERS: float = 2.5
const DROP_SIZE := Vector3(0.30, 0.30, 0.30)
const GROUP_SIZE := Vector3(0.50, 0.30, 0.38)
const SURFACE_CLEARANCE: float = 0.025
const ACTION_PICKUP: StringName = &"inventory_world_pickup"
const ACTION_DROP: StringName = &"inventory_world_drop"
const ACTION_NEXT: StringName = &"inventory_world_next"
const ACTION_MARK: StringName = &"inventory_world_mark"
const ACTION_GROUP: StringName = &"inventory_world_drop_group"

var _catalog := Catalog.new()
var _bag := Bag.new()
var _quickbar: Quickbar
var _drops: Drops
var _bodies: Dictionary[int, StaticBody3D] = {}
var _selected_slot: int = 0
var _marked: Array[int] = []
var _pending: StringName = &""
var _ready_for_input: bool = false

@onready var _player: FpsController = $Player
@onready var _input: LocalFpsInput = $Player/LocalInput
@onready var _status: Label = $Hud/Status
@onready var _summary: Label = $Hud/Summary
@onready var _prompt: Label = $Hud/Prompt


func _ready() -> void:
	if _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		_status.text = _catalog.last_error
		return
	if _bag.configure(_catalog, 16, 30000) != OK:
		_status.text = "Configuration du sac impossible."
		return
	_quickbar = Quickbar.new(_bag)
	_drops = Drops.new(_catalog)
	var item_ids: Array[String] = ["lab_bandage", "lab_component", "lab_tool"]
	var amounts: Array[int] = [5, 12, 1]
	for index in range(item_ids.size()):
		if _bag.insert(index, index + 1, item_ids[index], amounts[index]) != Bag.Result.ACCEPTED:
			_status.text = "Initialisation du sac impossible."
			return
	if _quickbar.bind_slot(3, 1) != Quickbar.Result.ACCEPTED:
		_status.text = "Initialisation du raccourci impossible."
		return
	_install_action(ACTION_PICKUP, KEY_E)
	_install_action(ACTION_DROP, KEY_G)
	_install_action(ACTION_NEXT, KEY_N)
	_install_action(ACTION_MARK, KEY_B)
	_install_action(ACTION_GROUP, KEY_H)
	_player.set_spawn_transform($Spawn.global_transform)
	_input.activate()
	_ready_for_input = true
	_update_summary()


func _install_action(action: StringName, default_key: Key) -> void:
	# Leave existing mappings intact; the isolated lab does not edit project settings.
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event := InputEventKey.new()
	event.keycode = default_key
	InputMap.action_add_event(action, event)


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_for_input or not _input.is_captured():
		return
	for action: StringName in [ACTION_PICKUP, ACTION_DROP, ACTION_NEXT, ACTION_MARK, ACTION_GROUP]:
		if event.is_action_pressed(action, false, true):
			_pending = action
			get_viewport().set_input_as_handled()
			return


func _physics_process(_delta: float) -> void:
	var action := _pending
	_pending = &""
	if not _ready_for_input or not _input.is_captured() or not _player.first_person_camera.current:
		return
	var camera := _player.first_person_camera
	var origin := camera.global_position
	var direction := -camera.global_basis.z
	if action == ACTION_NEXT:
		_select_next()
	elif action == ACTION_DROP:
		_drop(origin, direction)
	elif action == ACTION_PICKUP:
		_pickup(origin, direction)
	elif action == ACTION_MARK:
		_toggle_mark()
	elif action == ACTION_GROUP:
		_drop_marked(origin, direction)
	var id := _aimed_drop(origin, direction)
	var snapshot := _drops.snapshot(id)
	_prompt.text = _pickup_prompt(snapshot)


func _select_next() -> void:
	for offset in range(1, _bag.capacity() + 1):
		var index := (_selected_slot + offset) % _bag.capacity()
		if not _bag.slot(index).is_empty():
			_selected_slot = index
			break
	_update_summary()


func _ray(origin: Vector3, destination: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, destination, 1, [_player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)


func _placement(origin: Vector3, direction: Vector3, size: Vector3 = DROP_SIZE) -> Dictionary:
	var hit := _ray(origin, origin + direction * REACH_METERS)
	if hit.is_empty() or hit.get("collider") != $Floor:
		return {}
	var normal: Vector3 = hit["normal"]
	if normal.y < 0.95:
		return {}
	var surface: Vector3 = hit["position"]
	var center := surface + Vector3.UP * (size.y * 0.5 + SURFACE_CLEARANCE)
	if origin.distance_to(center) > REACH_METERS or not _ray(origin, center).is_empty():
		return {}
	var shape := BoxShape3D.new()
	shape.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = 1
	query.margin = 0.005
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return {}
	return {"position": center}


func _drop(origin: Vector3, direction: Vector3) -> void:
	var stack := _bag.slot(_selected_slot)
	if stack.is_empty():
		_status.text = "Aucun objet sélectionné."
		return
	var placement := _placement(origin, direction)
	if placement.is_empty():
		_status.text = "Dépôt refusé : viser un sol libre à moins de 2,5 m."
		return
	var id := _drops.drop_stack(_bag, stack["instance_id"], placement["position"])
	if id == 0:
		_status.text = "Dépôt refusé par l'inventaire."
		return
	_spawn_body(id, placement["position"], _stack_label(stack))
	_marked.erase(int(stack["instance_id"]))
	_quickbar.reconcile()
	_status.text = "Déposé : " + _stack_label(stack)
	_select_next()


func _toggle_mark() -> void:
	var stack := _bag.slot(_selected_slot)
	if stack.is_empty():
		return
	var identity: int = stack["instance_id"]
	if _marked.has(identity):
		_marked.erase(identity)
	else:
		_marked.append(identity)
	_update_summary()


func _drop_marked(origin: Vector3, direction: Vector3) -> void:
	if _marked.size() < 2:
		_status.text = "Sélectionner au moins deux piles avec l'action de marquage."
		return
	var placement := _placement(origin, direction, GROUP_SIZE)
	if placement.is_empty():
		_status.text = "Dépôt groupé refusé : emplacement non libre."
		return
	var count := _marked.size()
	var id := _drops.drop_group(_bag, _marked, placement["position"])
	if id == 0:
		_status.text = "Dépôt groupé refusé : aucun objet déplacé."
		return
	_marked.clear()
	_spawn_body(id, placement["position"], "Sac de butin • %d piles" % count, GROUP_SIZE, true)
	_quickbar.reconcile()
	_status.text = "Sac de butin déposé : %d piles." % count
	_select_next()


func _pickup_prompt(snapshot: Dictionary) -> String:
	if snapshot.is_empty():
		return ""
	if not snapshot.get("is_group", false):
		return "Ramasser : " + _stack_label(snapshot["stack"])
	var lines: PackedStringArray = []
	var stacks: Array = snapshot["stacks"]
	for index in range(mini(stacks.size(), 4)):
		lines.append(_stack_label(stacks[index]))
	if stacks.size() > 4:
		lines.append("+ %d autres piles" % (stacks.size() - 4))
	return "Sac de butin • Tout ramasser\n" + "\n".join(lines)


func _spawn_body(id: int, center: Vector3, display_name: String,
		size: Vector3 = DROP_SIZE, is_group: bool = false) -> void:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.set_meta("world_drop_id", id)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("b18b52") if is_group else Color("57a99b")
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var label := Label3D.new()
	label.text = display_name
	label.position.y = size.y
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.004
	body.add_child(label)
	$Drops.add_child(body)
	body.global_position = center
	_bodies[id] = body


func _aimed_drop(origin: Vector3, direction: Vector3) -> int:
	var hit := _ray(origin, origin + direction * REACH_METERS)
	var body := hit.get("collider") as StaticBody3D
	if body == null or not body.has_meta("world_drop_id"):
		return 0
	var id: int = body.get_meta("world_drop_id")
	return id if _bodies.get(id) == body else 0


func _pickup(origin: Vector3, direction: Vector3) -> void:
	var id := _aimed_drop(origin, direction)
	var snapshot := _drops.snapshot(id)
	if snapshot.is_empty():
		_status.text = "Aucun objet accessible."
		return
	var is_group: bool = snapshot.get("is_group", false)
	var accepted := _drops.pickup_group(_bag, id) if is_group else _drops.pickup_stack(_bag, id)
	if not accepted:
		_status.text = "Ramassage refusé : manque de place ou poids excessif. Contenu inchangé."
		return
	var body: StaticBody3D = _bodies[id]
	_bodies.erase(id)
	body.collision_layer = 0
	body.queue_free()
	_quickbar.reconcile()
	_status.text = "Sac de butin récupéré : %d piles." % snapshot["stacks"].size() if is_group else "Récupéré : " + _stack_label(snapshot["stack"])
	if _bag.slot(_selected_slot).is_empty():
		_select_next()
	else:
		_update_summary()


func _stack_label(stack: Dictionary) -> String:
	var definition := _catalog.definition(stack["item_id"])
	return "%s ×%d" % [definition.get("display_name", stack["item_id"]), stack["quantity"]]


func _update_summary() -> void:
	var stack := _bag.slot(_selected_slot)
	var selected := "—" if stack.is_empty() else _stack_label(stack)
	var mark := " ✓" if _marked.has(int(stack.get("instance_id", 0))) else ""
	_summary.text = "Sac : %.2f / %.2f kg | Au sol : %d | Sélection : %s%s | Marquées : %d" % [
		_bag.weight_grams() / 1000.0, _bag.max_weight_grams() / 1000.0, _drops.count(),
		selected, mark, _marked.size()]
