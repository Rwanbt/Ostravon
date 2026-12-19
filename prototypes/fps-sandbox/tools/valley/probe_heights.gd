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
	print("HEIGHTS start")
	for z in [233.0, 233.3, 234.0, 235.0, 236.0, 240.0]:
		var line := "HEIGHTS z=%.1f:" % z
		for x in [-436.0, -434.0, -432.0, -431.6, -430.0, -428.0]:
			var h := _terrain_height(x, z)
			line += " [x=%.1f h=%.2f]" % [x, h]
		print(line)
	_player.set_physics_process(false)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-420.0, 70.0, 250.0)))
	for frame in range(3):
		await physics_frame
	for attempt in range(500):
		var h0 := _terrain_height(-432.0, 233.3)
		var query0 := PhysicsRayQueryParameters3D.create(Vector3(-432.0, h0 + 8.0, 233.3),
			Vector3(-432.0, h0 - 8.0, 233.3), 1, [_player.get_rid()])
		var hit0: Dictionary = _lab.get_world_3d().direct_space_state.intersect_ray(query0)
		var c0 := hit0.get("collider") as Node
		if c0 != null and c0.name == "Terrain3D" and absf((hit0["position"] as Vector3).y - h0) < 0.3:
			print("HEIGHTS ready at attempt=", attempt)
			break
		OS.delay_msec(15)
		await physics_frame
	_player.set_physics_process(true)
	print("HEIGHTS waited")
	for z in [233.0, 233.3, 234.0, 235.0, 236.0, 240.0]:
		var line := "HEIGHTS2 z=%.1f:" % z
		for x in [-436.0, -434.0, -432.0, -431.6, -430.0, -428.0]:
			var h := _terrain_height(x, z)
			var query := PhysicsRayQueryParameters3D.create(Vector3(x, h + 8.0, z), Vector3(x, h - 8.0, z), 1,
				[_player.get_rid()])
			var hit: Dictionary = _lab.get_world_3d().direct_space_state.intersect_ray(query)
			var collider := hit.get("collider") as Node
			var hit_y := (hit["position"] as Vector3).y if not hit.is_empty() else -999.0
			line += " [x=%.1f h=%.2f c=%.2f %s]" % [x, h, hit_y, collider.name if collider != null else "-"]
		print(line)
	quit(0)
