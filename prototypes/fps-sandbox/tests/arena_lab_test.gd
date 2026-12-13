extends SceneTree

const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")

var _player: FpsController
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := ARENA.instantiate() as Node3D
	root.add_child(arena)
	if OS.get_cmdline_user_args().has("--arena-material-review"):
		var live := arena as ArenaLab
		_expect(live.set_candidate_materials_enabled(true) and live.candidate_materials_report()["mapped_surface_count"] == 34,
			"Local candidate materials enabled for gameplay regression")
	_player = arena.get_node("Player") as FpsController
	await _frames(12)
	var spawns := get_nodes_in_group(&"arena_spawn")
	_expect(spawns.size() == 2, "Two scene-owned spawn markers can be discovered")
	var west := arena.get_node("Spawns/West") as Marker3D
	var east := arena.get_node("Spawns/East") as Marker3D
	_expect(_player.is_on_floor() and _player.global_position.distance_to(west.position) < 0.1
		and root.get_camera_3d() == _player.first_person_camera, "Solo launches at west spawn in FPS")
	await _check_geometry(west, east)
	await _check_weapon()
	for marker: Marker3D in [west, east]:
		await _check_routes(marker)
	await _check_slide(west)
	await _check_pad_travel(west)
	await _check_jump_and_vault()
	await _check_lifts()
	await _check_roof_cover_routes()
	print("Arena Lab: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_lifts() -> void:
	var pads := get_nodes_in_group(ArenaJumpPad.GROUP)
	_expect(pads.size() == 4, "Four reusable lift pads are present")
	if pads.is_empty():
		return
	var pad := pads[0] as ArenaJumpPad
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, pad.global_position + Vector3.UP * 0.04))
	var peak := 0.0
	for frame in range(120):
		await physics_frame
		peak = maxf(peak, _player.global_position.y)
	_expect(peak >= 4.0, "A lift raises the player %.2f m above the arena" % peak)
	_expect(_player.global_position.distance_to(pad.global_position) > 1.0, "The pad transfers horizontal momentum")
	var snapshot := _player.capture_network_motion()
	_player.restore_network_motion(snapshot)
	_expect(_player.capture_network_motion()[FpsController.MotionField.JUMP_PAD] == snapshot[FpsController.MotionField.JUMP_PAD],
		"Movement snapshots preserve pad contact and cooldown")


func _check_roof_cover_routes() -> void:
	_player.get_node("LocalInput").set_physics_process(false)
	for origin: float in [0.25, 3.45]:
		for side: float in [-1.0, 1.0]:
			var yaw := side * PI * 0.5
			_player.set_spawn_transform(Transform3D(Basis(Vector3.UP, yaw), Vector3(side * origin, 3.22, 0)))
			for frame in range(64):
				_player.set_network_intent(Vector2.RIGHT, yaw, 0.0, false, false, false)
				await physics_frame
			var point := _player.global_position
			var collision := _player.get_last_slide_collision()
			var rail := &"SouthRoofRail" if side < 0.0 else &"NorthRoofRail"
			_expect(point.y > 3.08 and absf(point.z) >= 3.10 and absf(point.z) <= 3.55
				and collision != null and collision.get_collider().name == rail,
				"The runway at x=%.2f reaches %s at z=%.2f" % [side * origin, rail, point.z])
	_player.set_network_intent(Vector2.ZERO, 0.0, 0.0, false, false, false)
	_player.get_node("LocalInput").set_physics_process(true)


func _check_geometry(west: Marker3D, east: Marker3D) -> void:
	await physics_frame
	var offset := Vector3.UP * 1.6
	var west_eye := west.global_position + offset
	var east_eye := east.global_position + offset
	var west_hit := _ray(west_eye, east_eye)
	var east_hit := _ray(east_eye, west_eye)
	_expect(not west_hit.is_empty() and not east_hit.is_empty()
		and is_equal_approx(west_eye.distance_to(west_hit.position), east_eye.distance_to(east_hit.position)),
		"Both spawn-to-spawn rays encounter cover at matching distances")
	var walls := 0
	for direction: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var origin := Vector3.UP * 3.0 + direction * 13.0
		var hit := _ray(origin, origin + direction * 11.0)
		var expected := 6.5 if direction.x != 0.0 else 1.5
		if not hit.is_empty() and absf(origin.distance_to(hit.position) - expected) < 0.05:
			walls += 1
	_expect(walls == 4, "All four bounds collide at the expected distances")


func _check_weapon() -> void:
	var weapon := _player.get_node("GunplayWeapon") as GunplayWeapon
	weapon.set_equipped(true)
	weapon.aim_requested = true
	# The first equip is a draw: wait for the weapon to be up and aimed, or both
	# the aim and the trigger checks would measure the raise instead.
	var waited := 0
	while (weapon.is_drawing() or weapon.handling.aim_fraction <= 0.85) and waited < 120:
		await physics_frame
		waited += 1
	_expect(weapon.handling.aim_fraction > 0.85, "The existing pistol reaches ADS in Arena Lab")
	var impacts: Array[Dictionary] = []
	weapon.fired.connect(func(result: Dictionary): impacts.append(result), CONNECT_ONE_SHOT)
	weapon.set_trigger(true)
	await _frames(3)
	weapon.set_trigger(false)
	var impact: Dictionary = impacts.front() if not impacts.is_empty() else {}
	var point: Vector3 = impact.get("position", Vector3.ZERO)
	_expect(weapon.shots == 1 and impact.get("blocked", false)
		and absf(point.x + 14.05) < 0.04, "A live shot hits the visible spawn screen")
	weapon.set_equipped(false)


