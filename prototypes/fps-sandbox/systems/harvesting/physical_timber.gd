class_name PhysicalTimber
extends Node3D

const TimberImpact = preload("res://systems/harvesting/timber_impact.gd")
const Deposit = preload("res://systems/harvesting/harvest_deposit.gd")
const Harvest = preload("res://systems/harvesting/harvest_transaction.gd")
const INTACT = preload("res://assets/environment/forestry/ostravon-pine-intact.glb")
const STUMP = preload("res://assets/environment/forestry/ostravon-pine-stump.glb")
const TRUNK = preload("res://assets/environment/forestry/ostravon-pine-falling.glb")
const LOG = preload("res://assets/environment/forestry/ostravon-pine-log.glb")

enum State { STANDING, FALLING, FALLEN, LOG_READY, EXHAUSTED }

const CHOPS_TO_FELL := 4
const CUT_HEIGHT := 0.47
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
const MARK_WIDTH := 0.11
const MARK_HEIGHT := 0.08
const MARK_MIN_DEPTH := 0.03
const MARK_DEPTH_STEP := 0.014
const MARK_FACE_PROTRUSION := 0.012
const MARK_NEIGHBOUR_WIDTH := 1.35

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
var _log: StaticBody3D
var _label: Label3D
var _effects: TimberImpact
var _fresh_wood: StandardMaterial3D
var _marks := {}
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
	_label.text = "Pin Â· 6 Hache Â· Frapper le tronc"
	_effects = TimberImpact.new()
	add_child(_effects)
	_fresh_wood = StandardMaterial3D.new()
	_fresh_wood.albedo_color = Color("d9a167")


# The shipped trunk mesh is the authority for the cut surface: the old capsule
# was thinner than the visible bark (0.17 m against 0.19 m and a 0.42 m root
# flare), so strikes landed off the wood the player was aiming at.
func _attach_trunk_collision() -> void:
	var shape: Shape3D = null
	var instance := _trunk_instance()
	if instance != null and instance.mesh != null:
		shape = instance.mesh.create_trimesh_shape()
	if shape == null:
		_capsule(_standing, Vector3(0, 0.17, 0), Vector3(0, 2.15, 0), 0.17)
		return
	var collider := CollisionShape3D.new()
	collider.shape = shape
	_standing.add_child(collider)


func _trunk_instance() -> MeshInstance3D:
	for node in _visual.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance != null and instance.name.to_lower().contains("trunk"):
			return instance
	return null


# The input adapter supplies a current, unobstructed world hit and resolved equipment.
func strike(equipment: InventoryToolEquipment) -> void:
	if not equipment.matches_tool(REQUIRED_TOOL):
		return
	var hit := _world.tool_hit(Harvest.REACH_METERS)
	if state == State.STANDING:
		var impact := _standing_impact(hit)
		if impact.is_empty():
			return
		_chop(impact["point"], impact["normal"])
	elif state == State.FALLEN and not hit.is_empty() and hit["collider"] == _fallen:
		_cut_log(hit["position"], hit["normal"])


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
	# Aim inside the bark on the side the sight line passed: the ray then has
	# to cross the trunk to reach it, which proves nothing is in the way, and
	# the recorded impact lands where the swing actually went.
	var radial := (closest - axis).normalized()
	var target := Vector3(axis.x, height, axis.y)
	if not radial.is_zero_approx():
		target += Vector3(radial.x, 0.0, radial.y) * (TRUNK_RADIUS * 0.5)
	var query := PhysicsRayQueryParameters3D.create(eye, target, 1, [_actor])
	var block := get_world_3d().direct_space_state.intersect_ray(query)
	if block.is_empty() or block.get("collider") != _standing:
		return {}
	tolerant_hits += 1
	return {"point": block["position"], "normal": block["normal"]}


