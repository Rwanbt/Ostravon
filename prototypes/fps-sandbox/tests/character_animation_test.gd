extends SceneTree

const SETTINGS_PATH: String = "user://__character_animation_test.json"
const TICK: float = 1.0 / 60.0

var _player: FpsController
var _visual: CharacterVisual
var _presentation: FpsPresentation
var _tree: AnimationTree
var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(45.0).timeout.connect(_timeout)
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	var store := MovementSettingsStore.new()
	store.clear()
	var scene: String = "res://labs/movement_lab/movement_lab.tscn"
	if change_scene_to_file(scene) != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_visual = _player.get_node("CharacterVisual") as CharacterVisual
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_tree = _visual.get_node("AnimationTree") as AnimationTree
	await _frames(18)

	_check_import()
	await _check_camera_switching()
	await _check_speed_and_facing()
	await _check_jump_transitions()
	await _check_ninja_jump()
	await _check_prone_playback()
	await _check_mantle_contact()
	_check_special_pose_selection()
	_benchmark()
	store.clear()
	print("Character animation: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_import() -> void:
	var skeleton := _visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var animation_player := _visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_expect(skeleton != null and skeleton.get_bone_count() == 65, "Imported model has the 65-bone rig")
	_expect(animation_player != null and _tree.active, "AnimationPlayer drives an active AnimationTree")
	var no_root_tracks := true
	for clip in CharacterVisual.CLIPS:
		var animation := animation_player.get_animation(clip)
		if animation == null:
			no_root_tracks = false
			continue
		for track in animation.get_track_count():
			no_root_tracks = no_root_tracks and not str(animation.track_get_path(track)).ends_with(":root")
	_expect(no_root_tracks and _tree.root_motion_track.is_empty(), "All selected animations resolve with root motion off")
	for clip in [CharacterVisual.PRONE_IDLE, CharacterVisual.CRAWL]:
		var cycle := animation_player.get_animation(clip)
		var matches := cycle.loop_mode == Animation.LOOP_LINEAR
		for track in cycle.get_track_count():
			var first: Variant = cycle.track_get_key_value(track, 0)
			var last: Variant = cycle.track_get_key_value(track, cycle.track_get_key_count(track) - 1)
			if first is Quaternion:
				matches = matches and absf(first.dot(last)) > 0.99999
			elif first is Vector3:
				matches = matches and first.distance_to(last) < 0.0001
		_expect(matches, "%s closes all its tracks at the loop seam" % clip)
	var lower := _mesh("LowerBody")
	var highest := 0.0
	for surface in lower.mesh.get_surface_count():
		var vertices: PackedVector3Array = lower.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = lower.mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX]
		for index in indices:
			highest = maxf(highest, vertices[index].y)
	_expect(highest > 0.7 and highest <= 1.291, "Body-only geometry omits upper torso and head")
	_expect(_mesh("Mannequin").get_node(_mesh("Mannequin").skeleton) == skeleton
		and lower.get_node(lower.skeleton) == skeleton, "Both views share one skeleton")
	_expect(_visual.get_requested_clip() == CharacterVisual.IDLE, "Standing requests Idle")
	_expect(not _mesh("Mannequin").visible and not lower.visible, "Default first person hides the body")


func _check_camera_switching() -> void:
	await _f2(false)
	_expect(_presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON
		and root.get_camera_3d().name == &"Camera", "F2 switches to the third person camera")
	_expect(_mesh("Mannequin").visible and not _mesh("LowerBody").visible,
		"Third person displays only the full humanoid")
	await _f2(false)
	_expect(_presentation.get_camera_view() == FpsPresentation.CameraView.FIRST_PERSON
		and root.get_camera_3d() == _player.first_person_camera, "F2 restores the original first person camera")
	await _f2(true)
	_expect(_presentation.get_camera_view() == FpsPresentation.CameraView.TRUE_FIRST_PERSON
		and root.get_camera_3d() == _player.first_person_camera, "Shift+F2 opts into the experimental body view")
	_expect(not _mesh("Mannequin").visible and _mesh("LowerBody").visible,
		"True first person cannot display the full head mesh")
	_visual.present(CharacterVisual.Motion.MANTLE, Vector3.ZERO, false, 0.62, TICK)
	_expect(not _mesh("LowerBody").visible, "True first person suppresses the body during unsafe poses")
	await _f2(true)
	_expect(_presentation.get_camera_view() == FpsPresentation.CameraView.FIRST_PERSON,
		"Shift+F2 exits the experimental body view")
	await _f2(false)


