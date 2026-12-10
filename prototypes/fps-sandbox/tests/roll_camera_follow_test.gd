extends SceneTree

## The first-person camera tracks the real skeleton head and the frozen tumble
## axis. Comfort preserves the same head height while keeping the horizon level.
## These are real controller rolls; the aim vector must stay owned by the pivot.

const LAB_SCENE: String = "res://labs/movement_lab/movement_lab.tscn"
const SETTINGS_PATH: String = "user://__roll_camera_follow_test.json"
const SPAWN := Vector3(-30.0, 0.05, -25.0)
const MAX_ROLL_TICKS: int = 70
const TICK: float = 1.0 / 60.0
const LEAN_REACH: float = 0.25
const LEAN_ANGLE: float = PI / 12.0
const CASES: Array[Dictionary] = [
	{"name": "first-person right", "view": FpsPresentation.CameraView.FIRST_PERSON,
		"action": &"move_right", "immersive": true},
	{"name": "true-first-person backward", "view": FpsPresentation.CameraView.TRUE_FIRST_PERSON,
		"action": &"move_backward", "immersive": true},
	{"name": "comfort first-person forward", "view": FpsPresentation.CameraView.FIRST_PERSON,
		"action": &"move_forward", "immersive": false},
	{"name": "comfort true-first-person left", "view": FpsPresentation.CameraView.TRUE_FIRST_PERSON,
		"action": &"move_left", "immersive": false},
]

var _player: FpsController
var _camera: FpsCameraEffects
var _visual: CharacterVisual
var _presentation: FpsPresentation
var _weapon: GunplayWeapon
var _pivot: Node3D
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(90.0).timeout.connect(_timeout)
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	InputBindings.restore_defaults()
	if change_scene_to_file(LAB_SCENE) != OK:
		printerr("FAIL: Movement Lab loads")
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_camera = _player.first_person_camera as FpsCameraEffects
	_visual = _player.get_node("CharacterVisual") as CharacterVisual
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_pivot = _player.get_node("ViewPivot") as Node3D
	_weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	await _frames(8)
	for scenario in CASES:
		await _check_scenario(scenario)
	await _check_upper_body_lean()
	await _check_replica_lean()
	print("Roll camera follow: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_scenario(scenario: Dictionary) -> void:
	var label: String = scenario.name
	var action: StringName = scenario.action
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, SPAWN))
	_presentation.set_camera_view(scenario.view)
	_camera.set_immersive_roll_enabled(scenario.immersive)
	var pitched_view := label == "true-first-person backward"
	if pitched_view:
		_player.apply_look(0.0, deg_to_rad(65.0))
	await _frames(16)
	var start_aim := _weapon.aim_direction()
	var ready := 0
	while not _player.can_dodge_roll() and ready < 100:
		await physics_frame
		ready += 1
	Input.action_press(action)
	await _frames(4)
	_player.request_dodge_roll()
	var started := false
	for tick in 20:
		await physics_frame
		if _player.is_dodge_rolling():
			started = true
			break
	_expect(started, "%s begins a controller-driven roll" % label)
	if not started:
		Input.action_release(action)
		return
	var min_head := INF
	var max_head := -INF
	var near_mid := false
	var valid_orientation := false
	var accurate_height := false
	var safe_height := true
	var stable_aim := true
	var largest_orientation_error := 0.0
	var look_changed := false
	var aim_follows_look := false
	for tick in MAX_ROLL_TICKS:
		if not _player.is_dodge_rolling():
			break
		await physics_frame
		var angle := _visual.get_roll_rotation()
		var head_y := _visual.get_head_global_position().y - _player.global_position.y
		var camera_y := _camera.global_position.y - _player.global_position.y
		min_head = minf(min_head, head_y)
		max_head = maxf(max_head, head_y)
		safe_height = safe_height and camera_y >= 0.14 and camera_y <= 1.70
		stable_aim = stable_aim and _weapon.aim_direction().distance_to(start_aim) < 0.001
		if pitched_view and not look_changed and _player.get_roll_progress() > 0.45:
			_player.apply_look(deg_to_rad(18.0), deg_to_rad(-12.0))
			var changed_aim := _weapon.aim_direction()
			aim_follows_look = changed_aim.distance_to(start_aim) > 0.10
			start_aim = changed_aim
			look_changed = true
		if absf(angle) > 0.20 and absf(angle) < TAU - 0.20:
			var expected_basis := Basis(_visual.get_roll_axis(), angle) * _pivot.global_basis \
				if scenario.immersive else _pivot.global_basis
			largest_orientation_error = maxf(largest_orientation_error,
				expected_basis.get_rotation_quaternion().angle_to(
					_camera.global_basis.get_rotation_quaternion()))
		if absf(absf(angle) - PI) < 0.30:
			near_mid = true
			var expected_up := (Basis(_visual.get_roll_axis(), angle) * _pivot.global_basis).y
			var actual_up := _camera.global_basis.y
			var desired_head := clampf(head_y, 0.16, 1.64)
			valid_orientation = actual_up.distance_to(
				expected_up if scenario.immersive else _pivot.global_basis.y) < 0.35
			accurate_height = absf(camera_y - desired_head) < 0.20
	Input.action_release(action)
	_expect(near_mid, "%s reaches the inverted body midpoint" % label)
	_expect(max_head - min_head > 0.50,
		"%s updates the actual Head bone (range %.2f m)" % [label, max_head - min_head])
	_expect(valid_orientation, "%s uses the requested roll orientation" % label)
	_expect(largest_orientation_error < 0.65,
		"%s tracks the complete turn continuously (max %.2f rad)" %
		[label, largest_orientation_error])
	_expect(accurate_height, "%s tracks the posed head, even with hidden skin" % label)
	_expect(safe_height, "%s keeps camera height within the collision envelope" % label)
	_expect(stable_aim, "%s never rotates the gameplay aim vector" % label)
	if pitched_view:
		_expect(look_changed and aim_follows_look,
			"Mouse look stays responsive mid-roll without altering its frozen tumble axis")
	await _frames(20)
	_expect(absf(_camera.effects_offset.y) < 0.02
		and _camera.global_basis.y.dot(_pivot.global_basis.y) > 0.99,
		"%s restores a neutral eye and horizon after the roll" % label)


