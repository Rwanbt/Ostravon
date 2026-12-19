class_name PhysicalTimber
extends Node3D

const TimberImpact = preload("res://systems/harvesting/timber_impact.gd")
const Deposit = preload("res://systems/harvesting/harvest_deposit.gd")
const Harvest = preload("res://systems/harvesting/harvest_transaction.gd")
const TreeContract = preload("res://systems/harvesting/tree_contract.gd")
const TimberSurface = preload("res://systems/harvesting/timber_surface.gd")
const DEFAULT_CONTRACT_ID := "ostravon-pine"

enum State { STANDING, FALLING, FALLEN, LOG_READY, EXHAUSTED }

const CHOPS_TO_FELL := 4
const MIN_STUMP_HEIGHT := 0.22
const MIN_LOG_LENGTH := 0.58
const MAX_LOG_LENGTH := 2.25
const CUT_KERF := 0.024
# Fall mass caliper: the shipped pine is the reference. Another tree scales
# with its base section and its height, so a thicker or taller trunk falls
# heavier without a second hand-tuned constant.
const FALL_MASS := 104.0
const REFERENCE_BASE_RADIUS := 0.255
const REFERENCE_HEIGHT := 7.7
const HINGE_RELEASE_ANGLE := 0.32
const HINGE_TIMEOUT := 1.15
const STOCK_ID := "lab_wood"
const REQUIRED_TOOL := "lab_axe"
const SIGHT_MASK := ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS
# The primitive axe is a distinct catalogue item, but it drives the same felling
# rules: one tool family, one timber contract.
const PRIMITIVE_TOOL := "primitive_axe"
# The demo drops use IDs 1001–1003. This single lab tree reserves 2001 by default.
# Distinct ids keep several trees independent: the bag refuses a duplicate.
const DEFAULT_STOCK_INSTANCE_ID := 2001
var stock_instance_id := DEFAULT_STOCK_INSTANCE_ID
# Per tree, read from the tree-v1 contract. They replace the values that
# used to describe the shipped pine only.
var fall_body_offset := Vector3.ZERO
## Zero means: measure the bark at the struck height on this trunk.
var aim_radius := 0.0
var trunk_top := TrunkDamageGrid.TRUNK_TOP
var fall_mass := FALL_MASS
var display_name := "Pin"
var contract: Dictionary = {}
var contract_id := DEFAULT_CONTRACT_ID
var _standing_trunk: MeshInstance3D
# Lateral miss still accepted around the trunk, in metres. Reach and line of
# sight are checked separately, so a forgiving aim never cuts through cover.
const AIM_TOLERANCE := 0.16
# Historical pine only. New contracts own their exact chop band.
const HIT_CLAMP_MARGIN := 1.2
var state: State = State.STANDING
var accepted_chops := 0
## Local cut state: cells own the presentation, the aggregate gates the fall.
var grid := TrunkDamageGrid.new()
## Horizontal direction the trunk was cut from, damage weighted.
var fall_bias := Vector3.ZERO
## Strikes accepted through the forgiving aim, for tests and diagnostics.
var tolerant_hits := 0
var mesh_update_usec := 0
var mesh_update_max_usec := 0
var mesh_update_count := 0
var _deposit := Deposit.new()
var _transaction := Harvest.new()
var _world: WorldItemField
var _standing: StaticBody3D
var _visual: Node3D
var _fallen: RigidBody3D
var _log: RigidBody3D
var _label: Label3D
var _effects: TimberImpact
var _surface: TimberSurface
var _standing_collision: CollisionShape3D
var _fallen_mesh: MeshInstance3D
var _hinge: PinJoint3D
var _hinge_age := 0.0
var _split_height := 0.0
var _actor: RID
var _quiet_for := 0.0


func setup(world: WorldItemField, catalog: ItemCatalog, actor: RID) -> Error:
	_world = world
	_actor = actor
	if contract.is_empty() and configure_tree(DEFAULT_CONTRACT_ID) != OK:
		return ERR_INVALID_DATA
	return _deposit.configure(catalog, STOCK_ID, REQUIRED_TOOL, 1)


