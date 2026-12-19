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
	_bag.grant_resource_unit("lab_wood", 640001)
	_bag.grant_resource_unit("lab_wood", 640002)
	print("WALK repair=", _steps.try_repair(_player))
	await _settle_frames(4)
	var stair_bottom := _structure_local_to_world(_steps, Vector3(-3.25, 0.0, 10.7))
	var stair_top := _structure_local_to_world(_steps, Vector3(-3.25, 0.0, 5.6))
	print("WALK steps_pos=", _steps.global_position, " bottom=", stair_bottom, " top=", stair_top)
	var stand := _ground_point_xz(stair_bottom.x, stair_bottom.z)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand + Vector3.UP * 0.05))
	await _settle_frames(8)
	print("WALK start pos=", _player.global_position)
	var target := Vector2(stair_top.x, stair_top.z)
	var start := Vector2(_player.global_position.x, _player.global_position.z)
	var span := target - start
	var line_dir := span.normalized()
	var line_right := Vector2(-line_dir.y, line_dir.x)
	_set_action_key(&"move_forward", true)
	for frame in range(320):
		var pos := _player.global_position
		var flat := Vector2(pos.x, pos.z)
		var delta := target - flat
		var desired_yaw := atan2(-delta.x, -delta.y)
		var error := wrapf(desired_yaw - _player.rotation.y, -PI, PI)
		if absf(error) > 0.015:
			_send_mouse_look(-error / _radians_per_pixel(), 0.0)
		var cross := (flat - start).dot(line_right)
		if cross > 0.06:
			_set_action_key(&"move_left", true)
			_set_action_key(&"move_right", false)
		elif cross < -0.06:
			_set_action_key(&"move_right", true)
			_set_action_key(&"move_left", false)
		else:
			_release_strafe_keys()
		await physics_frame
		if frame % 20 == 0:
			print("WALK f=", frame, " pos=", _player.global_position, " yaw=", snappedf(_player.rotation.y, 0.01),
				" err=", snappedf(error, 0.001), " cross=", snappedf(cross, 0.01),
				" keys L/R=", _keys_down.get(&"move_left", false), "/", _keys_down.get(&"move_right", false),
				" grounded=", _player.is_on_floor())
	_set_action_key(&"move_forward", false)
	_release_strafe_keys()
	print("WALK end pos=", _player.global_position)
	quit(0)