func _chop(point: Vector3, normal: Vector3) -> void:
	var local := _standing.to_local(point)
	var cell := grid.cell_at(local)
	if cell < 0:
		return
	accepted_chops += 1
	grid.record(cell, local)
	_update_mark(cell)
	var felling := grid.aggregate_ratio(CHOPS_TO_FELL) >= 1.0
	_effects.impact(point, normal, felling)
	if felling:
		_fell(normal)
		return
	_label.text = "Entaille Â· %d/%d" % [
		mini(int(grid.total_damage()), CHOPS_TO_FELL), CHOPS_TO_FELL]


# One module per damaged cell, anchored on the real impact point and grown by
# that cell's own damage: the cut stays where the axe landed.
func _update_mark(cell: int) -> void:
	var started := Time.get_ticks_usec()
	var local := grid.point(cell)
	var radial := Vector3(local.x, 0.0, local.z)
	if radial.is_zero_approx():
		return
	radial = radial.normalized()
	var damage := grid.damage(cell)
	var depth := MARK_MIN_DEPTH + MARK_DEPTH_STEP * damage
	var width := MARK_WIDTH
	if grid.group_damage(cell) > damage:
		width *= MARK_NEIGHBOUR_WIDTH
	var mark := _marks.get(cell) as MeshInstance3D
	if mark == null:
		mark = MeshInstance3D.new()
		var box := BoxMesh.new()
		box.material = _fresh_wood
		mark.mesh = box
		_standing.add_child(mark)
		_marks[cell] = mark
	(mark.mesh as BoxMesh).size = Vector3(width, MARK_HEIGHT, depth)
	mark.position = local + radial * (MARK_FACE_PROTRUSION - depth * 0.5)
	mark.rotation.y = atan2(radial.x, radial.z)
	var elapsed := Time.get_ticks_usec() - started
	mesh_update_count += 1
	mesh_update_usec += elapsed
	mesh_update_max_usec = maxi(mesh_update_max_usec, elapsed)


func mark(cell: int) -> MeshInstance3D:
	return _marks.get(cell) as MeshInstance3D


func _fell(hit_normal: Vector3) -> void:
	state = State.FALLING
	_standing.free()
	_standing = null
	var stump := StaticBody3D.new()
	stump.name = "Stump"
	add_child(stump)
	_mount(STUMP, stump)
	var stump_shape := CylinderShape3D.new()
	stump_shape.radius = 0.24
	stump_shape.height = CUT_HEIGHT
	_shape(stump, stump_shape, Vector3.UP * CUT_HEIGHT * 0.5)

	_fallen = RigidBody3D.new()
	_fallen.name = "FallingTrunk"
	_fallen.mass = 48.0
	_fallen.continuous_cd = true
	_fallen.angular_damp = 1.25
	_fallen.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_fallen.inertia = Vector3(178.0, 2.4, 178.0)
	var contact := PhysicsMaterial.new()
	contact.friction = 0.84
	_fallen.physics_material_override = contact
	add_child(_fallen)
	_fallen.position = FALL_BODY_OFFSET
	_mount(TRUNK, _fallen)
	_capsule(_fallen, Vector3(-0.02, -1.89, -0.02), Vector3(-0.01, -0.22, 0), 0.145)
	_capsule(_fallen, Vector3(0, -0.09, 0), Vector3(0.02, 3.28, 0), 0.089)
	_capsule(_fallen, Vector3(0.03, 3.38, 0), Vector3(0.01, 5.08, 0), 0.036)
	# The trunk tips away from the zone that was actually cut; the last hit is
	# only the fallback when the grid somehow carries no direction. The grid
	# lives in trunk space, so the bias is turned into world space here.
	fall_bias = grid.damage_bias()
	if not fall_bias.is_zero_approx():
		fall_bias = (global_transform.basis * fall_bias).normalized()
	if fall_bias.is_zero_approx():
		fall_bias = -_horizontal(hit_normal)
	var away := -fall_bias
	if away.is_zero_approx():
		away = -global_basis.x
	_fallen.linear_velocity = away * 0.32
	_fallen.angular_velocity = Vector3.UP.cross(away) * 0.82
	# No warning text: chips, the creak of the impact and the trunk motion
	# carry the event now.
	_label.text = ""


