class_name WorldItemField
extends Node3D

# World-side view and request surface for ground items. The authoritative state
# lives in InventoryWorldDrops; this node only validates placement, displays
# provisional shapes and exposes pickup/drop requests. A future server runs the
# same InventoryWorldDrops calls behind a request ID and replicates the result,
# then this node becomes a pure view.

const PhysicalResource = preload("res://systems/inventory/physical_resource_body.gd")

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Drops = preload("res://systems/inventory/inventory_world_drops.gd")

const REACH_METERS: float = 2.5
const DROP_SIZE := Vector3(0.30, 0.30, 0.30)
const SURFACE_CONTACT_EPSILON: float = 0.002
const AIM_ASSIST_ANGLE_DEGREES: float = 6.0
const AIM_ASSIST_DISTANCE_SLACK: float = 0.15
const AIM_LINE_TARGET_GRACE: float = 0.20
const CAMERA_REACH_MARGIN: float = 0.30
const FLOOR_MIN_NORMAL: float = 0.95
# Successive drops have to find room next to each other instead of refusing.
const DROP_SEARCH_STEP: float = 0.35
const DROP_SEARCH_RADIUS: float = 1.05
const HIGHLIGHT_COLOR := Color("8fe3d6")
const HIGHLIGHT_ENERGY: float = 0.45
const TOAST_SECONDS: float = 1.2
const PROMPT_OFFSET: float = 118.0
## Small pickable resources live on their own collision layer (see
## physical_resource_body.gd): aiming and placement must see them, the character
## controller must not be blocked by them.
const WORLD_LAYER := 1
const RESOURCE_LAYER := 4
const INTERACTION_MASK := WORLD_LAYER | ConstructionLayers.CONSTRUCTIONS
const PICKUP_MASK := INTERACTION_MASK | RESOURCE_LAYER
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
var _bodies: Dictionary[int, PhysicsBody3D] = {}
var _materials: Dictionary[int, StandardMaterial3D] = {}
var _highlighted: int = 0
var _controls: LocalFpsInput
var _camera: Camera3D
var _player: Node3D
var _exclude := RID()
var _origin := Vector3.ZERO
var _prompt: Label
var _active := true
var _seed_demo := true
var _toast := ""
var _toast_remaining := 0.0


var _resource_sizes: Dictionary[String, Vector3] = {}


func setup(controls: LocalFpsInput, camera: Camera3D, exclude: RID, origin: Vector3,
		catalog: Catalog = null, player: Node3D = null, seed_demo: bool = true) -> void:
	_controls = controls
	_camera = camera
	_exclude = exclude
	_origin = origin
	_player = player
	_seed_demo = seed_demo
	if catalog != null:
		# Shared with the inventory so container transfers see one catalog owner.
		_catalog = catalog
		_catalog_injected = true


# The aim follows the camera the player actually looks through: the first person
# camera stops being current while the character view is active, which used to
# freeze the prompt and aim the pickup at the wrong place. A camera outside the
# player, such as the lab overview, is never used, so a scene that has not
# switched yet keeps aiming through the first person camera.
func _aim_camera() -> Camera3D:
	if not is_inside_tree():
		return _camera
	var active := get_viewport().get_camera_3d()
	if active != null and (active == _camera or _under_player(active)):
		return active
	return _camera


func _under_player(camera: Camera3D) -> bool:
	var node: Node = camera
	while node != null:
		if node == _player:
			return true
		node = node.get_parent()
	return false


# The aim ray leaves the camera that draws the reticle. In third person that is
# the displaced shoulder camera; projecting the body onto the aim line first
# started the ray past near targets and missed items at the player's feet.
func _aim_origin(camera: Camera3D) -> Vector3:
	return camera.global_position


func _actor_eye(camera: Camera3D) -> Vector3:
	if _camera != null:
		return _camera.global_position
	return camera.global_position


func _camera_ray_distance(camera: Camera3D, reach: float) -> float:
	return camera.global_position.distance_to(_actor_eye(camera)) + reach + CAMERA_REACH_MARGIN


func _ready() -> void:
	if not _catalog_injected and _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		push_error("World item catalog failed to load")
		return
	_drops = Drops.new(_catalog)
	_build_prompt()
	if _seed_demo:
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
	var snapshot := _drops.snapshot(drop_id) if _drops != null else {}
	if not snapshot.is_empty() and _bodies.has(drop_id):
		# A physical drop rolls: the view reports where the body is, while the
		# registry keeps the stack contents.
		snapshot["position"] = (_bodies[drop_id] as Node3D).global_position
	return snapshot


