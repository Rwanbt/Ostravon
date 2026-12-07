extends SceneTree

const PLAYER_SCENE: String = "res://player/fps_player.tscn"
const BINDINGS: Dictionary[StringName, Array] = {
	# Physical positions: Z and Q on AZERTY, W and A on QWERTY.
	&"move_forward": [KEY_W],
	&"move_backward": [KEY_S],
	&"move_left": [KEY_A],
	&"move_right": [KEY_D],
	&"sprint": [KEY_SHIFT],
	&"jump": [KEY_SPACE],
	&"crouch": [KEY_C],
	&"release_mouse": [KEY_ESCAPE],
}

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(45.0).timeout.connect(_timeout)
	# Isolate the suite from the player's real F1 settings file.
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING,
		"user://__controller_test_settings.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(
		"user://__controller_test_settings.json"))
	var packed := load(PLAYER_SCENE) as PackedScene
	if not _expect(packed != null, "Reusable player scene loads"):
		quit(1)
		return
	var standalone := packed.instantiate() as FpsController
	if not _expect(standalone != null, "Reusable player scene instantiates a CharacterBody3D"):
		quit(1)
		return
	root.add_child(standalone)
	_expect(_capsule(standalone) != null, "Player uses a capsule")
	_expect(is_equal_approx(standalone.first_person_camera.fov, 75.0), "Camera FOV is 75 degrees")
	standalone.free()

	_check_bindings()
	var main_scene: String = "res://labs/movement_lab/movement_lab.tscn"
	if not _expect(change_scene_to_file(main_scene) == OK, "Movement Lab loads"):
		quit(1)
		return
	await scene_changed

	var lab := current_scene
	var player := lab.get_node_or_null("Player") as FpsController
	if not _expect(player != null, "Movement Lab instantiates the FPS player"):
		quit(1)
		return
	var spawn := lab.get_node("Zones/Spawn/PlayerSpawn") as Marker3D
	var overview := lab.get_node("OverviewCamera") as Camera3D
	_expect(player.global_position.distance_to(spawn.global_position) < 0.01,
		"Player appears at PlayerSpawn")
	_expect(root.get_camera_3d() == player.first_person_camera and not overview.is_current(),
		"First-person camera takes over from overview")
	await _frames(20)
	_expect(player.is_on_floor(), "Player lands on the Movement Lab terrain")

	await _check_mouse_controls(player)
	await _check_movement(player)
	await _check_air_control(player)
	await _check_crouch(player)
	await _check_low_passage(player)
	await _check_stairs(player)
	await _check_stairs_low_acceleration(player)
	await _check_ramp_and_corridor(player)
	await _check_respawn(player, spawn.global_transform)
	print("FPS controller: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_bindings() -> void:
	for action: StringName in BINDINGS:
		var actual: Array[Key] = []
		if InputMap.has_action(action):
			for event in InputMap.action_get_events(action):
				if event is InputEventKey:
					actual.append(event.physical_keycode)
		if action == &"crouch":
			_expect(actual == [KEY_C], "InputMap crouch uses C exclusively")
			continue
		for expected: Key in BINDINGS[action]:
			_expect(actual.has(expected), "InputMap %s includes %s" %
				[action, OS.get_keycode_string(expected)])


func _check_mouse_controls(player: FpsController) -> void:
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	Input.parse_input_event(escape)
	await _frames(2)
	var start := player.global_position
	Input.action_press(&"move_right")
	await _frames(12)
	Input.action_release(&"move_right")
	_expect(player.global_position.distance_to(start) < 0.02,
		"Escape releases control and stops movement input")
	var pause: Array[Node] = current_scene.find_children("*", "PauseMenu", true, false)
	_expect(pause.size() == 1 and (pause[0] as PauseMenu).is_open(), "Escape opens the pause menu")

	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = root.get_visible_rect().get_center()
	Input.parse_input_event(click)
	await _frames(2)
	var controls := player.get_node("LocalInput") as LocalFpsInput
	_expect(not controls.is_captured(), "A click during the pause neither resumes nor fires")
	Input.parse_input_event(escape)
	await _frames(2)
	_expect(controls.is_captured() and not (pause[0] as PauseMenu).is_open(), "Escape again resumes the game")
	var mouse := InputEventMouseMotion.new()
	mouse.screen_relative = Vector2(50.0, -25.0)
	Input.parse_input_event(mouse)
	await _frames(2)
	_expect(player.rotation.y < -0.02 and player.first_person_camera.global_rotation.x > 0.01,
		"Resuming restores yaw and pitch from mouse motion")
	player.respawn()
	await _frames(8)


func _check_movement(player: FpsController) -> void:
	var start := player.global_position
	Input.action_press(&"move_forward")
	await _frames(3)
	_expect(player.horizontal_speed > 0.0 and player.horizontal_speed < player.walk_speed,
		"Movement accelerates progressively")
	await _frames(20)
	_expect(player.global_position.z < start.z - 1.0, "Forward input moves the player")
	_expect(absf(player.horizontal_speed - player.walk_speed) < 0.1, "Walking reaches 4.5 m/s")

	Input.action_press(&"sprint")
	await _frames(20)
	_expect(absf(player.horizontal_speed - player.sprint_speed) < 0.1, "Sprint reaches 7.5 m/s")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(3)
	_expect(player.horizontal_speed > 0.0 and player.horizontal_speed < player.sprint_speed,
		"Released movement decelerates progressively")
	await _frames(30)
	_expect(player.horizontal_speed < 0.05, "Player comes to rest")

	var ground := player.global_position.y
	Input.action_press(&"jump")
	await _frames(2)
	Input.action_release(&"jump")
	_expect(player.velocity.y > 0.0 and not player.is_on_floor(),
		"Jump leaves the floor with upward velocity")
	await _frames(10)
	_expect(player.global_position.y > ground + 0.4, "Jump raises the player")
	await _frames(60)
	_expect(player.is_on_floor(), "Gravity returns the player to the floor")


func _check_air_control(player: FpsController) -> void:
	player.air_control = 0.0
	Input.action_press(&"jump")
	await _frames(2)
	Input.action_release(&"jump")
	Input.action_press(&"move_right")
	await _frames(8)
	_expect(not player.is_on_floor() and player.horizontal_speed < 0.05,
		"Zero air control prevents horizontal acceleration in flight")
	player.air_control = 0.35
	await _frames(12)
	_expect(not player.is_on_floor() and player.horizontal_speed > 0.5,
		"Configured air control accelerates the player in flight")
	Input.action_release(&"move_right")
	await _frames(60)


func _check_crouch(player: FpsController) -> void:
	var capsule := _capsule(player)
	var ground := player.global_position.y
	Input.action_press(&"crouch")
	await _frames(4)
	_expect(capsule.height < player.standing_height and capsule.height > player.crouching_height,
		"Crouch changes the capsule progressively")
	await _frames(16)
	_expect(absf(capsule.height - 1.1) < 0.01, "Crouch reaches a 1.10 m capsule")
	_expect(absf(player.global_position.y - ground) < 0.02, "Crouch keeps the feet at floor level")
	Input.action_release(&"crouch")
	await _frames(20)
	_expect(absf(capsule.height - 1.8) < 0.01, "Player stands to 1.80 m in open space")


func _check_low_passage(player: FpsController) -> void:
	player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(28.25, 0.05, 35.5)))
	Input.action_press(&"crouch")
	await _frames(20)
	Input.action_press(&"move_forward")
	await _frames(92)
	Input.action_release(&"move_forward")
	Input.action_release(&"crouch")
	await _frames(24)
	_expect(player.global_position.z > 28.0 and player.global_position.z < 34.0,
		"Crouched movement enters the existing low passage")
	_expect(_capsule(player).height <= 1.11, "Low ceiling prevents standing")
	Input.action_press(&"move_forward")
	await _frames(150)
	Input.action_release(&"move_forward")
	_expect(player.global_position.z < 27.5 and _capsule(player).height > 1.79,
		"Player can leave the passage and stand again")