func _check_upper_body_lean() -> void:
	var scene := load("res://player/character_visual.tscn") as PackedScene
	var visual := scene.instantiate() as CharacterVisual
	current_scene.add_child(visual)
	await _frames(4)
	visual.set_view(CharacterVisual.View.FULL)
	visual.set_weapon_facing(true)
	var skeleton := visual.get_skeleton()
	var chest := skeleton.find_bone(&"spine_03")
	var leg := skeleton.find_bone(&"calf_l")
	var pelvis := skeleton.find_bone(&"pelvis")
	var cases: Array[Dictionary] = [
		{"name": "idle", "motion": CharacterVisual.Motion.GROUND, "velocity": Vector3.ZERO},
		{"name": "walking", "motion": CharacterVisual.Motion.GROUND,
			"velocity": Vector3.FORWARD * 4.5},
		{"name": "rotated strafe", "motion": CharacterVisual.Motion.GROUND,
			"velocity": Vector3.RIGHT * 4.5, "world_yaw": 0.65,
			"weapon_facing": false},
		{"name": "crouching", "motion": CharacterVisual.Motion.CROUCH,
			"velocity": Vector3.ZERO},
	]
	for pose: Dictionary in cases:
		visual.rotation.y = float(pose.get("world_yaw", 0.0))
		visual.set_weapon_facing(bool(pose.get("weapon_facing", true)))
		visual.set_lean_pose(0.0, 0.0)
		for sample in 20:
			visual.present(pose.motion, pose.velocity, false, 0.0, TICK)
		var forward := -visual.global_basis.z
		var right := visual.global_basis.x
		for direction in [1.0, -1.0]:
			# Every comparison uses the same authored animation frame. A locomotion
			# cycle may move the head between frames even with lean unchanged.
			visual.set_lean_pose(0.0, 0.0)
			visual.present(pose.motion, pose.velocity, false, 0.0, 0.0)
			var rest_head := visual.get_head_global_position()
			var rest_leg := skeleton.get_bone_global_pose(leg)
			var rest_pelvis := skeleton.get_bone_global_pose(pelvis)
			var rest_chest := skeleton.get_bone_pose_rotation(chest)
			visual.set_lean_pose(LEAN_ANGLE * direction, LEAN_REACH * direction)
			visual.present(pose.motion, pose.velocity, false, 0.0, 0.0)
			var delta := visual.get_head_global_position() - rest_head
			var signed_reach := delta.dot(right)
			_expect(absf(signed_reach - LEAN_REACH * direction) < 0.012,
				"%s %s: Head moves exactly with the authoritative %.2f m reach (%.3f m)" %
				[pose.name, "right" if direction > 0.0 else "left", LEAN_REACH, signed_reach])
			_expect(absf(delta.dot(forward)) < 0.012,
				"%s: Head adds no unintended forward drift (%.3f m)" %
				[pose.name, delta.dot(forward)])
			_expect(skeleton.get_bone_global_pose(leg).is_equal_approx(rest_leg)
				and skeleton.get_bone_global_pose(pelvis).is_equal_approx(rest_pelvis),
				"%s: Head lean leaves pelvis and lower body planted" % pose.name)
			var leaned_chest := skeleton.get_bone_pose_rotation(chest)
			_expect(rest_chest.angle_to(leaned_chest) > 0.09,
				"%s: Head lean visibly bends the upper spine" % pose.name)
			for sample in 10:
				visual.present(pose.motion, pose.velocity, false, 0.0, 0.0)
			_expect(visual.get_head_global_position().distance_to(rest_head + delta) < 0.002
				and leaned_chest.angle_to(skeleton.get_bone_pose_rotation(chest)) < 0.002,
				"%s: Repeated presentation never accumulates bone offsets" % pose.name)
			visual.set_lean_pose(0.0, 0.0)
			visual.present(pose.motion, pose.velocity, false, 0.0, 0.0)
			_expect(visual.get_head_global_position().distance_to(rest_head) < 0.002,
				"%s: Releasing lean returns the posed head to neutral" % pose.name)
		# This also exercises real clock advancement through walk and crouch clips.
		# A residual offset left in the skeleton would accumulate over these ticks.
		var max_reach_error := 0.0
		var max_leg_drift := 0.0
		for frame in 20:
			visual.set_lean_pose(0.0, 0.0)
			visual.present(pose.motion, pose.velocity, false, 0.0, TICK)
			var authored_head := visual.get_head_global_position()
			var authored_leg := skeleton.get_bone_global_pose(leg)
			visual.set_lean_pose(LEAN_ANGLE * 0.6, LEAN_REACH * 0.6)
			visual.present(pose.motion, pose.velocity, false, 0.0, 0.0)
			var actual_delta := visual.get_head_global_position() - authored_head
			max_reach_error = maxf(max_reach_error,
				absf(actual_delta.dot(right) - LEAN_REACH * 0.6))
			max_leg_drift = maxf(max_leg_drift,
				skeleton.get_bone_global_pose(leg).origin.distance_to(authored_leg.origin))
		visual.set_lean_pose(0.0, 0.0)
		visual.present(pose.motion, pose.velocity, false, 0.0, 0.0)
		_expect(max_reach_error < 0.012 and max_leg_drift < 0.002,
			"%s: Animated frames preserve intermediate 0.15 m reach and planted legs (error %.4f m)" %
			[pose.name, max_reach_error])
	visual.queue_free()