# Reuses the active crosshair, plus line of sight and reach from the actor's eye.
func tool_hit(reach: float, trace: Variant = null) -> Dictionary:
	var camera := _aim_camera()
	if camera == null or _camera == null:
		if trace != null:
			trace["result"] = "missing aim camera or actor eye"
		return {}
	var origin := _aim_origin(camera)
	var forward := -camera.global_basis.z
	var end := origin + forward * _camera_ray_distance(camera, reach)
	var hit := _ray(origin, end, INTERACTION_MASK)
	if trace != null:
		trace.merge({"from": origin, "to": end, "raw_collider": hit.get("collider")}, true)
	if hit.is_empty():
		if trace != null:
			trace["result"] = "ray missed"
		return {}
	var point: Vector3 = hit["position"]
	var eye := _actor_eye(camera)
	var distance := eye.distance_to(point)
	if trace != null:
		trace.merge({"point": point, "eye": eye, "distance": distance}, true)
	if distance > reach:
		if trace != null:
			trace["result"] = "contact beyond reach from actor eye"
		return {}
	var sight := _ray(eye, point.lerp(eye, -0.02), INTERACTION_MASK)
	if sight.get("collider") != hit["collider"]:
		if trace != null:
			trace["result"] = "actor eye has no clear line to collider"
			trace["eye_collider"] = sight.get("collider")
		return {}
	if trace != null:
		trace["result"] = "reachable"
	hit["distance"] = distance
	return hit


# Read-only snapshot of the current sight line. Systems that need the raw aim
# (the trunk felling probe catches a near miss) get the same origin, eye and
# forward that tool_hit() resolves, so both paths stay consistent.
func aim_sight() -> Dictionary:
	var camera := _aim_camera()
	if camera == null or _camera == null:
		return {}
	return {
		"origin": _aim_origin(camera),
		"forward": -camera.global_basis.z,
		"eye": _actor_eye(camera),
	}


func ground_point_visible(origin: Vector3, point: Vector3) -> bool:
	return _ray(origin, point, PICKUP_MASK).is_empty()


func aimed_drop_id() -> int:
	var camera := _aim_camera()
	if camera == null:
		return 0
	var origin := _aim_origin(camera)
	var forward := -camera.global_basis.z
	var eye := _actor_eye(camera)
	var max_distance := _camera_ray_distance(camera, REACH_METERS)
	var hit := _ray(origin, origin + forward * max_distance)
	if not hit.is_empty():
		var id := _owned_drop_id(hit.get("collider"))
		if id != 0 and eye.distance_to(hit["position"]) <= REACH_METERS:
			return id
	var limit := max_distance if hit.is_empty() else origin.distance_to(hit["position"])
	return _assisted_drop_id(origin, forward, eye, limit)


func _owned_drop_id(collider: Object) -> int:
	# Physics queries also return CSG shapes and other stray nodes. Passing those
	# objects to the typed dictionary values array raises an error.
	if not collider is PhysicsBody3D or not collider.has_meta("world_drop_id"):
		return 0
	var id: Variant = collider.get_meta("world_drop_id")
	if id is int and _bodies.get(id) == collider:
		return id
	return 0


# Small objects are hard to hit with a single ray. The assist only accepts a body
# inside a narrow cone, no farther than the first solid hit, with a clear line of
# sight from both the reticle camera and the character's eye: reach and obstacle
# checks are never bypassed.
func _assisted_drop_id(origin: Vector3, forward: Vector3, eye: Vector3,
		limit: float) -> int:
	var max_angle := deg_to_rad(AIM_ASSIST_ANGLE_DEGREES)
	var best := 0
	var best_distance := INF
	for id: int in _bodies.keys():
		var body: PhysicsBody3D = _bodies[id]
		var to_body := body.global_position - origin
		var distance := to_body.length()
		if distance <= 0.0:
			continue
		if eye.distance_to(body.global_position) > REACH_METERS:
			continue
		if distance > limit + AIM_ASSIST_DISTANCE_SLACK:
			continue
		if forward.angle_to(to_body / distance) > max_angle:
			continue
		if not _line_clear(origin, body.global_position, body):
			continue
		if not _line_clear(eye, body.global_position, body):
			continue
		if distance < best_distance:
			best = id
			best_distance = distance
	return best


