extends SceneTree

## First Playable integration checks for the solo construction adapter:
## - the player keeps the world mask bit and gains ConstructionLayers.CONSTRUCTIONS;
## - max_step_height stays the standard controller value;
## - a placed construction wall blocks pickup, mining and bare-hand aim rays;
## - a confirmed door_frame receives its 22 cm entrance step on the next physics
##   tick, and a blocked entrance zone refuses the step without duplicating it.

const PLAYABLE_SCENE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const HammerItem := "primitive_hammer"
const DOOR_PROFILE := "door_frame"

var _lab: Node
var _player: FpsController
var _world: WorldItemField
var _overlay: CanvasLayer
var _bag: InventoryContainer
var _construction: Node
var _terrain_data: Object
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		push_error("First Playable threshold/rays test timed out.")
		quit(1))
	change_scene_to_file(PLAYABLE_SCENE)
	await scene_changed
	for frame in range(10):
		await physics_frame
	_lab = current_scene
	_player = _lab.get_node("Player")
	_world = _lab.get_node("MiningFragments")
	_overlay = _lab.get_node("MiningInventory")
	_bag = _overlay.inventory_bag()
	_construction = _lab.get_node("FirstPlayableConstruction")
	_terrain_data = _lab.get_node("Terrain3D").get("data")

	_check((_player.collision_mask & ConstructionLayers.WORLD) != 0
		and (_player.collision_mask & ConstructionLayers.CONSTRUCTIONS) != 0,
		"Player mask keeps world and adds the construction layer by OR")
	_check(is_equal_approx(_player.max_step_height, 0.26),
		"Global controller step height is unchanged at 0.26 m")

	await _check_wall_blocks_rays()
	await _check_door_threshold_adapter()
	_finish()


func _check_wall_blocks_rays() -> void:
	var drop := await _find_aimable_drop()
	if drop.is_empty():
		_check(false, "An aimable world drop exists for the wall ray check")
		return
	var drop_id := int(drop["id"])
	var drop_position: Vector3 = drop["position"]
	var stand_position: Vector3 = drop["stand"]
	_place_aim(stand_position, drop_position)
	await create_timer(0.08).timeout
	_check(_world.aimed_drop_id() == drop_id, "The drop is visible before the wall is placed")
	var delta := drop_position - stand_position
	delta.y = 0.0
	var direction := delta.normalized()
	var midpoint := (drop_position + stand_position) * 0.5
	var yaw := atan2(direction.x, direction.z)
	var wall_transform := Transform3D(Basis(Vector3.UP, yaw),
		Vector3(midpoint.x, _ground_height(midpoint.x, midpoint.z) + 0.2, midpoint.z))
	var wall_uid: int = _construction.world().place_for_recipe("wall", wall_transform)
	_check(wall_uid > 0, "A real construction wall body is placed for the ray check")
	if wall_uid <= 0:
		return
	var wall_body := _construction.world().piece_node(wall_uid) as StaticBody3D
	_check(wall_body != null and (wall_body.collision_layer & ConstructionLayers.CONSTRUCTIONS) != 0,
		"The wall body collides on the construction layer")
	await physics_frame
	_check(_world.aimed_drop_id() != drop_id,
		"The construction wall blocks the world pickup ray")
	var tool_hit: Dictionary = _world.tool_hit(2.5)
	_check(tool_hit.get("collider") == wall_body,
		"The construction wall blocks the shared tool hit ray")
	var survival := _lab.get_node("PrimitiveSurvival")
	var bare_hit: Dictionary = survival.call("_aim_hit")
	_check(bare_hit.get("collider") == wall_body,
		"The construction wall blocks the bare-hand harvest ray")
	var construction_hit: Dictionary = _construction.world().raycast(
		_player.first_person_camera.global_position,
		-_player.first_person_camera.global_transform.basis.z, 2.5)
	_check(construction_hit.get("collider") == wall_body,
		"The construction adapter sees the wall as its first ray hit")
	var removed: Dictionary = _construction.world().try_dismantle(wall_uid)
	_check(bool(removed.get("ok", false)), "The test wall is removed")
	_place_aim(stand_position, drop_position)
	await create_timer(0.08).timeout
	_check(_world.aimed_drop_id() == drop_id,
		"Removing the wall restores the pickup line of sight")