func _check_replica_lean() -> void:
	var scene := load("res://player/fps_player.tscn") as PackedScene
	var replica := scene.instantiate() as FpsController
	current_scene.add_child(replica)
	await _frames(4)
	replica.set_physics_process(false)
	var presentation := replica.get_node("Presentation") as FpsPresentation
	presentation.configure_network(true, true)
	var visual := replica.get_node("CharacterVisual") as CharacterVisual
	visual.set_view(CharacterVisual.View.FULL)
	var weapon := replica.get_node("GunplayWeapon") as GunplayWeapon
	var cases: Array[Dictionary] = [
		{"name": "idle", "state": FpsController.State.IDLE, "velocity": Vector3.ZERO},
		{"name": "walking", "state": FpsController.State.WALKING,
			"velocity": Vector3.FORWARD * 4.5},
		{"name": "crouching", "state": FpsController.State.CROUCHED,
			"velocity": Vector3.ZERO},
	]
	for scenario: Dictionary in cases:
		replica.lean.amount = 0.0
		for sample in 20:
			presentation.present_replica(scenario.state, scenario.velocity, TICK)
		presentation.present_replica(scenario.state, scenario.velocity, 0.0)
		var rest_head := visual.get_head_global_position()
		var aim := weapon.aim_direction()
		for amount in [0.4, 1.0, -1.0]:
			replica.lean.amount = amount
			presentation.present_replica(scenario.state, scenario.velocity, 0.0)
			var head_delta := visual.get_head_global_position() - rest_head
			var actual_reach := head_delta.dot(replica.global_basis.x)
			_expect(absf(actual_reach - LEAN_REACH * amount) < 0.012,
				"Replica %s: interpolated lean %.1f reaches %.3f m (%.3f m)" %
				[scenario.name, amount, LEAN_REACH * amount, actual_reach])
			_expect(weapon.aim_direction().distance_to(aim) < 0.001,
				"Replica %s: cosmetic skeleton lean leaves aim stable" % scenario.name)
		replica.lean.amount = 0.0
		presentation.present_replica(scenario.state, scenario.velocity, 0.0)
		_expect(visual.get_head_global_position().distance_to(rest_head) < 0.002,
			"Replica %s: returning from lean restores the head" % scenario.name)
	replica.queue_free()


func _frames(count: int) -> void:
	for tick in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _timeout() -> void:
	printerr("FAIL: Roll camera follow timed out")
	quit(1)