func _line_clear(origin: Vector3, target: Vector3, body: PhysicsBody3D) -> bool:
	var excluded: Array[RID] = [_exclude, body.get_rid()]
	var query := PhysicsRayQueryParameters3D.create(origin, target, PICKUP_MASK, excluded)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	# A small resource rests on the ground: the sight line may graze the floor
	# at the target itself, but any earlier collider is a real obstacle.
	var hit_position: Vector3 = hit["position"]
	return origin.distance_to(hit_position) >= origin.distance_to(target) - AIM_LINE_TARGET_GRACE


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
	if not _drops.pickup_stack(bag, drop_id):
		_toast_message("REFUSÉ — poids ou place")
		return false
	_despawn(drop_id, true)
	_toast_message("＋  " + _stack_label(stack))
	return true


func drop_aimed(bag: Bag, instance_id: int) -> int:
	if bag == null or bag.find_instance(instance_id) < 0:
		return -1
	var placement := aimed_placement(_drop_size(bag.slot(bag.find_instance(instance_id))["item_id"]))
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
	return not aimed_placement(_drop_size(bag.slot(bag.find_instance(instance_id))["item_id"])).is_empty()


# Returns the world position a drop would use, or {} when no placement is valid.
# A level look falls back to the floor slightly ahead instead of the horizon.
func aimed_placement(size: Vector3 = DROP_SIZE) -> Dictionary:
	var camera := _aim_camera()
	if camera == null:
		return {}
	var origin := _aim_origin(camera)
	var eye := _actor_eye(camera)
	var direction := -camera.global_basis.z
	var placement := _placement(origin, eye, direction, size)
	if placement.is_empty():
		placement = _placement(origin, eye, (direction - Vector3.UP).normalized(), size)
	return placement


# @pre The caller resolved a safe world position (authority in multiplayer).
# A caller that already simulates the object passes its body: an extracted
# fragment stays physical and sleeps on its own instead of becoming static.
func request_drop(bag: Bag, instance_id: int, position: Vector3,
		body: PhysicsBody3D = null) -> int:
	if _drops == null or bag == null or not position.is_finite():
		return 0
	var stack := bag.slot(bag.find_instance(instance_id))
	if stack.is_empty():
		return 0
	var drop_id := _drops.drop_stack(bag, instance_id, position)
	if drop_id <= 0:
		return 0
	if body != null:
		_adopt_body(drop_id, body)
	else:
		_spawn_body(drop_id, position)
	return drop_id


# Adopts an already simulated body as the world object: one object only, no
# conversion, its physics keeps rolling and sleeping with the others.
func _adopt_body(drop_id: int, body: PhysicsBody3D) -> void:
	body.set_meta("world_drop_id", drop_id)
	# Layers stay as the launcher set them: a small resource keeps colliding
	# with the world and its peers, never with the character controller.
	var glow := _glow_material()
	var stack: Array[Node] = [body]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			(current as MeshInstance3D).material_overlay = glow
		for child in current.get_children():
			stack.append(child)
	if body.get_parent() != self:
		body.reparent(self, true)
	_bodies[drop_id] = body
	_materials[drop_id] = glow


func _process(delta: float) -> void:
	if _prompt == null:
		return
	if _toast_remaining > 0.0:
		_toast_remaining -= delta
	if not _active or _controls == null or not _controls.is_captured() \
			or _aim_camera() == null:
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


func _placement(origin: Vector3, eye: Vector3, direction: Vector3,
		size: Vector3 = DROP_SIZE) -> Dictionary:
	var max_distance := origin.distance_to(eye) + REACH_METERS + CAMERA_REACH_MARGIN
	var hit := _ray(origin, origin + direction.normalized() * max_distance)
	if hit.is_empty():
		return {}
	var collider: Object = hit.get("collider")
	# A dropped item has vertical sides: its face is not a floor, but the ground
	# under it is, so the search below must run instead of refusing outright.
	var on_drop := _owned_drop_id(collider) != 0
	if not on_drop and float(hit["normal"].y) < FLOOR_MIN_NORMAL:
		return {}
	# Aiming at the actor or a fixture is refused outright: the neighbour search
	# below only makes room for other dropped items, it never sidesteps a solid.
	if not on_drop:
		var blocker := _overlap_at(_center_at(hit["position"], size), size)
		if blocker != null and _owned_drop_id(blocker) == 0:
			return {}
	# The aimed point first, then neighbouring spots: successive drops at the
	# same place have to find room instead of refusing each other.
	for candidate in _candidates(hit["position"]):
		var placement := _free_spot(eye, candidate, size)
		if not placement.is_empty():
			return placement
	return {}


