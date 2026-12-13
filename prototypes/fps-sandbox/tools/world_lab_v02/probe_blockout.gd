extends SceneTree

var _world: Node3D
var _blockout: Node3D
var _fails := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	_world = (load("res://labs/world_lab_v02/world_lab_v02.tscn") as PackedScene).instantiate()
	root.add_child(_world)
	_blockout = _world.get_node("PvpBlockout")
	for frame in 35:
		await physics_frame
	var state := _world.get_world_3d().direct_space_state
	var cover_count := 0
	var pad_count := 0
	for child in _blockout.get_children():
		var box := child as CSGBox3D
		if child.name.begins_with("TrailCover"):
			cover_count += 1
		if box != null and box.use_collision:
			# Test actual boxes against the existing harvestable root positions.
			for resource: Node3D in _world.get_node("Resources").get_children():
				var local := box.to_local(resource.global_position)
				if absf(local.x) < box.size.x * 0.5 + 0.4 and absf(local.z) < box.size.z * 0.5 + 0.4:
					check(false, "resource clearance " + str(box.name) + "/" + str(resource.name))
		if child is ArenaJumpPad:
			pad_count += 1
			var player := _world.get_node("Player") as FpsController
			var origin: Vector3 = child.global_position
			player.set_spawn_transform(Transform3D(Basis.IDENTITY, origin + Vector3.UP * 0.2))
			var peak := origin.y
			for frame in 115:
				await physics_frame
				peak = maxf(peak, player.global_position.y)
			check(peak - origin.y > 3.2, "%s launches %.2f m" % [child.name, peak - origin.y])
	check(pad_count == 4, "four Arena lifts")
	check(cover_count >= 10, "%s trail covers" % cover_count)
	var spawn1: Vector3 = _world.get_node("Spawn").global_position + Vector3.UP * 1.6
	var spawn2 := spawn1 + Vector3.RIGHT * 3.0
	var screen := state.intersect_ray(PhysicsRayQueryParameters3D.create(spawn1, spawn2, 1))
	check(str(screen.get("collider")).contains("SpawnScreen"), "spawn screen interrupts direct sight")
	var tree := _world.get_node("Resources/timber_001") as PhysicalTimber
	var trunk := tree.global_position + Vector3.UP
	var bark := state.intersect_ray(PhysicsRayQueryParameters3D.create(trunk + Vector3.RIGHT, trunk, 1))
	check(str(bark.get("collider")).contains("StandingTrunk"), "world shot ray stops on bark")
	var floor_hit := state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(12, 14, 17), Vector3(12, -8, 17), 1))
	check(str(floor_hit.get("collider")).contains("Terrain3D"), "world shot ray stops on Terrain3D")
	await check_ramps()
	print("BLOCKOUT checks complete")
	if not DisplayServer.get_name() == "headless":
		await capture_views()
	quit(_fails)

func check_ramps() -> void:
	var player := _world.get_node("Player") as FpsController
	player.get_node("LocalInput").set_physics_process(false)
	for child in _blockout.get_children():
		var ramp := child as CSGBox3D
		if ramp == null or not ramp.name.contains("Ramp"):
			continue
		var forward := -ramp.global_basis.z
		var lower := ramp.global_position - forward * (ramp.size.z * 0.5 - 0.55)
		var upper := ramp.global_position + forward * (ramp.size.z * 0.5 - 0.25)
		var yaw := atan2(-forward.x, -forward.z)
		player.set_spawn_transform(Transform3D(Basis(Vector3.UP, yaw), lower + Vector3.UP * 0.25))
		var reached := false
		for frame in 310:
			player.set_move_intent(Vector2(0, -1), false, false)
			await physics_frame
			if player.global_position.y >= upper.y - 0.15 and player.global_position.distance_to(upper) < 1.15:
				reached = true
				break
		player.set_move_intent(Vector2.ZERO, false, false)
		check(reached, str(ramp.name) + " traversable on foot")

func capture_views() -> void:
	var camera := Camera3D.new()
	_world.add_child(camera)
	camera.make_current()
	var terrain := _world.get_node("Terrain3D")
	terrain.call("set_camera", camera)
	terrain.call("set_clipmap_target", camera)
	var views := {
		"depot": [Vector3(50, 23, -38), Vector3(36, 8, -18)],
		"clearing": [Vector3(17, 15, 24), Vector3(35, 1.1, 41)],
		"elevated": [Vector3(-10, 10, 32), Vector3(-21, 0, 46)],
		"overlook": [Vector3(85, 16, 29), Vector3(72, 5.5, 39)]
	}
	for view in views:
		camera.global_position = views[view][0]
		camera.look_at(views[view][1])
		for frame in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/worldlab-blockout-%s.png" % [OS.get_cmdline_user_args()[0], view]
		check(root.get_texture().get_image().save_png(path) == OK, "capture " + view)

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		_fails += 1