func _check_speed_and_facing() -> void:
	var skeleton := _visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var bone := skeleton.find_bone("thigh_l")
	Input.action_press(&"move_forward")
	await _frames(6)
	_expect(_visual.get_requested_clip() == CharacterVisual.WALK, "Low observed speed selects the walk cycle")
	await _frames(24)
	_expect(_visual.get_requested_clip() == CharacterVisual.JOG, "FPS walking pace uses the authored jog cadence")
	var pose := skeleton.get_bone_pose_rotation(bone)
	await _frames(6)
	_expect(pose.angle_to(skeleton.get_bone_pose_rotation(bone)) > 0.02,
		"AnimationTree changes a thigh bone pose while moving")
	_expect(absf(_visual.get_playback_rate() - _player.horizontal_speed / CharacterVisual.JOG_CADENCE) < 0.06,
		"Playback cadence follows measured, rather than requested, movement speed")
	_expect(str(_tree.get("parameters/Selector/current_state")) == str(CharacterVisual.JOG),
		"AnimationTree transitions from walk to jog")
	Input.action_press(&"sprint")
	await _frames(24)
	_expect(_visual.get_requested_clip() == CharacterVisual.SPRINT, "Sprint emits the separate sprint cycle")
	_expect(absf(_visual.get_playback_rate() - _player.horizontal_speed / CharacterVisual.SPRINT_CADENCE) < 0.06,
		"Sprint playback tracks physical speed")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(30)
	var player_yaw := _player.rotation.y
	Input.action_press(&"move_right")
	await _frames(24)
	var mesh_heading: float = _visual.get_node("Body").rotation.y
	_expect(absf(mesh_heading) > 0.6 and is_equal_approx(_player.rotation.y, player_yaw),
		"Strafe turns the fallback cycle, leaving the physical actor orientation unchanged")
	Input.action_release(&"move_right")
	await _frames(35)
	_expect(_visual.get_requested_clip() == CharacterVisual.IDLE, "Stopping blends back to Idle")


func _check_jump_transitions() -> void:
	Input.action_press(&"jump")
	await _frames(2)
	Input.action_release(&"jump")
	_expect(_visual.get_requested_clip() == CharacterVisual.TAKEOFF, "Physical jump selects takeoff")
	var saw_air := false
	var saw_fall := false
	var saw_land := false
	for frame in range(90):
		await physics_frame
		saw_air = saw_air or _visual.get_requested_clip() == CharacterVisual.AIRBORNE
		saw_fall = saw_fall or _visual.get_requested_clip() == CharacterVisual.FALL
		saw_land = saw_land or _visual.get_requested_clip() == CharacterVisual.LAND_SOFT
	_expect(saw_air and saw_land, "The jump transitions through airborne and landing clips")
	_expect(saw_fall, "Negative vertical velocity selects a separate falling pose")
	_expect(_visual.get_requested_clip() == CharacterVisual.IDLE, "Landing blend returns to ground idle")
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0.0, 4.0, 24.0)))
	var saw_hard := false
	for frame in range(100):
		await physics_frame
		saw_hard = saw_hard or _visual.get_requested_clip() == CharacterVisual.LAND
	_expect(saw_hard, "A faster fall chooses the stronger authored landing")


func _check_ninja_jump() -> void:
	var standard := await _measure_jump(CharacterVisual.JumpStyle.STANDARD)
	var key := InputEventKey.new()
	key.keycode = KEY_F3
	key.physical_keycode = KEY_F3
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(2)
	_expect(_visual.jump_style == CharacterVisual.JumpStyle.NINJA, "F3 enables the Ninja comparison")
	key.pressed = false
	Input.parse_input_event(key)
	var ninja := await _measure_jump(CharacterVisual.JumpStyle.NINJA)
	_expect(ninja.clips.has(CharacterVisual.NINJA_START) and ninja.clips.has(CharacterVisual.NINJA_AIR)
		and ninja.clips.has(CharacterVisual.NINJA_FALL) and ninja.clips.has(CharacterVisual.NINJA_LAND), "The alternate takeoff, air loop and landing play")
	_expect(absf(ninja.apex - standard.apex) < 0.001 and ninja.air_frames == standard.air_frames,
		"Both styles reach %.3f m with %d airborne ticks" % [standard.apex, standard.air_frames])
	_visual.jump_style = CharacterVisual.JumpStyle.STANDARD