func _check_routes(marker: Marker3D) -> void:
	var side := signf(marker.position.x)
	var name_prefix := String(marker.name)
	_player.set_spawn_transform(marker.global_transform)
	await _frames(10)
	var route := await _walk_route([
		Vector2(16.8, 1.65) * side, Vector2(11.0, 1.65) * side,
		Vector2(11.0, 12.85) * side, Vector2(0, 12.85) * side,
		Vector2(0, 0) * side, Vector2(0, -6.0) * side,
	])
	_expect(route, "%s spawn reaches its side lane and crosses the warehouse" % name_prefix)
	_player.set_spawn_transform(marker.global_transform)
	await _frames(10)
	var roof := await _walk_route([
		Vector2(16.8, 0) * side, Vector2(11.5, 0) * side, Vector2(1.0, 0) * side,
	])
	_expect(roof and _player.is_on_floor() and absf(_player.position.y - 3.2) < 0.06,
		"%s ramp is walkable all the way onto the 3.2 m deck" % name_prefix)


func _check_slide(marker: Marker3D) -> void:
	_player.set_spawn_transform(marker.global_transform)
	_player.rotation.y = PI
	await _frames(10)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(26)
	_press_crouch(true)
	await _frames(3)
	_expect(_player.get_movement_state() == FpsController.State.SLIDING,
		"C initiates a sprint slide on the spawn exit")
	_press_crouch(false)
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")


## A lift is a floor contact, not a walking-only trigger: the two travel postures
## that cross a pad column on the ground — a crouched low roll and a sprint slide
## — must both launch, and each must hand the posture back so the next tick of its
## own velocity no longer overwrites the ballistic trajectory.
func _check_pad_travel(marker: Marker3D) -> void:
	var pads := get_nodes_in_group(ArenaJumpPad.GROUP)
	if pads.is_empty():
		return
	var pad := pads[0] as ArenaJumpPad
	await _check_roll_launch(pad, marker)
	await _check_slide_launch(pad, marker)


func _check_roll_launch(pad: ArenaJumpPad, marker: Marker3D) -> void:
	_player.set_spawn_transform(marker.global_transform)
	_player.rotation.y = PI
	await _frames(10)
	_press_crouch(true)
	await _frames(20)
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling() and not _player.is_dive_rolling(),
		"The crouched low roll stays in contact with the floor before the lift")
	_player.global_position = pad.global_position + Vector3.UP * 0.02
	await _frames(1)
	_expect(_player.velocity.y > 5.0,
		"A lift launches a rolling player (%.2f m/s)" % _player.velocity.y)
	_expect(not _player.is_dodge_rolling(),
		"The launch ends the roll instead of letting it rewrite the trajectory")
	_press_crouch(false)
	await _await_landed()


func _check_slide_launch(pad: ArenaJumpPad, marker: Marker3D) -> void:
	_player.set_spawn_transform(marker.global_transform)
	_player.rotation.y = PI
	await _frames(10)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(26)
	_press_crouch(true)
	await _frames(3)
	_expect(_player.get_posture() == FpsController.Posture.SLIDING,
		"The player is sliding before crossing the lift")
	_player.global_position = pad.global_position + Vector3.UP * 0.02
	await _frames(1)
	_expect(_player.velocity.y > 5.0,
		"A lift launches a sliding player (%.2f m/s)" % _player.velocity.y)
	_expect(_player.get_posture() == FpsController.Posture.UPRIGHT,
		"The launched slide hands control back to the ballistic path")
	_press_crouch(false)
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	await _await_landed()


func _await_landed() -> void:
	var waited := 0
	while not _player.is_on_floor() and waited < 240:
		await physics_frame
		waited += 1


func _press_crouch(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_C
	event.physical_keycode = KEY_C
	event.pressed = pressed
	Input.parse_input_event(event)


func _check_jump_and_vault() -> void:
	var basis := Basis(Vector3.UP, PI)
	_player.set_spawn_transform(Transform3D(basis, Vector3(0, 0.05, 12.5)))
	await _frames(8)
	Input.action_press(&"jump")
	await _frames(3)
	Input.action_release(&"jump")
	_expect(_player.get_movement_state() == FpsController.State.AIRBORNE,
		"The open side lane allows a normal jump")

	_player.set_spawn_transform(Transform3D(basis, Vector3(4, 0.05, -9.35)))
	await _frames(8)
	Input.action_press(&"move_forward")
	await _frames(7)
	Input.action_press(&"jump")
	await _frames(3)
	Input.action_release(&"jump")
	Input.action_release(&"move_forward")
	var vaulted := _player.get_movement_state() == FpsController.State.VAULTING
	await _frames(45)
	_expect(vaulted and _player.is_on_floor() and _player.position.z > -7.87,
		"The low courtyard obstacle supports a complete vault")


func _walk_route(points: Array[Vector2]) -> bool:
	for point in points:
		var reached := false
		Input.action_press(&"move_forward")
		for frame in range(230):
			var difference := point - Vector2(_player.position.x, _player.position.z)
			if difference.length() < 0.24:
				reached = true
				break
			_player.rotation.y = atan2(-difference.x, -difference.y)
			await physics_frame
		Input.action_release(&"move_forward")
		await _frames(14)
		if not reached:
			print("Route stalled at %s on the way to %s" % [_player.position, point])
			return false
	return true


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [_player.get_rid()])
	return _player.get_world_3d().direct_space_state.intersect_ray(query)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
