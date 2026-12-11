extends SceneTree

## Pickup has to resolve through whichever camera the player looks through. The
## character view is the default in the movement lab, so the first person camera
## alone proves nothing: both are exercised on real seeded bodies.

const Bag = preload("res://systems/inventory/inventory_container.gd")

const ACCEPTED: int = 1

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(40.0).timeout.connect(func() -> void:
		push_error("Pickup views test timed out.")
		quit(1))
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	await physics_frame
	await physics_frame
	var world := _find(current_scene, "world_item_field.gd")
	var overlay := _find(current_scene, "inventory_overlay.gd")
	var player := _find(current_scene, "fps_controller.gd")
	_expect(world != null and overlay != null and player != null, "Scene nodes are available")
	if world == null or overlay == null or player == null:
		_finish()
		return
	var bag: Bag = overlay.get("_bag")
	var first_person: Camera3D = player.get("first_person_camera")
	var third_person: Camera3D = player.get_node("ViewPivot/ThirdPersonRig/Camera")
	_expect(first_person != null and third_person != null, "Both camera views exist")

	# The seeds sit at the edge of the reach: stand next to each one first.
	await _await_pickup(world, bag, player, first_person, 1, "first person")
	await _await_pickup(world, bag, player, third_person, 2, "third person")
	_finish()


func _await_pickup(world: Node, bag: Bag, player: Node3D, camera: Camera3D,
		drop_id: int, view: String) -> void:
	var snapshot: Dictionary = world.call("drop_snapshot", drop_id)
	_expect(not snapshot.is_empty(), "Drop %d still exists before %s" % [drop_id, view])
	if snapshot.is_empty():
		return
	var before: int = world.call("drop_count")
	# Settle first: the controller lifts a body placed too low, and the aim has
	# to be taken once the player stopped moving.
	player.global_position = snapshot["position"] + Vector3(0.9, 0.0, 1.3)
	await physics_frame
	await physics_frame
	camera.make_current()
	_face(player, camera, snapshot["position"])
	# Synchronous, like the ergonomics suite: the controller rewrites the camera
	# rotation on the next frame, so the aim has to be read right after taking it.
	_expect(world.call("_aim_camera") == camera, "The reticle follows the %s camera" % view)
	_expect(world.call("aimed_drop_id") == drop_id, "The reticle resolves the body in %s" % view)
	_expect(world.call("pickup_aimed", bag) == ACCEPTED,
		"Pickup accepts the body in %s" % view)
	_expect(bag.find_instance(int(snapshot["stack"]["instance_id"])) >= 0,
		"The %s pickup keeps the stack" % view)
	_expect(world.call("drop_count") == before - 1,
		"The body leaves the world in %s" % view)


func _face(player: Node3D, camera: Camera3D, target: Vector3) -> void:
	# Aim the camera that actually drives the reticle; the body only has to face
	# the same way so the character view and the aim agree.
	var delta := target - player.global_position
	player.rotation.y = atan2(-delta.x, -delta.z)
	camera.look_at(target, Vector3.UP)


func _find(node: Node, suffix: String) -> Node:
	var script := node.get_script() as Script
	if script != null and script.resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found := _find(child, suffix)
		if found != null:
			return found
	return null


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)


func _finish() -> void:
	print("Pickup views: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
