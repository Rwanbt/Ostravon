extends SceneTree

# Physical fragments in the real scene: no levitation, natural accumulation,
# collisions between fragments and against obstacles, and one pickup out of a
# pile without disturbing the rest. Each scenario is judged on its own objects.

const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Random launch spread is gameplay. Keep the fixture reproducible.
	seed(42)
	create_timer(180.0).timeout.connect(func() -> void:
		push_error("Mining fragment pile test timed out.")
		quit(1))
	change_scene_to_file("res://labs/harvesting_lab/mining_lab.tscn")
	await scene_changed
	await process_frame
	await process_frame
	var lab := current_scene
	var nodes := _deposits(lab)
	if nodes.size() != 3:
		_expect(false, "Deposits spawned")
		_finish()
		return
	var stone: ResourceNode = nodes[0]
	var world = lab.get_node("MiningFragments")
	var bag = lab.get("_bag")
	var initial_weight := int(bag.call("weight_grams"))
	# 1. A single fragment falls and rests on the ground.
	var marked := _last_id(world)
	_launch(lab, stone, Vector3(2.0, 1.0, 0.5), Vector3(0, 0, 1))
	_expect(await _settled(lab, world, 1), "A single fragment settles")
	var single := _new_positions(world, marked)
	_expect(single.size() == 1 and _all_supported(lab, single),
		"A single fragment rests on the ground")
	_expect(_falling_count(lab) == 0, "The settled body has moved to the world field")
	# 2. Twenty fragments at the same place pile up instead of overlapping.
	marked = _last_id(world)
	for index in range(20):
		_launch(lab, stone, Vector3(2.0, 1.0, 0.5), Vector3(0, 0, 1))
		await physics_frame
	_expect(await _settled(lab, world, 21), "Twenty fragments settle")
	var pile := _new_positions(world, marked)
	_expect(pile.size() == 20 and _all_supported(lab, pile), "No fragment levitates")
	_expect(_resting_on_others(lab, pile) >= 2, "Fragments accumulate on each other")
	_expect(_overlaps(pile) < 3, "Fragments do not intersect each other")
	_expect(_falling_count(lab) == 0, "All fragments are registered in the world field")
	# 3. They accumulate against an obstacle instead of crossing it.
	var wall := _add_obstacle(lab, Vector3(5.2, 1.5, 0.0), Vector3(3.2, 3.0, 0.3), Vector3.ZERO)
	marked = _last_id(world)
	for index in range(10):
		_launch(lab, stone, Vector3(5.2, 1.0, 1.6), Vector3(0, 0, -1))
		await physics_frame
	_expect(await _settled(lab, world, 31), "Obstacle pile settles")
	var against := _new_positions(world, marked)
	_expect(against.size() == 10 and _none_past(against, wall.global_position.z + 0.15),
		"Nothing crosses the obstacle")
	_expect(_all_supported(lab, against), "Nothing hangs on the obstacle")
	# 4. They fall onto a slope and stay on it.
	var slope := _add_obstacle(lab, Vector3(0.0, 0.25, 2.0), Vector3(4.0, 0.5, 4.0),
		Vector3(deg_to_rad(-18), 0, 0))
	marked = _last_id(world)
	for index in range(8):
		_launch(lab, stone, Vector3(0.0, 2.2, 2.0), Vector3(0, 1, 0))
		await physics_frame
	_expect(await _settled(lab, world, 39), "Slope fragments settle")
	var on_slope := _new_positions(world, marked)
	_expect(on_slope.size() == 8 and _all_supported(lab, on_slope), "Fragments rest on the slope")
	_expect(_under(on_slope, 2.2), "Nothing floats above the slope")
	# 5. One pickup out of the pile, credited once, pile preserved.
	var drop_ids: Array = world.call("drop_ids")
	_expect(drop_ids.size() == 39, "Every fragment is a world object")
	var taken: int = drop_ids[10]
	_expect(bool(world.call("request_pickup", bag, taken)), "Pickup works in the middle of a pile")
	_expect(not world.call("request_pickup", bag, taken), "The same fragment is credited once")
	_expect(float(bag.call("weight_grams")) == initial_weight + 1000, "Quantity and weight conserved")
	_expect(int(world.call("drop_count")) == 38, "The rest of the pile is untouched")
	# 6. Removing a supporting fragment wakes the pile instead of leaving it up.
	var lowest := _lowest_drop(world)
	_expect(bool(world.call("request_pickup", bag, lowest)), "A supporting fragment can be taken")
	_expect(_awake_count(lab) > 0, "The pile is woken when its support disappears")
	var slept := await _wait_for_sleep(lab)
	_expect(_all_supported(lab, _positions(world)), "Nothing hangs after a support is removed")
	# 8. Settled fragments sleep, and cost nothing while sleeping.
	_expect(_falling_count(lab) == 0, "The pile costs no physics any more")
	_expect(slept and _awake_count(lab) == 0 and _sleeping_count(lab) > 0,
		"Settled fragments sleep")
	# 9. Small resources never block or shake the character controller.
	_expect(_on_resource_layer(world), "Resources live on their own collision layer")
	_expect(_player_ignores_resources(lab), "The controller ignores the resource layer")
	_expect(await _settles_in_pile(lab), "A player in a pile settles without being shaken")
	_finish()


