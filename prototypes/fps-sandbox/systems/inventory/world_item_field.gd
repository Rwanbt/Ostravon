class_name WorldItemField
extends Node3D

# World-side view and request surface for ground items. The authoritative state
# lives in InventoryWorldDrops; this node only validates placement, displays
# provisional shapes and exposes pickup/drop requests. A future server runs the
# same InventoryWorldDrops calls behind a request ID and replicates the result,
# then this node becomes a pure view.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Drops = preload("res://systems/inventory/inventory_world_drops.gd")

const REACH_METERS: float = 2.5
const DROP_SIZE := Vector3(0.30, 0.30, 0.30)
const SURFACE_CLEARANCE: float = 0.025
const TOAST_SECONDS: float = 1.2
const PROMPT_OFFSET: float = 118.0
const DEMO_LAYOUT: Array[Dictionary] = [
	{"item_id": "lab_bandage", "quantity": 5, "instance_id": 1001,
		"offset": Vector3(0.9, 0.0, -1.7)},
	{"item_id": "lab_ammo", "quantity": 24, "instance_id": 1002,
		"offset": Vector3(-0.9, 0.0, -2.0)},
	{"item_id": "lab_wood", "quantity": 4, "instance_id": 1003,
		"offset": Vector3(1.9, 0.0, -2.6)},
]

enum PickupResult { NONE, ACCEPTED, REFUSED }

var _catalog := Catalog.new()
var _catalog_injected := false
var _drops: Drops
var _bodies: Dictionary[int, StaticBody3D] = {}
var _controls: LocalFpsInput
var _camera: Camera3D
var _exclude := RID()
var _origin := Vector3.ZERO
var _prompt: Label
var _active := true
var _toast := ""
var _toast_remaining := 0.0


func setup(controls: LocalFpsInput, camera: Camera3D, exclude: RID, origin: Vector3,
		catalog: Catalog = null) -> void:
	_controls = controls
	_camera = camera
	_exclude = exclude
	_origin = origin
	if catalog != null:
		# Shared with the inventory so container transfers see one catalog owner.
		_catalog = catalog
		_catalog_injected = true


func _ready() -> void:
	if not _catalog_injected and _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		push_error("World item catalog failed to load")
		return
	_drops = Drops.new(_catalog)
	_build_prompt()
	_seed_demo_items()


func set_active(active: bool) -> void:
	_active = active
	if _prompt != null and not active:
		_prompt.visible = false


func drop_count() -> int:
	return _drops.count() if _drops != null else 0


func drop_ids() -> Array[int]:
	return _drops.drop_ids() if _drops != null else []


func drop_snapshot(drop_id: int) -> Dictionary:
	return _drops.snapshot(drop_id) if _drops != null else {}


func aimed_drop_id() -> int:
	if _camera == null:
		return 0
	var origin := _camera.global_position
	var hit := _ray(origin, origin - _camera.global_basis.z * REACH_METERS)
	var body := hit.get("collider") as StaticBody3D
	if body == null or not body.has_meta("world_drop_id"):
		return 0
	var id: int = body.get_meta("world_drop_id")
	return id if _bodies.get(id) == body else 0


func pickup_aimed(bag: Bag) -> PickupResult:
	var id := aimed_drop_id()
	if id == 0:
		return PickupResult.NONE
	return PickupResult.ACCEPTED if request_pickup(bag, id) else PickupResult.REFUSED


# @pre The caller owns the bag and already checked actor permissions.
func request_pickup(bag: Bag, drop_id: int) -> bool:
	if _drops == null or bag == null:
		return false
	var snapshot := _drops.snapshot(drop_id)
	if snapshot.is_empty() or snapshot.get("is_group", false):
		return false
	var stack: Dictionary = snapshot["stack"]
	var destination := _best_destination(bag, stack)
	if destination < 0:
		_toast_message("REFUSÉ — sac plein")
		return false
	if not _drops.pickup_stack(bag, drop_id, destination):
		_toast_message("REFUSÉ — poids ou place")
		return false
	_despawn(drop_id)
	_toast_message("RAMASSÉ — " + _stack_label(stack))
	return true


func drop_aimed(bag: Bag, instance_id: int) -> int:
	if _camera == null:
		return -1
	var origin := _camera.global_position
	var direction := -_camera.global_basis.z
	var placement := _placement(origin, direction)
	if placement.is_empty():
		# A level look would aim at the horizon; drop slightly ahead instead.
		placement = _placement(origin, (direction - Vector3.UP).normalized())
	if placement.is_empty():
		_toast_message("REFUSÉ — viser un sol libre")
		return -1
	var drop_id := request_drop(bag, instance_id, placement["position"])
	if drop_id > 0:
		_toast_message("DÉPOSÉ")
	return drop_id