## Resolve one tree-v1 contract. Call it before adding the tree to the scene;
## setup() falls back to the shipped pine when nothing was chosen.
func configure_tree(asset_id: String) -> Error:
	var loaded := TreeContract.load_for(asset_id)
	if loaded.is_empty():
		return ERR_INVALID_DATA
	contract = loaded
	contract_id = asset_id
	display_name = str(contract.get("display_name", asset_id))
	var geometry: Dictionary = contract.get("geometry", {})
	var zone: Dictionary = geometry.get("chop_zone", {})
	fall_body_offset = TreeContract.vector3(geometry.get("fall_body_offset_godot_m", []))
	aim_radius = float(geometry.get("aim_radius_m", 0.0))
	trunk_top = float(zone.get("top_m", TrunkDamageGrid.TRUNK_TOP))
	var height := float(geometry.get("height_m", REFERENCE_HEIGHT))
	var radius := float(geometry.get("base_radius_m", REFERENCE_BASE_RADIUS))
	# Effective mass stays a game rule; only its caliper comes from the geometry.
	fall_mass = FALL_MASS * pow(radius / REFERENCE_BASE_RADIUS, 2.0) * (height / REFERENCE_HEIGHT)
	grid = TrunkDamageGrid.new(TrunkDamageGrid.SECTORS, TrunkDamageGrid.BANDS, trunk_top)
	return OK


func _ready() -> void:
	_standing = StaticBody3D.new()
	_standing.name = "StandingTrunk"
	add_child(_standing)
	if contract.is_empty() and configure_tree(DEFAULT_CONTRACT_ID) != OK:
		push_error("PhysicalTimber requires a tree-v1 contract")
		return
	var models: Dictionary = contract["models"]
	var nodes: Dictionary = contract["nodes"]
	_visual = _mount(load(str(models["standing"])), _standing)
	_standing_trunk = _trunk_instance(_visual, str(nodes["standing_trunk"]))
	if _standing_trunk == null:
		push_error("Tree contract %s has no trunk node" % contract_id)
		return
	_attach_trunk_collision()
	_label = Label3D.new()
	_label.position = Vector3(0.56, 1.16, 0)
	_label.pixel_size = 0.003
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.modulate = Color("ffe6bc")
	add_child(_label)
	_label.text = "%s · 6 Hache · Frapper le tronc" % display_name
	_effects = TimberImpact.new()
	add_child(_effects)
	var surfaces: Dictionary = contract["surfaces"]
	var reference := (load(str(models["falling_reference"])) as PackedScene).instantiate()
	var reference_trunk := _trunk_instance(reference)
	_surface = TimberSurface.new(_standing_trunk.mesh,
		reference_trunk.mesh.surface_get_material(int(surfaces["long_grain"])),
		int(surfaces["bark"]), int(surfaces["end_grain"]))
	reference.free()
	# The contract states the ring layout the cut meshes are rebuilt from; a
	# trunk that disagrees would produce garbage notches, so it is refused here.
	var topology: Dictionary = contract["topology"]
	var actual: Dictionary = _surface.topology()
	if not bool(actual["uniform"]) or int(actual["rings"]) != int(topology["trunk_rings"]) \
			or int(actual["sectors"]) != int(topology["trunk_sectors"]):
		push_error("Tree contract %s expects %dx%d rings, trunk has %dx%d" % [contract_id,
			int(topology["trunk_rings"]), int(topology["trunk_sectors"]),
			int(actual["rings"]), int(actual["sectors"])])
		return


# The shipped trunk mesh is the authority for the cut surface: the old capsule
# was thinner than the visible bark (0.17 m against 0.19 m and a 0.42 m root
# flare), so strikes landed off the wood the player was aiming at.
func _attach_trunk_collision() -> void:
	_standing_collision = _shape(_standing, _standing_trunk.mesh.create_trimesh_shape(), Vector3.ZERO)


func _trunk_instance(model: Node, node_name: String = "") -> MeshInstance3D:
	if not node_name.is_empty():
		return model.find_child(node_name, true, false) as MeshInstance3D
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.name.to_lower().contains("trunk"):
			return instance
	return null


# A primitive axe and the lab axe share one felling contract. Static so input
# adapters can classify a tool without owning a tree instance.
static func is_axe(item_id: String) -> bool:
	return item_id == REQUIRED_TOOL or item_id == PRIMITIVE_TOOL


func accepts_tool(item_id: String) -> bool:
	return is_axe(item_id)


