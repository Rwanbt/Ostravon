extends "res://tests/expedition_test_support.gd"

const EXITS := [
	["bridge_vallon_scierie_bank_exit_west", "b1 west"],
	["bridge_vallon_scierie_bank_exit_east", "b1 east"],
	["bridge_scierie_refuge_bank_exit_west", "b2 west"],
	["bridge_scierie_refuge_bank_exit_east", "b2 east"],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := OS.get_cmdline_user_args()
	change_scene_to_file("res://world/valley/valley_expedition.tscn")
	await scene_changed
	_lab = current_scene
	for frame in range(15):
		await physics_frame
	await _bind_session()
	for entry: Array in EXITS:
		if only.size() > 0 and not str(entry[1]).begins_with(str(only[0])):
			continue
		await _probe_exit(str(entry[0]), str(entry[1]))
	quit(0)


func _top_at(mesh: MeshInstance3D, local_x: float) -> Vector3:
	var box := mesh.mesh as BoxMesh
	return mesh.global_transform * Vector3(local_x, box.size.y * 0.5, 0.0)


func _wait_ground(x: float, z: float) -> void:
	var terrain := _lab.get_node_or_null("Terrain3D") as Node
	for attempt in range(500):
		var ready := true
		for offset: Vector2 in [Vector2.ZERO, Vector2(1.5, 1.5), Vector2(-1.5, -1.5)]:
			var sample_x := x + offset.x
			var sample_z := z + offset.y
			var ground := _terrain_height(sample_x, sample_z)
			var query := PhysicsRayQueryParameters3D.create(Vector3(sample_x, ground + 6.0, sample_z),
				Vector3(sample_x, ground - 6.0, sample_z), 1, [_player.get_rid()])
			var hit: Dictionary = _lab.get_world_3d().direct_space_state.intersect_ray(query)
			if hit.get("collider") != terrain:
				ready = false
				break
			if absf(float((hit["position"] as Vector3).y) - ground) > 0.3:
				ready = false
				break
		if ready:
			return
		OS.delay_msec(15)
		await physics_frame


func _ray_down(x: float, z: float, from_y: float, to_y: float) -> String:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, to_y, z), 1,
		[_player.get_rid()])
	var hit: Dictionary = _lab.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return "none"
	var collider := hit.get("collider") as Node
	return "%s y=%.3f" % [collider.name if collider != null else "?", (hit["position"] as Vector3).y]


func _probe_exit(node_name: String, label: String) -> void:
	var body := _lab.get_node_or_null("ValleyBridges/" + node_name) as StaticBody3D
	if body == null:
		print("BANK ", label, " MISSING")
		return
	var ramp := body.get_node("Ramp") as MeshInstance3D
	var gangway := body.get_node("Gangway") as MeshInstance3D
	var landing := body.get_node("Landing") as MeshInstance3D
	var ramp_len := (ramp.mesh as BoxMesh).size.x
	var gang_len := (gangway.mesh as BoxMesh).size.x
	var ramp_dir := ramp.global_transform.basis.x.normalized()
	var low := _top_at(ramp, -ramp_len * 0.5 + 0.35)
	var corner := _top_at(ramp, ramp_len * 0.5 - 0.05)
	var landing_top := landing.global_position + Vector3.UP * (landing.mesh as BoxMesh).size.y * 0.5
	var gang_start := _top_at(gangway, 0.5)
	var high := _top_at(gangway, gang_len * 0.5 - 0.35)
	var slope := rad_to_deg(atan2(ramp_dir.y, Vector2(ramp_dir.x, ramp_dir.z).length()))
	print("BANK ", label, " ramp_len=", snappedf(ramp_len, 0.01), " slope=", snappedf(slope, 0.1),
		" deg low=", low, " corner=", corner, " landing=", landing_top, " high=", high)
	var approach := low - ramp_dir * 2.4
	approach.y = _terrain_height(approach.x, approach.z) + 0.05
	_player.set_physics_process(false)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, high + Vector3.UP * 2.0))
	for frame in range(3):
		await physics_frame
	var wait_start := Time.get_ticks_msec()
	await _wait_ground(approach.x, approach.z)
	await _wait_ground(low.x, low.z - 1.9)
	OS.delay_msec(300)
	await physics_frame
	print("BANK ", label, " ground_wait_ms=", Time.get_ticks_msec() - wait_start)
	_player.set_physics_process(true)
	await _pose_aim_camera(approach, corner)
	for i in range(20):
		await physics_frame
	print("BANK ", label, " approach pos=", _player.global_position, " on_floor=", _player.is_on_floor(),
		" terrain=", snappedf(_terrain_height(approach.x, approach.z), 0.01),
		" ray_mid=", _ray_down(approach.x, approach.z, low.y + 3.0, low.y - 15.0),
		" ray_foot=", _ray_down(low.x, 463.0, low.y + 3.0, low.y - 15.0))
	var ok := true
	for waypoint: Array in [["corner", corner, 0.55], ["landing", landing_top, 0.45],
			["gang_start", gang_start + Vector3.UP * 0.1, 0.6], ["high", high, 0.5]]:
		var target: Vector3 = waypoint[1]
		var reached := await _walk_to(target, float(waypoint[2]), 1200)
		print("BANK ", label, " -> ", waypoint[0], " reached=", reached, " pos=", _player.global_position,
			" y_target=", snappedf(target.y, 0.01), " on_floor=", _player.is_on_floor())
		if not reached:
			ok = false
			break
	print("BANK ", label, " RESULT ", "OK" if ok else "FAILED", " final=", _player.global_position)
