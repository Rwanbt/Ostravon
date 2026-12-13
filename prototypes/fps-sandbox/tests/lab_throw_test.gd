extends SceneTree

const Throw := preload("res://systems/inventory/lab_throw.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position.y = 1.5
	var model := Node3D.new()
	camera.add_child(model)
	model.position.z = -0.5
	var floor_body := StaticBody3D.new()
	world.add_child(floor_body)
	var collider := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(100, 0.1, 100)
	collider.shape = floor_box
	floor_body.add_child(collider)
	await physics_frame
	assert(not Throw.spawn(null, model, Throw.FRAG))
	for item in [Throw.FRAG, Throw.SMOKE]:
		var spawned := Throw.spawn(camera, model, item)
		assert(spawned)
		var body := world.get_node("LabThrow") as RigidBody3D
		await create_timer(1.3).timeout
		assert(body.position.z < -10 and body.position.y > 0)
		await create_timer(0.5).timeout
		assert(not is_instance_valid(body))
		var effect := world.get_node("SmokeCloud" if item == Throw.SMOKE else "LabBurst") as Node3D
		assert(effect.position.z < -10 and effect.get_child_count() > 0)
	await create_timer(10.1).timeout
	assert(world.get_child_count() == 2)
	print("Lab throw: flight, collision, effects and cleanup passed")
	quit()
