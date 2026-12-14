extends RigidBody3D

# Physical body for a detached cell: the material falls where it came loose,
# rolls, collides with the world and with the other fragments, and stays the
# very object the player picks up. It sleeps on its own; nothing is ever
# converted to a static object.

const ItemModels = preload("res://systems/inventory/item_models.gd")

signal settled(at: Vector3)

const FALLBACK_SIZE := 0.24
const SIZE_FACTOR := 1.8
# Harvest objects keep their authored size: a branch must read as a branch, not
# as an oversized fragment. Only mined shards use the fragment enlargement.
const GEOMETRY_SCALE_BY_ID: Dictionary = {
	"primitive_branch": 1.0,
}
const LAUNCH_SPEED := 1.4
const SETTLE_SPEED := 0.25
const SETTLE_ANGULAR := 0.5
const SETTLE_SECONDS := 0.35
const OUT_OF_WORLD := -50.0
const IMPULSE_VARIANCE := 0.15
const FRICTION := 1.1
const BOUNCE := 0.06
## Small pickable resources live on their own layer: they collide with the
## world and with each other, never with the character controller, which must
## walk through a pile without being blocked or shaken. Big physical objects
## that should block a player belong on the world layer instead.
const WORLD_LAYER := 1
const RESOURCE_LAYER := 4

var item_id := ""
var bounds: AABB
var _quiet := 0.0
var _geometry_scale := SIZE_FACTOR


static func supports(catalog_item_id: String) -> bool:
	return catalog_item_id == "lab_stone" or catalog_item_id == "lab_iron_ore" \
		or catalog_item_id == "primitive_branch"


static func geometry_scale_for(catalog_item_id: String) -> float:
	return float(GEOMETRY_SCALE_BY_ID.get(catalog_item_id, SIZE_FACTOR))


# @pre geometry_scale <= 0 means the catalogue's own authored scale.
func configure(catalog_item_id: String, geometry_scale: float = 0.0) -> void:
	item_id = catalog_item_id
	var requested := geometry_scale if geometry_scale > 0.0 else geometry_scale_for(item_id)
	_geometry_scale = requested if is_finite(requested) and requested > 0.0 else SIZE_FACTOR
	name = "FallingFragment"
	mass = 2.0
	continuous_cd = true
	collision_layer = RESOURCE_LAYER
	collision_mask = WORLD_LAYER | RESOURCE_LAYER
	# Without reported contacts a body can never prove it is resting.
	max_contacts_reported = 4
	can_sleep = true
	linear_damp = 0.05
	angular_damp = 0.25
	var surface := PhysicsMaterial.new()
	surface.friction = FRICTION
	surface.rough = true
	surface.bounce = BOUNCE
	physics_material_override = surface
	_add_geometry()
	_scale_geometry()


func launch(catalog_item_id: String, from: Vector3, outward: Vector3,
		geometry_scale: float = 0.0) -> void:
	configure(catalog_item_id, geometry_scale)
	# A tiny spawn spread: bodies created at the exact same point interpenetrate
	# before the solver can separate them, which reads as broken physics.
	position = from + Vector3(randf_range(-0.06, 0.06), 0.0, randf_range(-0.06, 0.06))
	linear_velocity = _varied(outward * LAUNCH_SPEED + Vector3.UP * 0.30)
	angular_velocity = _varied(Vector3(0.9, 1.7, 0.6))


# The factor scales the geometry and its convex shapes, never the physics body:
# scaling a body makes the solver jitter and the rolling unreliable.
func _scale_geometry() -> void:
	var total := _geometry_scale * ItemModels.scale_for(item_id)
	for child in get_children():
		if child is Node3D:
			var node := child as Node3D
			node.position *= total
			node.scale = Vector3.ONE * total


# Impulses vary a little so a pile never repeats one identical trajectory.
func _varied(vector: Vector3) -> Vector3:
	var factor := 1.0 + randf_range(-IMPULSE_VARIANCE, IMPULSE_VARIANCE)
	return vector * factor


# The collision is built from the visible meshes and the geometry is centred on
# the body origin: the object the player sees and the shape that rolls are the
# same, which is what keeps a fragment from hovering above its own collision.
func _add_geometry() -> void:
	var scene := ItemModels.scene_for(item_id)
	var model := scene.instantiate() as Node3D if scene != null else null
	if model == null:
		_add_fallback()
		return
	add_child(model)
	var meshes: Array = []
	_collect(model, Transform3D.IDENTITY, meshes)
	var model_bounds := _bounds_of(meshes)
	if model_bounds.size == Vector3.ZERO:
		_add_fallback()
		return
	var shift := -model_bounds.get_center()
	var total := _geometry_scale * ItemModels.scale_for(item_id)
	bounds = AABB(-model_bounds.size * total * 0.5, model_bounds.size * total)
	model.position += shift
	for entry in meshes:
		var transform: Transform3D = entry[0]
		var shape := (entry[1] as Mesh).create_convex_shape()
		if shape == null:
			continue
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.transform = Transform3D(transform.basis, transform.origin + shift)
		add_child(collision)
	if get_child_count() == 1:
		_add_fallback()


func _collect(node: Node, parent: Transform3D, out: Array) -> void:
	var transform := parent
	if node is Node3D:
		transform = parent * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append([transform, (node as MeshInstance3D).mesh])
	for child in node.get_children():
		_collect(child, transform, out)


func _bounds_of(meshes: Array) -> AABB:
	var box := AABB()
	var first := true
	for entry in meshes:
		var instance := (entry[1] as Mesh).get_aabb()
		var placed: AABB = (entry[0] as Transform3D) * instance
		box = placed if first else box.merge(placed)
		first = false
	return box


func _add_fallback() -> void:
	var size := Vector3(FALLBACK_SIZE, FALLBACK_SIZE, FALLBACK_SIZE)
	bounds = AABB(-size * _geometry_scale * 0.5, size * _geometry_scale)
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)


# The body stays physical until it really rests: no fixed delay may freeze a
# fragment in mid-air. Sleeping counts as rest, and a body that fell out of the
# world is reported so the caller can place it safely.
func _physics_process(delta: float) -> void:
	if global_position.y < OUT_OF_WORLD:
		_finish()
		return
	var at_rest := sleeping or (linear_velocity.length() < SETTLE_SPEED \
		and angular_velocity.length() < SETTLE_ANGULAR and get_contact_count() > 0)
	_quiet = _quiet + delta if at_rest else 0.0
	if _quiet >= SETTLE_SECONDS:
		_finish()


func _finish() -> void:
	set_physics_process(false)
	settled.emit(global_position)