func _horizontal(direction: Vector3) -> Vector3:
	var flat := Vector3(direction.x, 0.0, direction.z)
	return flat.normalized() if not flat.is_zero_approx() else Vector3.ZERO


func _physics_process(delta: float) -> void:
	if state != State.FALLING:
		return
	var tilted := absf(_fallen.global_basis.y.dot(Vector3.UP)) < 0.86
	if absf(_fallen.global_basis.y.dot(Vector3.UP)) < 0.35 and _fallen.angular_damp < 5.0:
		# Extra rolling resistance accounts for branches omitted from collision.
		_fallen.angular_damp = 5.0
		_fallen.linear_damp = 1.4
	var quiet := _fallen.linear_velocity.length() < 0.22 and _fallen.angular_velocity.length() < 0.24
	_quiet_for = _quiet_for + delta if tilted and quiet else 0.0
	if _quiet_for >= 0.45:
		_fallen.freeze = true
		state = State.FALLEN
		_label.text = "Pin au sol Â· Frapper le tronc pour dÃ©biter"


func _cut_log(point: Vector3, normal: Vector3) -> void:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.5,
		point - Vector3.UP * 3.0, 1, [_fallen.get_rid(), _actor])
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	if ground.is_empty() or Vector3(ground["normal"]).y < 0.75:
		_label.text = "Viser une section situÃ©e au-dessus du sol"
		return
	var direction := _fallen.global_basis.y
	var center: Vector3 = ground["position"] + Vector3.UP * 0.14
	var yaw := atan2(-direction.z, direction.x)
	if not _log_space_clear(center, yaw):
		_label.text = "Pas assez de place pour le tronÃ§on"
		return
	_log = StaticBody3D.new()
	_log.name = "CutLog"
	add_child(_log)
	_log.global_position = center
	_log.global_rotation.y = yaw
	_mount(LOG, _log)
	_capsule(_log, Vector3.LEFT * 0.88, Vector3.RIGHT * 0.88, 0.12)
	_fallen.free()
	_fallen = null
	state = State.LOG_READY
	_label.global_position = _log.global_position + Vector3.UP * 0.5
	_label.text = "E Â· RÃ©cupÃ©rer le bois"
	_effects.impact(point, normal, false)


func _log_space_clear(center: Vector3, yaw: float) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.12
	capsule.height = 2.0
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = capsule
	probe.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Quaternion(Vector3.UP, Vector3.RIGHT)), center)
	probe.collision_mask = 1
	probe.exclude = [_fallen.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(probe, 1).is_empty()

func pickup_aimed(bag: InventoryContainer) -> WorldItemField.PickupResult:
	if state != State.LOG_READY:
		return WorldItemField.PickupResult.NONE
	var hit := _world.tool_hit(Harvest.REACH_METERS)
	if hit.is_empty() or hit["collider"] != _log:
		return WorldItemField.PickupResult.NONE
	var outcome := _transaction.recover(bag, _deposit, hit["distance"], true, STOCK_INSTANCE_ID)
	if outcome != Harvest.Result.ACCEPTED:
		_label.text = "Bois au sol Â· Sac plein ou trop lourd"
		return WorldItemField.PickupResult.REFUSED
	state = State.EXHAUSTED
	_log.queue_free()
	_label.text = "Bois rÃ©cupÃ©rÃ©"
	return WorldItemField.PickupResult.ACCEPTED


func _mount(scene: PackedScene, body: Node3D) -> Node3D:
	var model := scene.instantiate() as Node3D
	body.add_child(model)
	return model


func _capsule(body: PhysicsBody3D, a: Vector3, b: Vector3, radius: float) -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = a.distance_to(b) + 2.0 * radius
	var node := _shape(body, capsule, (a + b) * 0.5)
	node.quaternion = Quaternion(Vector3.UP, (b - a).normalized())


func _shape(body: PhysicsBody3D, shape: Shape3D, at: Vector3) -> CollisionShape3D:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = at
	body.add_child(collider)
	return collider