func _check_door_threshold_adapter() -> void:
	_place_player(_ground_point(-8.0, 4.0))
	await _frames(2)
	_check(_bag.insert(_bag.first_free_slot(), 6001, HammerItem, 1)
		== InventoryContainer.Result.ACCEPTED, "The hammer test item enters the bag")
	for unit in range(6):
		_check(_bag.grant_resource_unit("lab_wood", 6100 + unit)
			== InventoryContainer.Result.ACCEPTED, "Test wood is available")
	var quickbar: InventoryQuickbar = _overlay.get("_quickbar")
	_check(quickbar != null and quickbar.bind_slot(0, 6001) == InventoryQuickbar.Result.ACCEPTED,
		"The hammer is bound to a shortcut")
	_overlay.tool_equipment().equip(0)
	_check(_construction.call("has_hammer"), "The hammer is the active tool")
	_check(_construction.call("enter_build_mode", false), "Build mode opens with the hammer")
	_construction.call("select_profile", DOOR_PROFILE)

	var spot := await _find_flat_door_spot()
	if spot.is_empty():
		_check(false, "A flat enough door spot exists near the spawn")
		return
	var transform_value: Transform3D = spot["transform"]
	_place_player(spot["stand"])
	await _frames(3)
	var placed: Dictionary = _construction.call("commit_placement", DOOR_PROFILE,
		{"ok": true, "has_transform": true, "transform": transform_value,
		"snap_point": transform_value.origin})
	_check(bool(placed.get("ok", false)), "A confirmed door_frame placement succeeds")
	if not bool(placed.get("ok", false)):
		return
	var uid := int(placed["uid"])
	var door := _construction.world().piece_node(uid) as StaticBody3D
	_check(door != null, "The placed door has its physics body")
	_check(door != null and door.get_node_or_null("EntranceStep") == null,
		"The step is not attached before the next physics tick")
	await _frames(2)
	_check(is_instance_valid(door) and door.get_node_or_null("EntranceStep") != null,
		"The solo adapter attaches the entrance step on the next physics tick")
	_check(_construction.call("dismantle_piece", uid).get("ok", false)
		and not _construction.state().contains(uid),
		"Dismantling removes the door frame from the state")

	# Blocked zone: a small phantom body inside the step zone refuses the step.
	var blocker := StaticBody3D.new()
	blocker.name = "ThresholdBlocker"
	blocker.collision_layer = ConstructionLayers.WORLD
	blocker.collision_mask = 0
	var blocker_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 0.12, 1.6)
	blocker_shape.shape = box
	blocker.add_child(blocker_shape)
	_lab.add_child(blocker)
	blocker.global_position = transform_value.origin + Vector3(0.0, -0.25, 0.0)
	_place_player(spot["stand"])
	await _frames(2)
	var blocked_place: Dictionary = _construction.call("commit_placement", DOOR_PROFILE,
		{"ok": true, "has_transform": true, "transform": transform_value,
		"snap_point": transform_value.origin})
	_check(bool(blocked_place.get("ok", false)),
		"The door can still be placed with the step zone partly blocked")
	if bool(blocked_place.get("ok", false)):
		var blocked_uid := int(blocked_place["uid"])
		var blocked_door := _construction.world().piece_node(blocked_uid) as StaticBody3D
		await _frames(2)
		_check(is_instance_valid(blocked_door)
			and blocked_door.get_node_or_null("EntranceStep") == null,
			"A phantom blocking the step zone prevents the entrance step")
		blocker.queue_free()
		await _frames(2)
		_check(is_instance_valid(blocked_door)
			and blocked_door.get_node_or_null("EntranceStep") == null,
			"The one-shot adapter call does not attach a duplicate step later")
		_construction.call("dismantle_piece", blocked_uid)


