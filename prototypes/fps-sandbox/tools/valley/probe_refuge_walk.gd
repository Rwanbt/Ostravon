extends "res://tests/expedition_test_support.gd"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://world/valley/valley_expedition.tscn")
	await scene_changed
	_lab = current_scene
	for frame in range(15):
		await physics_frame
	await _bind_session()
	var frame := _lab.get_node("ValleyRefuge") as Node3D
	var stand := _porch_point(frame, Vector3(0.0, 0.0, 8.2))
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand))
	await _settle_frames(6)
	print("REFUGE start pos=", _player.global_position, " local=", frame.to_local(_player.global_position))
	var targets: Array[Vector3] = [_porch_point(frame, Vector3(0.0, 0.0, 7.6)), _porch_point(frame, Vector3(0.0, 0.0, 5.0)), frame.global_transform * Vector3(0.0, 0.05, 2.4)]
	var stops: Array[float] = [0.35, 0.3, 0.3]
	for idx in range(targets.size()):
		var target := targets[idx]
		var target_flat := Vector2(target.x, target.z)
		var start_flat := Vector2(_player.global_position.x, _player.global_position.z)
		var span := target_flat - start_flat
		var line_dir := span.normalized()
		var line_right := Vector2(-line_dir.y, line_dir.x)
		_set_action_key(&"move_forward", true)
		var ok := false
		for f in range(400):
			var pos := _player.global_position
			var flat := Vector2(pos.x, pos.z)
			var delta := target_flat - flat
			if delta.length() <= stops[idx]:
				ok = true
				break
			var desired_yaw := atan2(-delta.x, -delta.y)
			var error := wrapf(desired_yaw - _player.rotation.y, -PI, PI)
			if absf(error) > 0.015:
				_send_mouse_look(-error / _radians_per_pixel(), 0.0)
			var cross := (flat - start_flat).dot(line_right)
			if cross > 0.06:
				_set_action_key(&"move_left", true)
				_set_action_key(&"move_right", false)
			elif cross < -0.06:
				_set_action_key(&"move_right", true)
				_set_action_key(&"move_left", false)
			else:
				_release_strafe_keys()
			await physics_frame
			if f % 20 == 0:
				var l := frame.to_local(_player.global_position)
				print("REFUGE leg=", idx, " f=", f, " local=", l, " yaw=", snappedf(_player.rotation.y, 0.01), " err=", snappedf(error, 0.001), " cross=", snappedf(cross, 0.01))
		_set_action_key(&"move_forward", false)
		_release_strafe_keys()
		await _settle_frames(4)
		var l2 := frame.to_local(_player.global_position)
		print("REFUGE leg=", idx, " done=", ok, " local=", l2, " dist=", Vector2(target.x, target.z).distance_to(Vector2(_player.global_position.x, _player.global_position.z)))
	for height: float in [0.6, 1.2, 1.8]:
		for lx: float in [-0.3, 0.0, 0.3]:
			var from := frame.global_transform * Vector3(lx, height, 5.2)
			var to := frame.global_transform * Vector3(lx, height, 2.0)
			var query := PhysicsRayQueryParameters3D.create(from, to, 1, [_player.get_rid()])
			var hit: Dictionary = _lab.get_world_3d().direct_space_state.intersect_ray(query)
			var collider := hit.get("collider") as Node
			var path := ""
			var n := collider
			while n != null:
				path = str(n.name) + "/" + path
				n = n.get_parent()
			var at: Variant = "none"
			if not hit.is_empty():
				at = frame.to_local(hit["position"])
			print("REFUGE ray lx=", lx, " h=", height, " hit=", path, " at_local=", at)
	quit(0)
