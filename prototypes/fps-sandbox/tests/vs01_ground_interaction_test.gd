extends "res://tests/first_playable_rectte_test.gd"

## Reuse the menu, camera positioning and real input helpers of V0.4.1.
func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void: quit(1))
	await _open_from_main_menu()
	if _lab == null:
		await _finish()
		return
	await _bind_session()
	for third_person in [false, true]:
		if third_person:
			await _toggle_view()
		_check((_active_camera() != _player.first_person_camera) == third_person, "Active camera")
		await _gather("Vs01GroundCover", "primitive_fiber", "Ortie")
		await _gather("Vs01Rocks", "lab_stone", "Galet")
	await _finish()


func _gather(layer_name: String, item: String, label: String) -> void:
	var layer := _lab.get_node_or_null(layer_name)
	if layer == null:
		_check(false, "Missing " + layer_name)
		return
	var prompt := _lab.get_node("Hud/DepositPrompt") as Label
	for child: Node in layer.get_children():
		var field := child as MultiMeshInstance3D
		if field == null or field.get_meta("ground_item", "") != item:
			continue
		var poses: Array = field.get_meta("cover_local")
		for pose: Transform3D in poses:
			if pose.basis.x.is_zero_approx():
				continue
			var box: AABB = (field.global_transform * pose) * field.multimesh.mesh.get_aabb()
			var point := box.get_center()
			var stand := _ground_point(point.x, point.z + 1.15)
			await _pose_aim_camera(stand, point)
			await physics_frame
			if not prompt.text.begins_with(label):
				continue
			var before := _count(item)
			await _key(KEY_E)
			await physics_frame
			_check(_count(item) == before + 1, label + " adds one unit via E")
			return
	_check(false, "No reachable prompt for " + label)
