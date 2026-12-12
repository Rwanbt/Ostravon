extends SceneTree

var _session: ArenaNetworkSession
var _role := ""
var _fails := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(30).timeout.connect(func(): quit(2))
	var args := OS.get_cmdline_user_args()
	_role = args[args.size() - 1]
	var menu := (load("res://network/multiplayer_lab.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	_session = menu.get_node("Session") as ArenaNetworkSession
	var expect_world := not args.has("--expect-arena")
	if _role == "selector":
		var picker := menu.get("_map_field") as OptionButton
		var host := menu.get("_host_button") as Button
		check(picker.get_item_text(0) == "Arena PvP" and picker.get_item_text(1) == "Open World Lab",
			"existing menu exposes both map labels")
		for index in 2:
			picker.select(index)
			host.pressed.emit()
			var selected := _session.get("_arena") as Node3D
			check(selected != null and _session.world_lab_enabled == (index == 1),
				"host button starts selected map %d" % index)
			check(picker.disabled, "active session locks map selection")
			_session.disconnect_session()
		finish()
		return
	for frame in 600:
		if _session.players.size() == 2:
			break
		await physics_frame
	if _session.players.size() != 2:
		check(false, "two connected peers")
		finish()
		return
	var world := _session.get("_arena") as Node3D
	var terrain := world.get_node_or_null("Terrain3D")
	var scene_name := "world_lab_v02.tscn" if expect_world else "arena_lab.tscn"
	check(world.scene_file_path.ends_with(scene_name), "server selected " + scene_name)
	if expect_world:
		check(terrain != null and int(terrain.get("collision_mode")) == 3, "full terrain collision mode")
		check(world.has_node("StoneCollisions") and world.has_node("Vegetation"), "rocks and forest loaded")
		check(world.get_node("Resources").get_child_count() == 18, "same initial 18 resources")
		check(not world.has_node("MiningInventory"), "solo-only inventory disabled")
	else:
		check(world.has_node("Spawns/West") and world.has_node("Spawns/East"), "Arena spawns loaded")
	var users := {}
	for actor: ArenaNetworkAvatar in _session.players.values():
		users[actor.nickname] = actor
	check(users.has("Alpha") and users.has("Bravo"), "two named players instantiated")
	if not users.has("Alpha") or not users.has("Bravo"):
		finish()
		return
	var alpha: ArenaNetworkAvatar = users["Alpha"]
	var bravo: ArenaNetworkAvatar = users["Bravo"]
	var starts := [alpha.body.global_position, bravo.body.global_position]
	await frames(24)
	if _role != "server":
		var remote := bravo if _role == "alpha" else alpha
		check(remote.visual != null and remote.visual.is_visible_in_tree(), "remote character visible")
		var local := alpha if _role == "alpha" else bravo
		local.controls.set_capture(true)
		Input.action_press(&"move_forward")
		await frames(100)
		Input.action_release(&"move_forward")
	else:
		await frames(124)
	await frames(24)
	if not is_instance_valid(alpha) or not is_instance_valid(bravo):
		check(false, "both actors still present when measuring movement")
		finish()
		return
	var displacements := [alpha.body.global_position.distance_to(starts[0]),
		bravo.body.global_position.distance_to(starts[1])]
	print(_role, " displacements=", displacements)
	check(displacements[0] > 0.6 and displacements[1] > 0.6,
		"both players moved on this peer")
	for avatar: ArenaNetworkAvatar in [alpha, bravo]:
		var foot := avatar.body.global_position
		var floor_hit := world.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.2, foot - Vector3.UP * 0.5,
				1, [avatar.body.get_rid()]))
		check(not floor_hit.is_empty(), avatar.nickname + " stays by a walkable surface")
	if _role == "alpha":
		await frames(90)
		_session.disconnect_session()
	else:
		for frame in 360:
			if _session.players.size() == 1:
				break
			await physics_frame
		check(_session.is_running() and _session.players.size() == 1
			and is_instance_valid(bravo), "Bravo remains after Alpha disconnects")
		if _role == "bravo":
			var before := bravo.body.global_position
			Input.action_press(&"move_forward")
			await frames(90)
			Input.action_release(&"move_forward")
			check(bravo.body.global_position.distance_to(before) > 0.6,
				"remaining player can still move")
		else:
			await frames(120)
	finish()

func check(ok: bool, test: String) -> void:
	print(_role, " ", "PASS " if ok else "FAIL ", test)
	if not ok:
		_fails += 1

func frames(count: int) -> void:
	for frame in count:
		await physics_frame

func finish() -> void:
	if is_instance_valid(_session) and _session.is_running():
		_session.disconnect_session()
	quit(_fails)