func _measure_jump(style: CharacterVisual.JumpStyle) -> Dictionary:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 29)))
	await _frames(15)
	_visual.jump_style = style
	var origin := _player.global_position.y
	var apex := 0.0
	var air_frames := 0
	var clips: Array[StringName] = []
	_player.request_jump()
	for frame in range(75):
		await physics_frame
		apex = maxf(apex, _player.global_position.y - origin)
		if not _player.is_on_floor():
			air_frames += 1
		var clip := _visual.get_requested_clip()
		if not clips.has(clip):
			clips.append(clip)
	return {"apex": apex, "air_frames": air_frames, "clips": clips}


func _check_prone_playback() -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 29)))
	await _frames(18)
	Input.action_press(&"toggle_prone")
	await _frames(2)
	Input.action_release(&"toggle_prone")
	await _frames(12)
	_expect(_visual.get_requested_clip() == CharacterVisual.PRONE_ENTER
		and _player.get_visual_phase() > 0.15,
		"The lowering animation samples the physical posture transition")
	await _frames(22)
	var skeleton := _visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var head := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin)
	var pelvis := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("pelvis")).origin)
	_expect(_visual.get_requested_clip() == CharacterVisual.PRONE_IDLE
		and head.z < pelvis.z - 0.30 and head.y < _player.global_position.y + 0.45,
		"Ventral idle places the head low and forward")
	Input.action_press(&"move_forward")
	await _frames(28)
	_expect(_visual.get_requested_clip() == CharacterVisual.CRAWL
		and absf(_visual.get_playback_rate() - _player.horizontal_speed / CharacterVisual.CRAWL_CADENCE) < 0.08,
		"Retargeted crawl cadence tracks measured speed")
	Input.action_release(&"move_forward")
	Input.action_press(&"toggle_prone")
	await _frames(2)
	Input.action_release(&"toggle_prone")
	await _frames(12)
	_expect(_visual.get_requested_clip() == CharacterVisual.PRONE_EXIT
		and _player.get_visual_phase() < 0.90,
		"Rising samples its own authored clip with physics")
	await _frames(50)


func _check_mantle_contact() -> void:
	var skeleton := _visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var solvers: Array[MantleHandPlacement] = []
	for child: Node in skeleton.get_children():
		if child is MantleHandPlacement:
			solvers.append(child)
	if solvers.size() != 2:
		_expect(false, "Mantle has two independently weighted wrist solvers")
		return
	var distance := [INF, INF]
	skeleton.skeleton_updated.connect(func():
		for index in 2:
			var solver := solvers[index]
			if solver.influence < 0.10:
				continue
			var target := solver.get_node(solver.get_target_node(0)) as Node3D
			var wrist := skeleton.to_global(skeleton.get_bone_global_pose(solver.get_end_bone(0)).origin)
			distance[index] = minf(float(distance[index]), wrist.distance_to(target.global_position))
	)
	for platform_z: float in [18.0, 10.0]:
		distance[0] = INF
		distance[1] = INF
		_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(41.5, 0.05, platform_z + 4.0)))
		await _frames(15)
		Input.action_press(&"move_forward")
		for frame in range(90):
			if _player.global_position.z < platform_z + 1.65:
				break
			await physics_frame
		Input.action_press(&"jump")
		await _frames(2)
		Input.action_release(&"jump")
		Input.action_release(&"move_forward")
		var progressed := _player.get_visual_phase()
		await _frames(10)
		var expected := CharacterVisual.MANTLE if platform_z == 18.0 else CharacterVisual.MANTLE_HIGH
		_expect(_visual.get_requested_clip() == expected
			and _player.get_visual_phase() > progressed,
			"Mantle animation advances with the real traversal phase")
		await _frames(48)
		_expect(not solvers[0].active and not solvers[1].active and _player.is_on_floor(),
			"Wrist correction releases as grounded control resumes")
		var nearest := minf(distance[0], distance[1])
		var farthest := maxf(distance[0], distance[1])
		_expect(nearest < 0.14 and (platform_z == 18.0 or farthest < 0.14),
			"Mantle at z=%.1f uses reachable wrists (left %.3f m, right %.3f m)" %
			[platform_z, distance[0], distance[1]])