func _check_stairs(player: FpsController) -> void:
	player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-4.0, 0.05, -26.4)))
	await _frames(12)
	var highest := player.global_position.y
	Input.action_press(&"move_backward")
	for frame in range(60):
		await physics_frame
		highest = maxf(highest, player.global_position.y)
	Input.action_release(&"move_backward")
	_expect(highest > 0.70, "Player walks up the low staircase (peak %.2f m)" % highest)
	player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-33.0, 0.05, 2.5)))
	await _frames(12)
	Input.action_press(&"move_backward")
	await _frames(45)
	Input.action_release(&"move_backward")
	_expect(player.global_position.y < 0.1 and player.global_position.z < 5.0,
		"Step support does not climb the 0.50 m obstacle")


func _check_stairs_low_acceleration(player: FpsController) -> void:
	# Regression for the Réaliste stall: 11 m/s² of acceleration and 0.18 air
	# control used to lose all horizontal speed at the riser and never recover.
	var walk_speed := player.walk_speed
	var acceleration := player.acceleration
	var air_control := player.air_control
	player.walk_speed = 3.6
	player.acceleration = 11.0
	player.air_control = 0.18
	var low := await _climb_stairs(player, Vector3(-4.0, 0.05, -26.6))
	var high := await _climb_stairs(player, Vector3(1.0, 0.05, -26.6))
	player.walk_speed = walk_speed
	player.acceleration = acceleration
	player.air_control = air_control
	_expect(low > 0.70, "Low acceleration climbs the low staircase (peak %.2f m)" % low)
	_expect(high > 1.10, "Low acceleration climbs the high staircase (peak %.2f m)" % high)


func _climb_stairs(player: FpsController, position: Vector3) -> float:
	player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	await _frames(12)
	var highest := player.global_position.y
	Input.action_press(&"move_backward")
	for frame in range(120):
		await physics_frame
		highest = maxf(highest, player.global_position.y)
	Input.action_release(&"move_backward")
	await _frames(8)
	return highest


func _check_ramp_and_corridor(player: FpsController) -> void:
	player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(30.5, 0.05, -23.25)))
	await _frames(12)
	var highest := player.global_position.y
	Input.action_press(&"move_right")
	for frame in range(125):
		await physics_frame
		highest = maxf(highest, player.global_position.y)
	Input.action_release(&"move_right")
	_expect(highest > 3.0, "Player climbs the 30 degree ramp (peak %.2f m)" % highest)

	player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(27.625, 0.05, 13.0)))
	await _frames(12)
	Input.action_press(&"move_forward")
	await _frames(170)
	Input.action_release(&"move_forward")
	_expect(player.global_position.z < 2.0, "Player traverses the 0.90 m corridor")


func _check_respawn(player: FpsController, spawn: Transform3D) -> void:
	player.set_spawn_transform(spawn)
	player.global_position = Vector3(55.0, -0.5, 0.0)
	await _frames(30)
	_expect(player.global_position.y < -1.0, "Player falls outside the terrain")
	await _frames(110)
	_expect(player.global_position.distance_to(spawn.origin) < 0.1 and player.is_on_floor(),
		"Falling below the limit respawns the player at PlayerSpawn")


func _capsule(player: FpsController) -> CapsuleShape3D:
	var collision := player.get_node("Capsule") as CollisionShape3D
	return collision.shape as CapsuleShape3D


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)
	return condition


func _timeout() -> void:
	printerr("FAIL: FPS controller suite exceeded its time limit.")
	quit(1)
