extends RigidBody3D

const Effect := preload("res://systems/inventory/lab_throw_effect.gd")
const SMOKE := "lab_smoke_grenade"
const FRAG := "lab_frag_grenade"


static func spawn(camera: Camera3D, model: Node3D, item_id: String) -> bool:
	if not is_instance_valid(camera) or not is_instance_valid(model) or item_id not in [SMOKE, FRAG]:
		return false
	if not camera.is_inside_tree() or not model.is_inside_tree():
		return false
	var scene := camera.get_tree().current_scene
	if scene == null:
		return false
	var body := new()
	body.name = "LabThrow"
	body.top_level = true
	body.continuous_cd = true
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.bounce = 0.38
	var collider := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.055
	collider.shape = sphere
	body.add_child(collider)
	var visual := model.duplicate() as Node3D
	visual.position = Vector3.ZERO
	visual.visible = true
	body.add_child(visual)
	var actor: Node = camera.get_parent()
	while actor != null and not actor is CharacterBody3D:
		actor = actor.get_parent()
	var player := actor as CharacterBody3D
	var motion := player.velocity if player else Vector3.ZERO
	body.position = camera.global_position
	body.linear_velocity = -camera.global_basis.z * 16.0 + Vector3.UP * 3.2 + motion * 0.5
	body.angular_velocity = camera.global_basis.x * 9.0
	scene.add_child(body)
	if player:
		body.add_collision_exception_with(player)
	# Sweep from the camera so the hand cannot place a body through thin scenery.
	var offset := model.global_position - camera.global_position
	var hit := body.move_and_collide(offset, true)
	body.global_position += hit.get_travel() if hit else offset
	body.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_callback(
		body._finish.bind(item_id == SMOKE)).set_delay(1.65)
	return true


func _finish(smoke: bool) -> void:
	var effect := Effect.new()
	get_parent().add_child(effect)
	effect.global_position = global_position
	effect.play(smoke)
	queue_free()
