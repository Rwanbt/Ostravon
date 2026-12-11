class_name PhysicalTimber
extends Node3D

const TimberImpact = preload("res://systems/harvesting/timber_impact.gd")
const Deposit = preload("res://systems/harvesting/harvest_deposit.gd")
const Harvest = preload("res://systems/harvesting/harvest_transaction.gd")
const INTACT = preload("res://assets/environment/forestry/ostravon-pine-intact.glb")
const FALL_REFERENCE = preload("res://assets/environment/forestry/ostravon-pine-falling.glb")
const TimberSurface = preload("res://systems/harvesting/timber_surface.gd")

enum State { STANDING, FALLING, FALLEN, LOG_READY, EXHAUSTED }

const CHOPS_TO_FELL := 4
const MIN_STUMP_HEIGHT := 0.22
const MIN_LOG_LENGTH := 0.58
const MAX_LOG_LENGTH := 2.25
const CUT_KERF := 0.024
const FALL_MASS := 104.0
const HINGE_RELEASE_ANGLE := 0.32
const HINGE_TIMEOUT := 1.15
const STOCK_ID := "lab_wood"
const REQUIRED_TOOL := "lab_axe"
# The demo drops use IDs 1001â€“1003. This single lab tree reserves one ID.
const STOCK_INSTANCE_ID := 2001
# Godot-space offset of the falling body from the standing asset origin.
const FALL_BODY_OFFSET := Vector3(0.060719, 2.52, 0.040492)
# Visible bark radius of the shipped trunk, measured from its mesh: the aim
# tolerance is counted from this surface, not from the axis.
const TRUNK_RADIUS := 0.19
# Lateral miss still accepted around the trunk, in metres. Reach and line of
# sight are checked separately, so a forgiving aim never cuts through cover.
const AIM_TOLERANCE := 0.16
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
	return _deposit.configure(catalog, STOCK_ID, REQUIRED_TOOL, 1)


func _ready() -> void:
	_standing = StaticBody3D.new()
	_standing.name = "StandingTrunk"
	add_child(_standing)
	_visual = _mount(INTACT, _standing)
	_attach_trunk_collision()
	_label = Label3D.new()
	_label.position = Vector3(0.56, 1.16, 0)
	_label.pixel_size = 0.003
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.modulate = Color("ffe6bc")
	add_child(_label)
	_label.text = "Pin · 6 Hache · Frapper le tronc"
	_effects = TimberImpact.new()
	add_child(_effects)
	var reference := FALL_REFERENCE.instantiate()
	var reference_trunk := _trunk_instance(reference)
	_surface = TimberSurface.new(_trunk_instance(_visual).mesh, reference_trunk.mesh.surface_get_material(2))
	reference.free()


# The shipped trunk mesh is the authority for the cut surface: the old capsule
# was thinner than the visible bark (0.17 m against 0.19 m and a 0.42 m root
# flare), so strikes landed off the wood the player was aiming at.
func _attach_trunk_collision() -> void:
	var instance := _trunk_instance(_visual)
	_standing_collision = _shape(_standing, instance.mesh.create_trimesh_shape(), Vector3.ZERO)


func _trunk_instance(model: Node) -> MeshInstance3D:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.name.to_lower().contains("trunk"):
			return instance
	return null


# The input adapter supplies a current, unobstructed world hit and resolved equipment.
func strike(equipment: InventoryToolEquipment) -> Dictionary:
	if not equipment.matches_tool(REQUIRED_TOOL):
		return {}
	var contact := preview_contact()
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
	return contact


func preview_contact() -> Dictionary:
	if state != State.STANDING and state != State.FALLEN:
		return {}
	var hit := _world.tool_hit(Harvest.REACH_METERS)
	if state == State.STANDING:
		return _standing_impact(hit)
	if hit.get("collider") == _fallen:
		return {"point": hit["position"], "normal": hit["normal"]}
	return {}