func _check_special_pose_selection() -> void:
	_visual.present(CharacterVisual.Motion.CROUCH, Vector3.ZERO, false, 0.0, TICK)
	_expect(_visual.get_requested_clip() == CharacterVisual.CROUCH_IDLE, "Crouched idle has an authored clip")
	_visual.present(CharacterVisual.Motion.CROUCH, Vector3.FORWARD, false, 0.0, TICK)
	_expect(_visual.get_requested_clip() == CharacterVisual.CROUCH_MOVE, "Crouched movement selects its authored cycle")
	_visual.present(CharacterVisual.Motion.SLIDE, Vector3.FORWARD * 5.0, false, 1.5, TICK)
	_expect(_visual.get_requested_clip() == CharacterVisual.SLIDE_START, "Slide starts with its authored entry")
	for frame in range(12):
		_visual.present(CharacterVisual.Motion.SLIDE, Vector3.FORWARD * 4.0, false, 1.5, TICK)
	_expect(_visual.get_requested_clip() == CharacterVisual.SLIDE_LOOP, "Slide transitions to the loop")
	_visual.present(CharacterVisual.Motion.GROUND, Vector3.ZERO, false, 0.0, TICK)
	_expect(_visual.get_requested_clip() == CharacterVisual.SLIDE_EXIT, "Slide uses its authored exit")
	_visual.present(CharacterVisual.Motion.PRONE, Vector3.FORWARD, false, 0.0, TICK)
	_expect(_visual.get_requested_clip() == CharacterVisual.CRAWL, "Prone movement selects the retargeted crawl cycle")
	_visual.present(CharacterVisual.Motion.VAULT, Vector3.FORWARD, false, 0.4, TICK)
	_expect(_visual.get_requested_clip() == CharacterVisual.VAULT, "Vault selects the retargeted clip")
	_visual.present(CharacterVisual.Motion.MANTLE, Vector3.ZERO, false, 0.62, TICK)
	_expect(_visual.get_requested_clip() == CharacterVisual.MANTLE,
		"Mantle uses the authored 1 m climb, retimed to the body")
	_visual.present(CharacterVisual.Motion.MANTLE, Vector3.ZERO, false, 0.81, TICK, 0.56, false, 1.99)
	_expect(_visual.get_requested_clip() == CharacterVisual.MANTLE_HIGH,
		"A tall mantle selects the 2 m clip")
	var animation_player := _visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for clip in [CharacterVisual.VAULT, CharacterVisual.MANTLE_HIGH]:
		var animation := animation_player.get_animation(clip)
		var track := -1
		for candidate in animation.get_track_count():
			if animation.track_get_type(candidate) == Animation.TYPE_POSITION_3D \
					and str(animation.track_get_path(candidate)).ends_with(":pelvis"):
				track = candidate
				break
		var drift := Vector3.INF
		if track >= 0:
			drift = animation.track_get_key_value(track, animation.track_get_key_count(track) - 1) \
				- animation.track_get_key_value(track, 0)
		_expect(drift.length() < 0.30,
			"%s has %.3f m of endpoint pelvis drift in place" % [clip, drift.length()])
	var capsule := _player.get_node("Capsule") as CollisionShape3D
	var shape := capsule.shape as CapsuleShape3D
	_expect(is_equal_approx(shape.radius, 0.32) and is_equal_approx(shape.height, 1.8),
		"Presenting all states leaves the player capsule unchanged")


func _benchmark() -> void:
	var iterations := 600
	for view: CharacterVisual.View in [CharacterVisual.View.HIDDEN, CharacterVisual.View.FULL]:
		_visual.set_view(view)
		var start := Time.get_ticks_usec()
		for step in range(iterations):
			_visual.present(CharacterVisual.Motion.GROUND, Vector3.FORWARD * 4.5, false, 0.0, TICK)
		var elapsed := float(Time.get_ticks_usec() - start) / iterations
		print("Presentation CPU only (view=%s, %d samples): %.1f us/tick" % [view, iterations, elapsed])


func _mesh(node_name: String) -> MeshInstance3D:
	return _visual.find_child(node_name, true, false) as MeshInstance3D


func _f2(shift: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_F2
	event.physical_keycode = KEY_F2
	event.shift_pressed = shift
	event.pressed = true
	Input.parse_input_event(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(3)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)


func _timeout() -> void:
	printerr("FAIL: Character animation suite timed out")
	quit(1)
