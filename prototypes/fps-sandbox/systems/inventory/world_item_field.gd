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
const SURFACE_CONTACT_EPSILON: float = 0.002
const AIM_ASSIST_ANGLE_DEGREES: float = 6.0
const AIM_ASSIST_DISTANCE_SLACK: float = 0.15
const HIGHLIGHT_COLOR := Color("8fe3d6")
const HIGHLIGHT_ENERGY: float = 0.45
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
var _materials: Dictionary[int, StandardMaterial3D] = {}
var _highlighted: int = 0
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
	var forward := -_camera.global_basis.z
	var hit := _ray(origin, origin + forward * REACH_METERS)
	if not hit.is_empty():
		var body := hit.get("collider") as StaticBody3D
		if body != null and body.has_meta("world_drop_id"):
			var id: int = body.get_meta("world_drop_id")
			if _bodies.get(id) == body:
				return id
	var limit := REACH_METERS if hit.is_empty() else origin.distance_to(hit["position"])
	return _assisted_drop_id(origin, forward, limit)


# Small objects are hard to hit with a single ray. The assist only accepts a body
# inside a narrow cone, no farther than the first solid hit, with a clear line of
# sight: reach and obstacle checks are never bypassed.
func _assisted_drop_id(origin: Vector3, forward: Vector3, limit: float) -> int:
	var max_angle := deg_to_rad(AIM_ASSIST_ANGLE_DEGREES)
	var best := 0
	var best_distance := INF
	for id: int in _bodies.keys():
		var body: StaticBody3D = _bodies[id]
		var to_body := body.global_position - origin
		var distance := to_body.length()
		if distance <= 0.0 or distance > REACH_METERS:
			continue
		if distance > limit + AIM_ASSIST_DISTANCE_SLACK:
			continue
		if forward.angle_to(to_body / distance) > max_angle:
			continue
		if not _line_clear(origin, body.global_position, body):
			continue
		if distance < best_distance:
			best = id
			best_distance = distance
	return best


func _line_clear(origin: Vector3, target: Vector3, body: StaticBody3D) -> bool:
	var excluded: Array[RID] = [_exclude, body.get_rid()]
	var query := PhysicsRayQueryParameters3D.create(origin, target, 1, excluded)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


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
	_despawn(drop_id, true)
	_toast_message("＋  " + _stack_label(stack))
	return true


func drop_aimed(bag: Bag, instance_id: int) -> int:
	var placement := aimed_placement()
	if placement.is_empty():
		_toast_message("REFUSÉ — viser un sol libre")
		return -1
	var drop_id := request_drop(bag, instance_id, placement["position"])
	if drop_id > 0:
		_toast_message("DÉPOSÉ")
	return drop_id


# Overlay preview: same reach, surface and overlap rules as the real drop.
func can_drop_aimed(bag: Bag, instance_id: int) -> bool:
	if bag == null or bag.find_instance(instance_id) < 0:
		return false
	return not aimed_placement().is_empty()


# Returns the world position a drop would use, or {} when no placement is valid.
# A level look falls back to the floor slightly ahead instead of the horizon.
func aimed_placement() -> Dictionary:
	if _camera == null:
		return {}
	var origin := _camera.global_position
	var direction := -_camera.global_basis.z
	var placement := _placement(origin, direction)
	if placement.is_empty():
		placement = _placement(origin, (direction - Vector3.UP).normalized())
	return placement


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
	_spawn_body(drop_id, position)
	return drop_id


func _process(delta: float) -> void:
	if _prompt == null:
		return
	if _toast_remaining > 0.0:
		_toast_remaining -= delta
	if not _active or _controls == null or not _controls.is_captured() \
			or _camera == null or not _camera.current:
		_set_highlight(0)
		_prompt.visible = false
		return
	if _toast_remaining > 0.0:
		_prompt.text = _toast
		_prompt.visible = true
		return
	var id := update_aim()
	if id == 0:
		_prompt.visible = false
		return
	var snapshot := _drops.snapshot(id)
	# Name, quantity and key only: no verb, no permanent world label.
	_prompt.text = InputBindings.format_prompt("{interact}  " + _stack_label(snapshot["stack"]))
	_prompt.visible = true


# Keeps the target highlight in sync. Exposed so tests can resolve an aim
# without waiting for a frame.
func update_aim() -> int:
	var id := aimed_drop_id()
	_set_highlight(id)
	return id


func _set_highlight(id: int) -> void:
	if id == _highlighted:
		return
	if _highlighted != 0:
		_apply_highlight(_highlighted, false)
	_highlighted = id
	if id != 0:
		_apply_highlight(id, true)


func _apply_highlight(id: int, enabled: bool) -> void:
	var material: StandardMaterial3D = _materials.get(id)
	if material != null:
		material.emission_energy_multiplier = HIGHLIGHT_ENERGY if enabled else 0.0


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
	var center := Vector3(hit["position"].x,
		hit["position"].y + DROP_SIZE.y * 0.5 + SURFACE_CONTACT_EPSILON, hit["position"].z)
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
	query.margin = 0.0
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
		var position: Vector3 = _origin + entry["offset"] + Vector3.UP * (DROP_SIZE.y * 0.5)
		var drop_id := _drops.drop_stack(seed_bag, entry["instance_id"], position)
		if drop_id > 0:
			_spawn_body(drop_id, position)


func _spawn_body(drop_id: int, center: Vector3) -> void:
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
	# Always-on emission with zero energy: highlighting is a uniform update, not
	# a shader swap, so the target can change every frame without recompiling.
	material.emission_enabled = true
	material.emission = HIGHLIGHT_COLOR
	material.emission_energy_multiplier = 0.0
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.name = "Visual"
	visual.mesh = mesh
	body.add_child(visual)
	add_child(body)
	body.global_position = center
	_bodies[drop_id] = body
	_materials[drop_id] = material


func _despawn(drop_id: int, animate: bool = false) -> void:
	var body: StaticBody3D = _bodies.get(drop_id)
	if body == null:
		return
	_bodies.erase(drop_id)
	_materials.erase(drop_id)
	if _highlighted == drop_id:
		_highlighted = 0
	body.collision_layer = 0
	var visual := body.get_node_or_null("Visual") as MeshInstance3D
	if not animate or visual == null:
		body.queue_free()
		return
	var tween := create_tween()
	tween.tween_property(visual, "scale", Vector3.ONE * 1.35, 0.07)
	tween.tween_property(visual, "scale", Vector3.ZERO, 0.13)
	tween.tween_callback(body.queue_free)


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