# The input adapter supplies a current, unobstructed world hit and resolved equipment.
func strike(equipment: InventoryToolEquipment, world_hit: Variant = null) -> Dictionary:
	if not accepts_tool(str(equipment.active_tool().get("item_id", ""))):
		return {}
	var contact := preview_contact(world_hit)
	if contact.is_empty():
		return {}
	var point: Vector3 = contact["point"]
	var normal: Vector3 = contact["normal"]
	if state == State.STANDING:
		if not _chop(point, normal):
			return {}
		if contact.get("tolerant", false):
			tolerant_hits += 1
	elif not _cut_log(point, normal):
		_effects.impact(point, normal, false)
		return {}
	return contact


func preview_contact(world_hit: Variant = null) -> Dictionary:
	if state != State.STANDING and state != State.FALLEN:
		return {}
	var hit: Dictionary = _world.tool_hit(Harvest.REACH_METERS) if world_hit == null else world_hit
	if state == State.STANDING:
		var direct := _standing_impact(hit)
		if not direct.is_empty() or world_hit != null:
			return direct
		return _tolerant_impact()
	if hit.get("collider") == _fallen and _fallen_cut_height(hit["position"]) <= _split_height + MAX_LOG_LENGTH:
		return {"point": hit["position"], "normal": hit["normal"]}
	return {}


# The direct ray wins. A near miss counts only when the aim line passes beside
# the trunk, inside reach, with a clear line of sight onto its bark: aiming is
# forgiving, obstacles are never bypassed.
func _standing_impact(hit: Dictionary) -> Dictionary:
	if not hit.is_empty() and hit.get("collider") == _standing:
		var local := _standing.to_local(hit["position"])
		if local.y <= trunk_top:
			return {"point": hit["position"], "normal": hit["normal"]}
		# The ray hit the trunk, but slightly above the choppable band (the
		# third-person camera aims higher than the eye). Refusing here made
		# harvesting fail while the player was visibly aiming at the bark, so a
		# near-band hit is brought back onto the cut band instead of dropped.
		if contract_id == DEFAULT_CONTRACT_ID and local.y <= trunk_top + HIT_CLAMP_MARGIN:
			local.y = trunk_top - 0.01
			return {"point": _standing.to_global(local), "normal": hit["normal"]}
	return {}


func _tolerant_impact() -> Dictionary:
	var sight := _world.aim_sight()
	if sight.is_empty():
		return {}
	var origin: Vector3 = sight["origin"]
	var forward: Vector3 = sight["forward"]
	var eye: Vector3 = sight["eye"]
	var flat := Vector2(forward.x, forward.z)
	if flat.length_squared() < 0.0001:
		return {}
	var axis := Vector2(_standing.global_position.x, _standing.global_position.z)
	var along := (axis - Vector2(origin.x, origin.z)).dot(flat) / flat.length_squared()
	if along < 0.0:
		return {}
	var closest := Vector2(origin.x, origin.z) + flat * along
	var lateral := axis.distance_to(closest)
	var height := origin.y + forward.y * along
	var local_height := height - _standing.global_position.y
	if local_height < 0.0 or local_height > trunk_top:
		return {}
	# The miss allowance follows the bark at the height actually struck: a
	# thin upper trunk and a thick base no longer share one radius.
	var radius := _aim_radius_at(local_height)
	if lateral > radius + AIM_TOLERANCE:
		return {}
	# Probe the visible cut surface and keep the eye-to-contact reach invariant.
	var radial := (closest - axis).normalized()
	var target := Vector3(axis.x, height, axis.y)
	if not radial.is_zero_approx():
		target += Vector3(radial.x, 0.0, radial.y) * (radius * 0.5)
	var query := PhysicsRayQueryParameters3D.create(eye, target, SIGHT_MASK, [_actor])
	var block := get_world_3d().direct_space_state.intersect_ray(query)
	if block.is_empty() or block.get("collider") != _standing:
		return {}
	var contact: Vector3 = block["position"]
	if eye.distance_to(contact) > Harvest.REACH_METERS:
		return {}
	return {"point": contact, "normal": block["normal"], "tolerant": true}


## Contract constant when the producer pinned one (the shipped pine keeps
## 0.19 m), otherwise the real bark radius at that height on this trunk.
func _aim_radius_at(height: float) -> float:
	if aim_radius > 0.0:
		return aim_radius
	return _surface.bark_radius(height)


