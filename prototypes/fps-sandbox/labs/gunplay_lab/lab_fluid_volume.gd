class_name LabFluidVolume
extends Area3D
## Shallow-water game prototype. Buoyancy is a deliberately simplified force
## applied to opted-in rigid props. Local prone flotation is a separate controller mode.

const GROUP := &"lab_fluid_volumes"

@export var size := Vector3(5, 0.7, 7)
@export var swimming_enabled := false
var _buoyant: Array[RigidBody3D] = []


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = 0
	collision_mask = 1
	linear_damp_space_override = Area3D.SPACE_OVERRIDE_COMBINE
	linear_damp = 3.0
	angular_damp_space_override = Area3D.SPACE_OVERRIDE_COMBINE
	angular_damp = 2.0
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
	var view := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, 0.025, size.z)
	var material := CombatSurface.visual_material(&"water")
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color.a = 0.45
	mesh.material = material
	view.mesh = mesh
	view.position.y = size.y * 0.5
	add_child(view)
	body_entered.connect(_entered)
	body_exited.connect(_exited)


func _entered(body: Node3D) -> void:
	if body is RigidBody3D and body.is_in_group(&"lab_buoyant") and not _buoyant.has(body):
		_buoyant.append(body)


func _exited(body: Node3D) -> void:
	if body is RigidBody3D:
		_buoyant.erase(body)


func _physics_process(_delta: float) -> void:
	for index in range(_buoyant.size() - 1, -1, -1):
		var body := _buoyant[index]
		if not is_instance_valid(body):
			_buoyant.remove_at(index)
			continue
		var depth := global_position.y + size.y * 0.5 - body.global_position.y
		var fraction := clampf((depth + 0.3) / 0.6, 0.0, 1.0)
		body.apply_central_force(Vector3.UP * body.mass * 9.81 * 1.6 * fraction)


func contains_body_feet(point: Vector3) -> bool:
	var local := to_local(point)
	var half := size * 0.5
	return absf(local.x) < half.x and absf(local.z) < half.z and local.y >= -half.y - 0.15 and local.y <= half.y


func surface_height() -> float:
	return global_position.y + size.y * 0.5