func _find_flat_door_spot() -> Dictionary:
	var profile: Dictionary = _construction.catalog().profile(DOOR_PROFILE)
	for ix in range(-8, 9):
		for iz in range(20, 29):
			var x := float(ix) * 0.5
			var z := float(iz) * 0.5
			var low := INF
			var high := -INF
			var total := 0.0
			var count := 0
			for sx in [-0.55, 0.0, 0.55]:
				for sz in [-0.66, -0.19, 0.19, 0.66]:
					var h := _ground_height(x + sx, z + sz)
					low = minf(low, h)
					high = maxf(high, h)
					total += h
					count += 1
			if high - low > 0.02:
				continue
			var origin_y := total / float(count) + 0.44
			var transform_value := Transform3D(Basis.IDENTITY, Vector3(x, origin_y, z))
			if not _construction.world().placement_block_reason(profile, transform_value).is_empty():
				continue
			var stand := _ground_point(x, z + 2.0)
			var eye := stand + Vector3.UP * 1.68
			if eye.distance_to(transform_value.origin) > 3.9:
				continue
			# A player capsule at the stand point must not overlap the test spot.
			if _player_overlaps(stand, transform_value.origin):
				continue
			if _step_zone_blocked(transform_value):
				continue
			return {"transform": transform_value, "stand": stand}
	return {}


func _step_zone_blocked(door_transform: Transform3D) -> bool:
	var space := _player.get_world_3d().direct_space_state
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.2, 0.22, 0.70)
	for side in [-1.0, 1.0]:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = door_transform * Transform3D(
			Basis.IDENTITY, Vector3(0.0, -0.29, side * 0.39))
		if not space.intersect_shape(query, 1).is_empty():
			return true
	return false


func _player_overlaps(stand: Vector3, door_origin: Vector3) -> bool:
	var offset := Vector3(door_origin.x - stand.x, 0.0, door_origin.z - stand.z)
	return offset.length() < 0.8


func _find_aimable_drop() -> Dictionary:
	var ids: Array = _world.drop_ids()
	for drop_id in ids:
		var snapshot: Dictionary = _world.drop_snapshot(int(drop_id))
		if snapshot.is_empty():
			continue
		var position: Vector3 = snapshot["position"]
		var stand := _ground_point(position.x, position.z + 1.8)
		_place_aim(stand, position)
		await create_timer(0.05).timeout
		if _world.aimed_drop_id() == int(drop_id):
			return {"id": int(drop_id), "position": position, "stand": stand}
	return {}


func _ground_height(x: float, z: float) -> float:
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func _ground_point(x: float, z: float) -> Vector3:
	var from := Vector3(x, 20.0, z)
	var to := Vector3(x, -20.0, z)
	var query := PhysicsRayQueryParameters3D.create(from, to, ConstructionLayers.WORLD,
		[_player.get_rid()])
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return (hit["position"] as Vector3) + Vector3.UP * 0.02
	return Vector3(x, _ground_height(x, z) + 0.02, z)


func _place_aim(position: Vector3, target: Vector3) -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	_aim(target)


func _place_player(position: Vector3) -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))


func _aim(target: Vector3) -> void:
	var to_target := target - _player.first_person_camera.global_position
	var yaw := atan2(-to_target.x, -to_target.z)
	var pitch := atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
	var pivot := _player.get_node("ViewPivot") as Node3D
	_player.apply_look(wrapf(yaw - _player.rotation.y, -PI, PI), pitch - pivot.rotation.x)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)


func _finish() -> void:
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("First Playable threshold/rays: %d passed, %d failed." % [
		_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