func _chop(point: Vector3, normal: Vector3) -> bool:
	var local := _standing.to_local(point)
	var cell := grid.cell_at(local)
	if cell < 0:
		return false
	accepted_chops += 1
	grid.record(cell, local)
	var felling := grid.aggregate_ratio(CHOPS_TO_FELL) >= 1.0
	_effects.impact(point, normal, felling)
	if felling:
		_fell(normal, _split_at(cell))
	else:
		_update_cut_surface()
		_label.text = ""
	return true


func _update_cut_surface() -> void:
	var started := Time.get_ticks_usec()
	var mesh := _surface.build(0.0, _surface.top(), Vector3.ZERO, grid)
	_standing_trunk.mesh = mesh
	_standing_collision.shape = mesh.create_trimesh_shape()
	var elapsed := Time.get_ticks_usec() - started
	mesh_update_count += 1
	mesh_update_usec += elapsed
	mesh_update_max_usec = maxi(mesh_update_max_usec, elapsed)


func _split_at(struck_cell: int) -> float:
	var deepest := struck_cell
	for cell in grid.cell_count():
		if grid.damage(cell) <= 0.0:
			continue
		if grid.damage(cell) > grid.damage(deepest):
			deepest = cell
		elif is_equal_approx(grid.damage(cell), grid.damage(deepest)) \
				and grid.group_damage(cell) > grid.group_damage(deepest):
			deepest = cell
	return maxf(MIN_STUMP_HEIGHT, grid.point(deepest).y)


func _fell(hit_normal: Vector3, split: float) -> void:
	state = State.FALLING
	_split_height = split
	var stump := StaticBody3D.new()
	stump.name = "Stump"
	add_child(stump)
	var stump_mesh := _surface.build(0.0, split, Vector3.ZERO, grid)
	_mesh(stump, stump_mesh)
	_shape(stump, stump_mesh.create_trimesh_shape(), Vector3.ZERO)

	_fallen = RigidBody3D.new()
	_fallen.name = "FallingTrunk"
	_fallen.mass = fall_mass
	_fallen.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_fallen.center_of_mass = Vector3.UP * 0.20
	_fallen.continuous_cd = true
	_fallen.angular_damp = 0.12
	_fallen.max_contacts_reported = 4
	var contact := PhysicsMaterial.new()
	contact.friction = 0.85
	_fallen.physics_material_override = contact
	add_child(_fallen)
	_fallen.position = fall_body_offset
	_visual.reparent(_fallen, true)
	_fallen_mesh = _standing_trunk
	_fallen_mesh.mesh = _surface.build(split, _surface.top(), Vector3.ZERO, grid)
	_visual.position = -fall_body_offset
	_standing.free()
	_standing = null
	_tapered_collision(_fallen, split, _surface.top(), fall_body_offset)

	fall_bias = (global_basis * grid.damage_bias()).normalized()
	if fall_bias.is_zero_approx():
		fall_bias = _horizontal(hit_normal)
	var away := -fall_bias if not fall_bias.is_zero_approx() else -global_basis.x
	_pin_trunk(stump, away)
	_label.text = ""


func _pin_trunk(stump: StaticBody3D, away: Vector3) -> void:
	_hinge = PinJoint3D.new()
	add_child(_hinge)
	_hinge.global_position = to_global(_surface.center(_split_height)) - away * 0.085
	_hinge.node_a = _hinge.get_path_to(stump)
	_hinge.node_b = _hinge.get_path_to(_fallen)
	var spin := Vector3.UP.cross(away) * 0.43
	_fallen.angular_velocity = spin
	_fallen.linear_velocity = spin.cross(_fallen.to_global(_fallen.center_of_mass) - _hinge.global_position)


func _horizontal(direction: Vector3) -> Vector3:
	var flat := Vector3(direction.x, 0.0, direction.z)
	return flat.normalized() if not flat.is_zero_approx() else Vector3.ZERO


func _physics_process(delta: float) -> void:
	if state == State.LOG_READY:
		_label.global_position = _log.global_position + Vector3.UP * 0.39
	if state != State.FALLING:
		return
	var upright := absf(_fallen.global_basis.y.dot(Vector3.UP))
	if _hinge != null:
		_hinge_age += delta
		if upright > cos(HINGE_RELEASE_ANGLE) and _hinge_age < HINGE_TIMEOUT:
			return
		_hinge.queue_free()
		_hinge = null
	var quiet := _fallen.linear_velocity.length() < 0.22 and _fallen.angular_velocity.length() < 0.24
	_quiet_for = _quiet_for + delta if quiet and _fallen.get_contact_count() > 0 else 0.0
	_update_landing(upright)
	if _quiet_for >= 0.45:
		_fallen.freeze = true
		state = State.FALLEN
		_label.global_position = _fallen.to_global(_surface.center(_split_height + MIN_LOG_LENGTH) - fall_body_offset) \
			+ Vector3.UP * 0.65
		_label.text = "Frapper le bas du tronc"