# @pre The caller resolved a safe world position (authority in multiplayer).
func request_drop(bag: Bag, instance_id: int, position: Vector3) -> int:
	if _drops == null or bag == null or not position.is_finite():
		return 0
	var stack := bag.slot(bag.find_instance(instance_id))
	if stack.is_empty():
		return 0
	var drop_id := _drops.drop_stack(bag, instance_id, position)
	if drop_id <= 0:
		return 0
	_spawn_body(drop_id, position, _stack_label(stack))
	return drop_id


func _process(delta: float) -> void:
	if _prompt == null:
		return
	if _toast_remaining > 0.0:
		_toast_remaining -= delta
	if not _active or _controls == null or not _controls.is_captured() \
			or _camera == null or not _camera.current:
		_prompt.visible = false
		return
	if _toast_remaining > 0.0:
		_prompt.text = _toast
		_prompt.visible = true
		return
	var id := aimed_drop_id()
	if id == 0:
		_prompt.visible = false
		return
	var snapshot := _drops.snapshot(id)
	_prompt.text = InputBindings.format_prompt("{interact}  Ramasser  " + _stack_label(snapshot["stack"]))
	_prompt.visible = true


func _best_destination(bag: Bag, stack: Dictionary) -> int:
	var free := bag.first_free_slot()
	if free >= 0:
		return free
	var definition := _catalog.definition(stack["item_id"])
	var max_stack := int(definition.get("max_stack", 1))
	if max_stack <= 1:
		return -1
	for index in range(bag.capacity()):
		var existing := bag.slot(index)
		if existing.is_empty() or existing["item_id"] != stack["item_id"]:
			continue
		if int(existing["quantity"]) + int(stack["quantity"]) <= max_stack:
			return index
	return -1


func _placement(origin: Vector3, direction: Vector3) -> Dictionary:
	var hit := _ray(origin, origin + direction.normalized() * REACH_METERS)
	if hit.is_empty():
		return {}
	var normal: Vector3 = hit["normal"]
	if normal.y < 0.95:
		return {}
	var center: Vector3 = hit["position"] + Vector3.UP * (DROP_SIZE.y * 0.5 + SURFACE_CLEARANCE)
	if origin.distance_to(center) > REACH_METERS:
		return {}
	if not _ray(origin, center).is_empty():
		return {}
	var shape := BoxShape3D.new()
	shape.size = DROP_SIZE
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = 1
	query.margin = 0.005
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return {}
	return {"position": center}


func _ray(origin: Vector3, destination: Vector3) -> Dictionary:
	var excluded: Array[RID] = [_exclude]
	var query := PhysicsRayQueryParameters3D.create(origin, destination, 1, excluded)
	return get_world_3d().direct_space_state.intersect_ray(query)


func _seed_demo_items() -> void:
	var seed_bag := Bag.new()
	if seed_bag.configure(_catalog, DEMO_LAYOUT.size(), Bag.MAX_WEIGHT_GRAMS) != OK:
		return
	for index in range(DEMO_LAYOUT.size()):
		var entry: Dictionary = DEMO_LAYOUT[index]
		if seed_bag.insert(index, entry["instance_id"], entry["item_id"],
				entry["quantity"]) != Bag.Result.ACCEPTED:
			continue
		var label_text := _stack_label(seed_bag.slot(index))
		var position: Vector3 = _origin + entry["offset"] + Vector3.UP * (DROP_SIZE.y * 0.5)
		var drop_id := _drops.drop_stack(seed_bag, entry["instance_id"], position)
		if drop_id > 0:
			_spawn_body(drop_id, position, label_text)


func _spawn_body(drop_id: int, center: Vector3, label_text: String) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("world_drop_id", drop_id)
	var shape := BoxShape3D.new()
	shape.size = DROP_SIZE
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var mesh := BoxMesh.new()
	mesh.size = DROP_SIZE
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("57a99b")
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var label := Label3D.new()
	label.text = label_text
	label.position.y = DROP_SIZE.y * 0.9
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.003
	label.modulate = Color("d5e0df")
	body.add_child(label)
	add_child(body)
	body.global_position = center
	_bodies[drop_id] = body


func _despawn(drop_id: int) -> void:
	var body: StaticBody3D = _bodies.get(drop_id)
	if body == null:
		return
	_bodies.erase(drop_id)
	body.collision_layer = 0
	body.queue_free()


func _stack_label(stack: Dictionary) -> String:
	var definition := _catalog.definition(stack["item_id"])
	var name_text: String = definition.get("display_name", stack["item_id"])
	var quantity := int(stack["quantity"])
	return name_text if quantity <= 1 else "%s ×%d" % [name_text, quantity]


func _toast_message(message: String) -> void:
	_toast = message
	_toast_remaining = TOAST_SECONDS


func _build_prompt() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_prompt = Label.new()
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.add_theme_font_size_override("font_size", 15)
	_prompt.add_theme_color_override("font_color", Color("9dd7cf"))
	_prompt.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	_prompt.add_theme_constant_override("outline_size", 4)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(_prompt)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt.offset_bottom = -PROMPT_OFFSET
	_prompt.visible = false