func _center_at(surface: Vector3, size: Vector3 = DROP_SIZE) -> Vector3:
	return Vector3(surface.x, surface.y + size.y * 0.5 + SURFACE_CONTACT_EPSILON,
		surface.z)


func _overlap_at(center: Vector3, size: Vector3 = DROP_SIZE) -> Object:
	var shape := BoxShape3D.new()
	shape.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = PICKUP_MASK
	query.margin = 0.0
	var hits: Array = get_world_3d().direct_space_state.intersect_shape(query, 4)
	if hits.is_empty():
		return null
	return hits[0].get("collider")


func _candidates(base: Vector3) -> Array[Vector3]:
	var points: Array[Vector3] = [base]
	var ring := DROP_SEARCH_STEP
	while ring <= DROP_SEARCH_RADIUS + 0.001:
		for index in range(8):
			var angle := TAU * index / 8.0
			points.append(base + Vector3(cos(angle) * ring, 0.0, sin(angle) * ring))
		ring += DROP_SEARCH_STEP
	return points


# A spot is valid when it sits on a walkable surface, stays inside the reach,
# keeps a clear line from the eye and touches no other body.
func _free_spot(origin: Vector3, point: Vector3, size: Vector3 = DROP_SIZE) -> Dictionary:
	var probe := _ray(point + Vector3.UP * 0.5, point + Vector3.DOWN * 1.5)
	if probe.is_empty():
		return {}
	if float(probe["normal"].y) < FLOOR_MIN_NORMAL:
		return {}
	var collider: Object = probe.get("collider")
	if _owned_drop_id(collider) != 0:
		return {}
	var center := _center_at(probe["position"], size)
	if origin.distance_to(center) > REACH_METERS:
		return {}
	if not _ray(origin, center).is_empty():
		return {}
	if _overlaps_drop(center, size) or _overlap_at(center, size) != null:
		return {}
	return {"position": center}


# Broad phase for registered drops, including rolled resource bodies.
func _overlaps_drop(center: Vector3, size: Vector3 = DROP_SIZE) -> bool:
	var candidate := AABB(center - size * 0.5, size)
	for body: PhysicsBody3D in _bodies.values():
		var extent := AABB(-DROP_SIZE * 0.5, DROP_SIZE)
		if body is PhysicalResource:
			extent = body.bounds
		if candidate.intersects(body.global_transform * extent):
			return true
	return false


func _drop_size(item_id: String) -> Vector3:
	if not PhysicalResource.supports(item_id):
		return DROP_SIZE
	if not _resource_sizes.has(item_id):
		var sample := PhysicalResource.new()
		sample.configure(item_id)
		_resource_sizes[item_id] = sample.bounds.size
		sample.free()
	return _resource_sizes[item_id]


func _ray(origin: Vector3, destination: Vector3, mask: int = PICKUP_MASK) -> Dictionary:
	var excluded: Array[RID] = [_exclude]
	var query := PhysicsRayQueryParameters3D.create(origin, destination, mask, excluded)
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
		var size := _drop_size(entry["item_id"])
		var position: Vector3 = _origin + entry["offset"] + Vector3.UP * (size.y * 0.5)
		# The floor is not always at y=0: probe it, or the seed floats.
		var probe := _ray(Vector3(position.x, _origin.y + 2.0, position.z),
			Vector3(position.x, _origin.y - 4.0, position.z))
		if not probe.is_empty():
			position.y = float(probe["position"].y) + size.y * 0.5 + SURFACE_CONTACT_EPSILON
		var drop_id := _drops.drop_stack(seed_bag, entry["instance_id"], position)
		if drop_id > 0:
			_spawn_body(drop_id, position)