func _update_landing(upright: float) -> void:
	if upright > 0.82 or _fallen.get_contact_count() == 0:
		return
	if _fallen.angular_damp < 1.0:
		var body := PhysicsServer3D.body_get_direct_state(_fallen.get_rid())
		if body != null and body.get_contact_count() > 0:
			_effects.landing(body.get_contact_collider_position(0))
		# Branches add drag once the trunk makes ground contact.
		_fallen.angular_damp = 3.2
		_fallen.linear_damp = 1.15


func _fallen_cut_height(point: Vector3) -> float:
	return (_fallen.to_local(point) + fall_body_offset).y


func _cut_log(point: Vector3, normal: Vector3) -> bool:
	var height := _fallen_cut_height(point)
	var end := _split_height + MAX_LOG_LENGTH
	if height > end:
		return false
	var split := clampf(height, _split_height + MIN_LOG_LENGTH, end)
	var lower_top := split - CUT_KERF * 0.5
	var upper_bottom := split + CUT_KERF * 0.5
	var pivot := _surface.center((_split_height + lower_top) * 0.5)

	_log = RigidBody3D.new()
	_log.name = "CutLog"
	_log.mass = 9.0 * (lower_top - _split_height)
	_log.continuous_cd = true
	add_child(_log)
	_log.global_transform = Transform3D(_fallen.global_basis,
		_fallen.to_global(pivot - fall_body_offset))
	_mesh(_log, _surface.build(_split_height, lower_top, pivot, grid))
	_tapered_collision(_log, _split_height, lower_top, pivot)

	_fallen_mesh.mesh = _surface.build(upper_bottom, _surface.top(), Vector3.ZERO, grid)
	for child in _fallen.get_children():
		if child is CollisionShape3D:
			child.free()
	_tapered_collision(_fallen, upper_bottom, _surface.top(), fall_body_offset)
	state = State.LOG_READY
	_label.text = "E · Récupérer le bois"
	_effects.impact(point, normal, false)
	return true


func _tapered_collision(body: PhysicsBody3D, bottom: float, limit: float, origin: Vector3) -> void:
	var parts := ceili((limit - bottom) / 2.1)
	for index in parts:
		var a := lerpf(bottom, limit, float(index) / parts)
		var b := lerpf(bottom, limit, float(index + 1) / parts)
		var points := _surface.ring(a)
		points.append_array(_surface.ring(b))
		for point in points.size():
			points[point] -= origin
		var shape := ConvexPolygonShape3D.new()
		shape.points = points
		_shape(body, shape, Vector3.ZERO)


func _mesh(parent: Node3D, mesh: Mesh) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)


func is_log_hit(hit: Dictionary) -> bool:
	return state == State.LOG_READY and is_instance_valid(_log) and hit.get("collider") == _log


func pickup_aimed(bag: InventoryContainer, world_hit: Variant = null) -> WorldItemField.PickupResult:
	if state != State.LOG_READY:
		return WorldItemField.PickupResult.NONE
	var hit: Dictionary = _world.tool_hit(Harvest.REACH_METERS) if world_hit == null else world_hit
	if not is_log_hit(hit):
		return WorldItemField.PickupResult.NONE
	var outcome := _transaction.recover(bag, _deposit, hit["distance"], true, stock_instance_id)
	if outcome != Harvest.Result.ACCEPTED:
		_label.text = "Sac plein ou trop lourd"
		return WorldItemField.PickupResult.REFUSED
	state = State.EXHAUSTED
	_log.queue_free()
	_label.text = ""
	return WorldItemField.PickupResult.ACCEPTED


func _mount(scene: PackedScene, body: Node3D) -> Node3D:
	var model := scene.instantiate() as Node3D
	body.add_child(model)
	return model


func _shape(body: PhysicsBody3D, shape: Shape3D, at: Vector3) -> CollisionShape3D:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = at
	body.add_child(collider)
	return collider