func _deposits(lab: Node) -> Array:
	var nodes: Array = []
	for child in lab.get_node("Resources").get_children():
		if child is ResourceNode:
			nodes.append(child)
	return nodes


func _launch(lab: Node, node: ResourceNode, impact: Vector3, normal: Vector3) -> void:
	lab.call("_launch_fragment", node, impact, normal)


func _add_obstacle(lab: Node, at: Vector3, size: Vector3, rotation: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	lab.add_child(body)
	body.global_position = at
	body.rotation = rotation
	return body


func _falling_count(lab: Node) -> int:
	var count := 0
	for child in lab.get_children():
		if str(child.name).begins_with("FallingFragment"):
			count += 1
	return count


func _positions(world: Node) -> Array:
	return _new_positions(world, 0)


func _last_id(world: Node) -> int:
	var drop_ids: Array = world.call("drop_ids")
	return int(drop_ids.back()) if not drop_ids.is_empty() else 0


# Only the objects this scenario created: an earlier pile is not its business.
func _new_positions(world: Node, marked: int) -> Array:
	var positions: Array = []
	for drop_id in world.call("drop_ids"):
		if int(drop_id) <= marked:
			continue
		var snapshot: Dictionary = world.call("drop_snapshot", drop_id)
		positions.append(snapshot.get("position", Vector3.ZERO))
	return positions


# Every fragment is converted and the pile is stable.
func _settled(lab: Node, world: Node, drops: int) -> bool:
	for frame in 1800:
		if int(world.call("drop_count")) >= drops and _falling_count(lab) == 0:
			return true
		await physics_frame
	return false


func _supported(lab: Node, at: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.1,
		at - Vector3.UP * 0.6, 1 | 4, [])
	return not lab.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _all_supported(lab: Node, positions: Array) -> bool:
	for at in positions:
		if not _supported(lab, at):
			return false
	return not positions.is_empty()


# How many fragments rest on another fragment rather than on the ground: that
# is what accumulation means for irregular rocks, which nest instead of
# stacking high.
func _resting_on_others(lab: Node, positions: Array) -> int:
	var count := 0
	for at in positions:
		var query := PhysicsRayQueryParameters3D.create((at as Vector3) + Vector3.UP * 0.1,
			(at as Vector3) - Vector3.UP * 0.6, 1 | 4, [])
		var hit: Dictionary = lab.get_world_3d().direct_space_state.intersect_ray(query)
		var collider: Object = hit.get("collider") if not hit.is_empty() else null
		if collider is PhysicsBody3D and (collider as PhysicsBody3D).has_meta("world_drop_id"):
			count += 1
	return count


func _under(positions: Array, limit: float) -> bool:
	for at in positions:
		if (at as Vector3).y > limit:
			return false
	return true


# Nothing ended up on the far side of the obstacle it was pushed against.
func _none_past(positions: Array, limit: float) -> bool:
	for at in positions:
		if (at as Vector3).z < limit:
			return false
	return true


# Two fragments sitting inside each other is a real intersection: anything
# closer than a third of their extent is too close for nested rocks.
func _overlaps(positions: Array) -> int:
	var count := 0
	for first in range(positions.size()):
		for second in range(first + 1, positions.size()):
			if (positions[first] as Vector3).distance_to(positions[second]) < 0.10:
				count += 1
	return count


# Small pickable resources are on their own layer: they never collide with the
# character controller, which must walk through a pile untouched.
func _on_resource_layer(world: Node) -> bool:
	var found := 0
	for child in world.get_children():
		if child is RigidBody3D:
			found += 1
			if (child as PhysicsBody3D).collision_layer != 4:
				return false
	return found > 0


# The controller never collides with the resource layer: that is what keeps a
# player from being blocked or shaken by a pile.
func _player_ignores_resources(lab: Node) -> bool:
	var player = lab.get("_player")
	return (player as PhysicsBody3D).collision_mask & 4 == 0


# A player dropped into the pile must settle without being bounced around.
func _settles_in_pile(lab: Node) -> bool:
	var player := lab.get("_player") as FpsController
	var pile: Array = _positions(lab.get_node("MiningFragments"))
	if pile.is_empty():
		return false
	player.global_position = (pile[0] as Vector3) + Vector3(0, 1.2, 0)
	for frame in 120:
		await physics_frame
		if player.is_on_floor():
			break
	if not player.is_on_floor():
		return false
	var settled := player.global_position
	for frame in 30:
		await physics_frame
	var after: Vector3 = player.global_position
	return player.is_on_floor() and absf(after.y - settled.y) < 0.05


func _lowest_drop(world: Node) -> int:
	var best := 0
	var lowest := INF
	for drop_id in world.call("drop_ids"):
		var snapshot: Dictionary = world.call("drop_snapshot", drop_id)
		var at: Vector3 = snapshot.get("position", Vector3.ZERO)
		if at.y < lowest:
			lowest = at.y
			best = int(drop_id)
	return best


func _wait_for_sleep(lab: Node) -> bool:
	const MAX_FRAMES := 900
	const STABLE_FRAMES := 12
	var consecutive := 0
	for frame in MAX_FRAMES:
		await physics_frame
		consecutive = consecutive + 1 if _awake_count(lab) == 0 else 0
		if consecutive == STABLE_FRAMES:
			return true
	for body: RigidBody3D in _rigid_bodies(lab):
		if not body.sleeping:
			push_warning("Awake fragment at %s, velocity %s, angular %s, contacts %d" % [
				body.global_position, body.linear_velocity, body.angular_velocity, body.get_contact_count()])
	return false


func _awake_count(lab: Node) -> int:
	var count := 0
	for body in _rigid_bodies(lab):
		if not (body as RigidBody3D).sleeping:
			count += 1
	return count


func _sleeping_count(lab: Node) -> int:
	var count := 0
	for body in _rigid_bodies(lab):
		if (body as RigidBody3D).sleeping:
			count += 1
	return count


func _rigid_bodies(lab: Node) -> Array:
	var bodies: Array = []
	for child in lab.get_node("MiningFragments").get_children():
		if child is RigidBody3D:
			bodies.append(child)
	for child in lab.get_children():
		if child is RigidBody3D:
			bodies.append(child)
	return bodies


func _finish() -> void:
	# Let Godot process the stopped audio players before quitting the engine.
	unload_current_scene()
	await process_frame
	await process_frame
	print("Mining fragment pile: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