func _spawn_body(drop_id: int, center: Vector3) -> void:
	var item_id := _item_id_of(drop_id)
	var snapshot := _drops.snapshot(drop_id)
	var quantity := int((snapshot.get("stack", {}) as Dictionary).get("quantity", 1))
	if PhysicalResource.supports(item_id):
		var resource := PhysicalResource.new()
		resource.configure(item_id)
		resource.position = center
		resource.set_physics_process(false)
		add_child(resource)
		_adopt_body(drop_id, resource)
		return
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("world_drop_id", drop_id)
	# A single box stays the collision: simple, the same volume the placement
	# probe checks, and unchanged for every item.
	var shape := BoxShape3D.new()
	shape.size = DROP_SIZE
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var visual := _build_visual(item_id, quantity)
	visual.name = "Visual"
	body.add_child(visual)
	add_child(body)
	body.global_position = center
	_settle(visual, center)
	_bodies[drop_id] = body
	_materials[drop_id] = visual.get_meta("glow") as StandardMaterial3D


func _item_id_of(drop_id: int) -> String:
	var snapshot := _drops.snapshot(drop_id)
	if snapshot.is_empty():
		return ""
	var stack: Dictionary = snapshot.get("stack", {})
	return str(stack.get("item_id", ""))


# Original model when the catalogue item has one, provisional box otherwise.
func _build_visual(item_id: String, quantity: int) -> Node3D:
	var scene := ItemModels.stack_scene_for(item_id, quantity)
	if scene == null:
		return _box_visual()
	var model := scene.instantiate() as Node3D
	if model == null:
		return _box_visual()
	var glow := _glow_material()
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			(current as MeshInstance3D).material_overlay = glow
		for child in current.get_children():
			stack.append(child)
	var holder := Node3D.new()
	holder.set_meta("glow", glow)
	holder.add_child(model)
	return holder


func _box_visual() -> Node3D:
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
	visual.mesh = mesh
	visual.set_meta("glow", material)
	return visual


# Additive and unshaded: at zero energy the overlay adds nothing, so the
# highlight stays a uniform update instead of a shader swap.
func _glow_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	material.emission_enabled = true
	material.emission = HIGHLIGHT_COLOR
	material.emission_energy_multiplier = 0.0
	return material


# Fits the model inside the pickup volume and rests it on the floor, whatever
# its authored scale and pivot.
func _settle(visual: Node3D, center: Vector3) -> void:
	if visual.get_child_count() == 0:
		return
	var model := visual.get_child(0) as Node3D
	if model == null:
		return
	var bounds := _global_bounds(model)
	var largest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if largest <= 0.0:
		return
	model.scale = Vector3.ONE * minf(1.0, DROP_SIZE.x / largest)
	bounds = _global_bounds(model)
	model.global_position += Vector3(
		center.x - bounds.get_center().x,
		(center.y - DROP_SIZE.y * 0.5) - bounds.position.y,
		center.z - bounds.get_center().z)


func _global_bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			var local := (current as MeshInstance3D).get_aabb()
			var global := (current as MeshInstance3D).get_global_transform() * local
			if first:
				box = global
				first = false
			else:
				box = box.merge(global)
		for child in current.get_children():
			stack.append(child)
	return box


func _despawn(drop_id: int, animate: bool = false) -> void:
	var body: PhysicsBody3D = _bodies.get(drop_id)
	if body == null:
		return
	_bodies.erase(drop_id)
	_materials.erase(drop_id)
	if _highlighted == drop_id:
		_highlighted = 0
	var center: Vector3 = body.global_position
	body.collision_layer = 0
	var visual := body.get_node_or_null("Visual") as Node3D
	if not animate or visual == null:
		body.queue_free()
	else:
		var tween := create_tween()
		tween.tween_property(visual, "scale", Vector3.ONE * 1.35, 0.07)
		tween.tween_property(visual, "scale", Vector3.ZERO, 0.13)
		tween.tween_callback(body.queue_free)
	_wake_neighbours(center)


# Taking an object away removes the support of those resting on it: a sleeping
# body must fall again instead of hanging in the air.
func _wake_neighbours(center: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = DROP_SIZE * 3.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = PICKUP_MASK
	query.collide_with_bodies = true
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 8):
		var collider: Object = hit.get("collider")
		if _owned_drop_id(collider) == 0 or not collider is RigidBody3D:
			continue
		(collider as RigidBody3D).sleeping = false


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