# The direct ray wins. A near miss counts only when the aim line passes beside
# the trunk, inside reach, with a clear line of sight onto its bark: aiming is
# forgiving, obstacles are never bypassed.
func _standing_impact(hit: Dictionary) -> Dictionary:
	if not hit.is_empty() and hit.get("collider") == _standing:
		if _standing.to_local(hit["position"]).y <= TrunkDamageGrid.TRUNK_TOP:
			return {"point": hit["position"], "normal": hit["normal"]}
	return _tolerant_impact()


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
	if along < 0.0 or along > Harvest.REACH_METERS:
		return {}
	var closest := Vector2(origin.x, origin.z) + flat * along
	var lateral := axis.distance_to(closest)
	if lateral > TRUNK_RADIUS + AIM_TOLERANCE:
		return {}
	var height := origin.y + forward.y * along
	if height < 0.0 or height > TrunkDamageGrid.TRUNK_TOP:
		return {}
	# Probe the visible cut surface and keep the eye-to-contact reach invariant.
	var radial := (closest - axis).normalized()
	var target := Vector3(axis.x, height, axis.y)
	if not radial.is_zero_approx():
		target += Vector3(radial.x, 0.0, radial.y) * (TRUNK_RADIUS * 0.5)
	var query := PhysicsRayQueryParameters3D.create(eye, target, 1, [_actor])
	var block := get_world_3d().direct_space_state.intersect_ray(query)
	if block.is_empty() or block.get("collider") != _standing:
		return {}
	var contact: Vector3 = block["position"]
	if eye.distance_to(contact) > Harvest.REACH_METERS:
		return {}
	return {"point": contact, "normal": block["normal"], "tolerant": true}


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
	_trunk_instance(_visual).mesh = mesh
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
	_fallen.mass = FALL_MASS
	_fallen.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_fallen.center_of_mass = Vector3.UP * 0.20
	_fallen.continuous_cd = true
	_fallen.angular_damp = 0.12
	_fallen.max_contacts_reported = 4
	var contact := PhysicsMaterial.new()
	contact.friction = 0.85
	_fallen.physics_material_override = contact
	add_child(_fallen)
	_fallen.position = FALL_BODY_OFFSET
	_visual.reparent(_fallen, true)
	_fallen_mesh = _trunk_instance(_visual)
	_fallen_mesh.mesh = _surface.build(split, _surface.top(), Vector3.ZERO, grid)
	_visual.position = -FALL_BODY_OFFSET
	_standing.free()
	_standing = null
	_tapered_collision(_fallen, split, _surface.top(), FALL_BODY_OFFSET)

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
		_label.global_position = _fallen.to_global(_surface.center(_split_height + MIN_LOG_LENGTH) - FALL_BODY_OFFSET) \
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


func _cut_log(point: Vector3, normal: Vector3) -> bool:
	var height := (_fallen.to_local(point) + FALL_BODY_OFFSET).y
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
		_fallen.to_global(pivot - FALL_BODY_OFFSET))
	_mesh(_log, _surface.build(_split_height, lower_top, pivot, grid))
	_tapered_collision(_log, _split_height, lower_top, pivot)

	_fallen_mesh.mesh = _surface.build(upper_bottom, _surface.top(), Vector3.ZERO, grid)
	for child in _fallen.get_children():
		if child is CollisionShape3D:
			child.free()
	_tapered_collision(_fallen, upper_bottom, _surface.top(), FALL_BODY_OFFSET)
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


func pickup_aimed(bag: InventoryContainer) -> WorldItemField.PickupResult:
	if state != State.LOG_READY:
		return WorldItemField.PickupResult.NONE
	var hit := _world.tool_hit(Harvest.REACH_METERS)
	if hit.is_empty() or hit["collider"] != _log:
		return WorldItemField.PickupResult.NONE
	var outcome := _transaction.recover(bag, _deposit, hit["distance"], true, STOCK_INSTANCE_ID)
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
