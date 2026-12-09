extends SceneTree

## Focused presentation suite for the dodge roll.
##
## Verifies that the third-person body really performs a full somersault about
## the actual body axis of the travel: forward/backward somersault around the
## body's lateral axis, lateral cartwheel around its forward axis, never a yaw
## snap toward the travel. It also proves the procedural tuck, the floor
## envelope, the camera framing and the exact neutral recovery. Presentation
## only: no gameplay value is written by this suite.

const LAB_SCENE: String = "res://labs/movement_lab/movement_lab.tscn"
const VISUAL_SCENE: String = "res://player/character_visual.tscn"
const SETTINGS_PATH: String = "user://__body_roll_visual_test.json"
const FLAT_SPAWN := Vector3(-30.0, 0.05, -25.0)
const TICK: float = 1.0 / 60.0
## Every action that could stay pressed between two scenarios.
const INPUT_ACTIONS: Array[StringName] = [&"dodge_roll", &"crouch", &"sprint", &"jump",
	&"move_forward", &"move_backward", &"move_left", &"move_right"]
const ROLL_TICK_LIMIT: int = 90
## One tumble axis per cardinal travel direction, expressed in the standalone
## visual's own frame (root yaw 0, Body yaw 0, model forward = -Z).
const ROLL_DIRECTIONS: Array[Dictionary] = [
	{&"direction": Vector3(0.0, 0.0, -1.0), &"axis": Vector3(1.0, 0.0, 0.0),
		&"local_axis": Vector3(1.0, 0.0, 0.0), &"label": "forward"},
	{&"direction": Vector3(0.0, 0.0, 1.0), &"axis": Vector3(-1.0, 0.0, 0.0),
		&"local_axis": Vector3(-1.0, 0.0, 0.0), &"label": "backward"},
	{&"direction": Vector3(1.0, 0.0, 0.0), &"axis": Vector3(0.0, 0.0, 1.0),
		&"local_axis": Vector3(0.0, 0.0, 1.0), &"label": "right"},
	{&"direction": Vector3(-1.0, 0.0, 0.0), &"axis": Vector3(0.0, 0.0, -1.0),
		&"local_axis": Vector3(0.0, 0.0, -1.0), &"label": "left"},
]

var _player: FpsController
var _visual: CharacterVisual
var _presentation: FpsPresentation
var _camera: FpsCameraEffects
var _body: Node3D
var _pivot: Node3D
var _model_facing: Node3D
var _skeleton: Skeleton3D
## Bones the procedural tuck is expected to curl, used to prove the rig moves.
const TUCK_BONES: Array[StringName] = [&"spine_01", &"spine_02", &"spine_03",
	&"thigh_l", &"thigh_r", &"neck_01"]
var _tuck_bone_indices: Array[int] = []
var _rest_bone_rotations: Array[Quaternion] = []
## Bones bound by the visible skin, i.e. the ones the rendered body actually deforms.
var _skin_bones: Array[int] = []
var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(90.0).timeout.connect(_on_timeout)
	# Keep the real F1 settings file untouched and immune to a rebound dodge key.
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	InputBindings.restore_defaults()
	if change_scene_to_file(LAB_SCENE) != OK:
		printerr("FAIL: Movement Lab loads")
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	if _player == null:
		printerr("FAIL: Movement Lab instantiates the FPS player")
		quit(1)
		return
	_visual = _player.get_node("CharacterVisual") as CharacterVisual
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_camera = _player.get_node("ViewPivot/FirstPersonCamera") as FpsCameraEffects
	_body = _visual.get_node_or_null("Body") as Node3D
	if _body != null:
		_pivot = _body.get_node_or_null("RollPivot") as Node3D
	if _pivot != null:
		_model_facing = _pivot.get_node_or_null("ModelFacing") as Node3D
	_skeleton = _visual.get_skeleton() if _visual != null else null
	if _skeleton != null:
		for bone: StringName in TUCK_BONES:
			_tuck_bone_indices.append(_skeleton.find_bone(bone))
	var mannequin: MeshInstance3D = null
	if _visual != null:
		mannequin = _visual.find_child("Mannequin", true, false) as MeshInstance3D
	# The GLB skin binds every bone, including the non-deforming root helper.
	# The vertex weights are the authority on the 52 bones the mesh really deforms,
	# so the floor check must sample those and not the bind list.
	if mannequin != null and mannequin.mesh != null:
		var weighted := {}
		for surface in mannequin.mesh.get_surface_count():
			var arrays := mannequin.mesh.surface_get_arrays(surface)
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			for index in mini(bones.size(), weights.size()):
				if weights[index] > 0.0001:
					weighted[bones[index]] = true
		for bone in weighted.keys():
			_skin_bones.append(bone)
	await _frames(18)

	if not _check_contract():
		print("Body roll visual: %d passed, %d failed." % [_passed, _failed])
		quit(1)
		return

	await _check_pose_math()
	await _check_roll_axis_matrix()
	await _check_third_person()
	var samples := await _run_roll()
	_check_rotation(samples)
	_check_tuck(samples)
	_check_camera(samples)
	await _check_reset()
	await _check_second_roll()
	await _check_air_roll_pose()
	await _check_interrupted_roll()

	print("Body roll visual: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_contract() -> bool:
	if _pivot == null or _model_facing == null:
		printerr("FAIL: CharacterVisual/Body/RollPivot/ModelFacing exists")
		_failed += 1
		return false
	_expect(_pivot.get_parent() == _body, "RollPivot is parented under Body")
	_expect(_model_facing.get_parent() == _pivot, "ModelFacing is reparented under RollPivot")
	_expect(is_equal_approx(CharacterVisual.ROLL_TURN, TAU), "ROLL_TURN is one full turn")
	_expect(is_equal_approx(CharacterVisual.ROLL_FINISH_TIME, 0.15),
		"ROLL_FINISH_TIME is 0.15 s")
	_expect(CharacterVisual.HIPS_HEIGHT > 0.80 and CharacterVisual.HIPS_HEIGHT < 1.00,
		"HIPS_HEIGHT sits at hip level (%.2f m)" % CharacterVisual.HIPS_HEIGHT)
	var skeleton := _visual.get_skeleton()
	_expect(skeleton != null and skeleton.get_bone_count() == 65,
		"get_skeleton() exposes the 65-bone rig")
	var bones_found := not _tuck_bone_indices.is_empty()
	for index in _tuck_bone_indices:
		bones_found = bones_found and index >= 0
	_expect(bones_found, "The tuck bones exist on the imported rig")
	_expect(_skin_bones.size() >= 40 and _skin_bones.size() < _skeleton.get_bone_count(),
		"Vertex weights select the deforming bones (%d of %d)" %
		[_skin_bones.size(), _skeleton.get_bone_count()])
	_expect(not _skin_bones.has(_skeleton.find_bone(&"root")),
		"The non-deforming root helper is excluded from floor checks")
	var hips := _visual.get_hips_height()
	_expect(hips > 0.75 and hips < 1.05, "The rig reports its pelvis height (%.3f m)" % hips)
	_expect(absf(_visual.get_roll_rotation()) < 0.000001, "An idle body has no roll angle")
	_expect(absf(_visual.get_roll_tuck_weight()) < 0.000001, "An idle body has no tuck")
	_expect(not _visual.is_roll_visual_active(), "An idle body reports no roll pose")
	_expect(_visual.get_roll_direction().is_zero_approx(), "An idle body has no frozen direction")
	_expect(_visual.get_roll_axis().is_zero_approx(), "An idle body has no tumble axis")
	_expect(absf(_visual.get_roll_pivot_height() - hips) < 0.001,
		"The idle pivot rests at the pelvis height (%.3f m)" % _visual.get_roll_pivot_height())
	_expect(absf(_pivot.position.y - hips) < 0.001, "The rendered pivot rests at the pelvis height")
	_expect(absf(_pivot.position.y + _model_facing.position.y) < 0.01,
		"Pivot and facing offsets cancel at the original body origin")
	return true


## Deterministic pose math on a standalone visual: exact angles, full tuck at
## mid-roll and no residual after the motion leaves ROLL.
func _check_pose_math() -> void:
	var packed := load(VISUAL_SCENE) as PackedScene
	var visual := packed.instantiate() as CharacterVisual
	root.add_child(visual)
	await _frames(4)
	visual.set_view(CharacterVisual.View.FULL)
	var pivot := visual.get_node("Body/RollPivot") as Node3D
	var hips := visual.get_hips_height()
	_expect(pivot != null, "The standalone visual builds its RollPivot")
	_expect(absf(hips - CharacterVisual.HIPS_HEIGHT) < 0.01,
		"The standalone pivot reports the shared pelvis height")

	_present_roll(visual, 0.0)
	await _frames(2)
	_expect(absf(visual.get_roll_rotation()) < 0.001, "Phase 0 keeps the body upright")
	_expect(visual.get_roll_tuck_weight() < 0.02, "Phase 0 is untucked")
	_expect(absf(visual.get_roll_pivot_height() - hips) < 0.01,
		"Phase 0 keeps the pivot at hip height")
	_expect(visual.get_roll_direction().distance_to(Vector3(0.0, 0.0, -1.0)) < 0.01,
		"A forward roll stores the forward world direction")
	_expect(visual.get_roll_axis().distance_to(Vector3(1.0, 0.0, 0.0)) < 0.01,
		"A forward roll tumbles about the body's lateral axis")
	_expect(visual.get_roll_local_axis().distance_to(Vector3(1.0, 0.0, 0.0)) < 0.01,
		"A forward roll uses the same body-space axis")
	_expect(absf(visual.get_roll_entry_yaw()) < 0.0001,
		"A standalone visual captures a zero entry yaw")

	_present_roll(visual, 0.25)
	await _frames(2)
	_expect(absf(visual.get_roll_rotation() + CharacterVisual.ROLL_TURN
		* smoothstep(0.0, 1.0, 0.25)) < 0.05,
		"A quarter progress eases through the turn (%.3f rad)" % visual.get_roll_rotation())

	_present_roll(visual, 0.5)
	await _frames(2)
	_expect(absf(visual.get_roll_rotation() + PI) < 0.05,
		"Half progress puts the body upside down (%.3f rad)" % visual.get_roll_rotation())
	_expect(absf(visual.get_roll_tuck_weight() - 1.0) < 0.001,
		"Half progress holds the full tuck (%.3f)" % visual.get_roll_tuck_weight())
	_expect(visual.get_roll_pivot_height() < hips - 0.20,
		"The full tuck lowers the pivot (%.3f m)" % visual.get_roll_pivot_height())
	_expect(pivot.basis.is_equal_approx(
		Basis(visual.get_roll_local_axis(), visual.get_roll_rotation())),
		"The exposed angle and axis are the rendered pivot basis")

	_present_roll(visual, 0.9)
	await _frames(2)
	_expect(visual.get_roll_tuck_weight() > 0.10 and visual.get_roll_tuck_weight() < 0.60,
		"The tuck releases before the roll ends (%.3f)" % visual.get_roll_tuck_weight())

	_present_roll(visual, 1.0)
	await _frames(2)
	_expect(absf(visual.get_roll_rotation() + CharacterVisual.ROLL_TURN) < 0.02,
		"Full progress completes the turn (%.3f rad)" % visual.get_roll_rotation())
	_expect(visual.get_roll_tuck_weight() < 0.01, "Full progress releases the tuck")

	visual.present(CharacterVisual.Motion.GROUND, Vector3.ZERO, false, 0.0, TICK)
	await _frames(2)
	_expect(visual.get_roll_rotation() == 0.0, "Leaving ROLL resets the angle to exactly zero")
	_expect(visual.get_roll_tuck_weight() == 0.0, "Leaving ROLL clears the tuck exactly")
	_expect(not visual.is_roll_visual_active(), "Leaving ROLL releases the pose")
	_expect(visual.get_roll_direction().is_zero_approx(),
		"Leaving ROLL clears the stored direction")
	_expect(pivot.basis.is_equal_approx(Basis.IDENTITY),
		"The rendered pivot returns to exactly neutral")
	visual.queue_free()
	await _frames(2)


## The direction matrix on standalone visuals: each cardinal travel direction
## must turn the rendered pivot about its own body axis (lateral for forward and
## backward, forward for the cartwheels) while the body yaw never snaps.
func _check_roll_axis_matrix() -> void:
	var packed := load(VISUAL_SCENE) as PackedScene
	var visual := packed.instantiate() as CharacterVisual
	root.add_child(visual)
	await _frames(4)
	visual.set_view(CharacterVisual.View.FULL)
	var body := visual.get_node("Body") as Node3D
	var pivot := visual.get_node("Body/RollPivot") as Node3D
	for entry: Dictionary in ROLL_DIRECTIONS:
		var direction: Vector3 = entry[&"direction"]
		var expected_axis: Vector3 = entry[&"axis"]
		var expected_local: Vector3 = entry[&"local_axis"]
		var label: String = entry[&"label"]
		var lateral := absf(expected_local.x) < 0.01
		_present_roll(visual, 0.0, direction)
		await _frames(2)
		_expect(visual.get_roll_direction().distance_to(direction) < 0.01,
			"The %s roll stores the world travel direction" % label)
		_expect(visual.get_roll_axis().distance_to(expected_axis) < 0.01,
			"The %s roll tumbles about its %s axis (%.2f, %.2f, %.2f)" %
			[label, "forward" if lateral else "lateral",
			visual.get_roll_axis().x, visual.get_roll_axis().y, visual.get_roll_axis().z])
		_expect(visual.get_roll_local_axis().distance_to(expected_local) < 0.01,
			"The %s roll uses the actual body axis (%.2f, %.2f, %.2f)" %
			[label, visual.get_roll_local_axis().x, visual.get_roll_local_axis().y,
			visual.get_roll_local_axis().z])
		_expect(absf(visual.get_roll_entry_yaw()) < 0.0001,
			"The %s roll keeps the standalone entry yaw" % label)
		var aligned := true
		var yaw_held := true
		var world_yaw_held := true
		var wrong_component := false
		var upside_down := false
		for phase: float in [0.10, 0.25, 0.50, 0.75, 0.95]:
			_present_roll(visual, phase, direction)
			await physics_frame
			var expected_basis := Basis(expected_local, visual.get_roll_rotation())
			aligned = aligned and pivot.basis.is_equal_approx(expected_basis)
			yaw_held = yaw_held and absf(body.rotation.y) < 0.0001
			world_yaw_held = world_yaw_held \
				and absf(wrapf(visual.global_rotation.y + body.rotation.y, -PI, PI)) < 0.0001
			if lateral:
				# A pitch about body X would fake the old forward-only animation.
				wrong_component = wrong_component or absf(pivot.rotation.x) > 0.01
			else:
				wrong_component = wrong_component or absf(pivot.rotation.z) > 0.01
			if is_equal_approx(phase, 0.50):
				upside_down = pivot.global_basis.y.y < -0.70
		_expect(aligned, "The %s pivot turns about the expected body axis" % label)
		_expect(yaw_held, "The %s roll never snaps the body yaw" % label)
		_expect(world_yaw_held, "The %s roll holds the model world yaw exactly" % label)
		_expect(not wrong_component,
			"The %s roll is not faked on another axis component" % label)
		_expect(upside_down, "The %s roll turns the body upside down at mid-roll" % label)
		if lateral:
			var snapped := atan2(-direction.x, -direction.z)
			_expect(absf(angle_difference(body.rotation.y, snapped)) > 0.5,
				"A %s roll does not yaw the body toward the travel (%.2f vs %.2f)" %
				[label, body.rotation.y, snapped])
		# Release the pose; the next direction must capture its own entry yaw.
		for settle in range(12):
			visual.present(CharacterVisual.Motion.GROUND, Vector3.ZERO, false, 0.0, TICK)
			await physics_frame
		_expect(not visual.is_roll_visual_active(),
			"The %s pose settles before the next direction" % label)
		_expect(visual.get_roll_direction().is_zero_approx(),
			"The %s roll releases its direction" % label)
	visual.queue_free()
	await _frames(2)


func _check_third_person() -> void:
	_presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _frames(4)
	_expect(_presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON,
		"F2-style switching selects the third-person view")
	_expect(root.get_camera_3d() != null and root.get_camera_3d().name == &"Camera",
		"The third-person camera renders the player")
	var mannequin := _visual.find_child("Mannequin", true, false) as MeshInstance3D
	var lower := _visual.find_child("LowerBody", true, false) as MeshInstance3D
	_expect(mannequin != null and mannequin.visible and lower != null and not lower.visible,
		"Third person displays the full body only")


## Drives one real roll and samples the presentation every physics tick.
func _run_roll() -> Dictionary:
	_release_all()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, FLAT_SPAWN))
	await _frames(12)
	await _await_ready_roll()
	var data := {
		"rotation": [], "tuck": [], "pivot": [], "pivot_node": [], "progress": [],
		"camera_tilt": [], "camera_dip": [], "body_yaw": [], "model_yaw": [],
		"world_up_y": [], "bones": [], "pivot_basis": [], "roll_axis": [],
		"roll_local_axis": [], "visual_direction": [],
		"lowest_bone": [], "lowest_name": [], "lowest_skin": [], "lowest_skin_name": [],
		"head_y": [], "pelvis_y": [],
		"direction": Vector3.ZERO,
	}
	_rest_bone_rotations.clear()
	for index in _tuck_bone_indices:
		_rest_bone_rotations.append(_skeleton.get_bone_pose_rotation(index))
	Input.action_press(&"move_right")
	await _frames(3)
	_player.request_dodge_roll()
	var started := false
	for index in 30:
		await physics_frame
		if _player.is_dodge_rolling():
			started = true
			break
	if not started:
		_expect(false, "The sampled roll starts")
		return data
	data["direction"] = _player.get_roll_direction()
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < ROLL_TICK_LIMIT:
		_capture(data)
		await physics_frame
		ticks += 1
	data["ticks"] = ticks
	Input.action_release(&"move_right")
	return data


func _capture(data: Dictionary) -> void:
	data["rotation"].append(_visual.get_roll_rotation())
	data["tuck"].append(_visual.get_roll_tuck_weight())
	data["pivot"].append(_visual.get_roll_pivot_height())
	data["pivot_node"].append(_pivot.position.y)
	data["progress"].append(_player.get_roll_progress())
	data["camera_tilt"].append(_camera.rotation.z)
	data["camera_dip"].append(_camera.effects_offset.y)
	data["body_yaw"].append(_body.rotation.y)
	data["model_yaw"].append(wrapf(_visual.global_rotation.y + _body.rotation.y, -PI, PI))
	data["world_up_y"].append(_pivot.global_basis.y.y)
	data["pivot_basis"].append(_pivot.basis)
	data["roll_axis"].append(_visual.get_roll_axis())
	data["roll_local_axis"].append(_visual.get_roll_local_axis())
	data["visual_direction"].append(_visual.get_roll_direction())
	var bones: Array[Quaternion] = []
	for index in _tuck_bone_indices:
		bones.append(_skeleton.get_bone_pose_rotation(index))
	data["bones"].append(bones)
	var lowest := INF
	var lowest_name := &""
	for bone in _skeleton.get_bone_count():
		var origin := _skeleton.to_global(_skeleton.get_bone_global_pose(bone).origin)
		var height := origin.y - _player.global_position.y
		if height < lowest:
			lowest = height
			lowest_name = _skeleton.get_bone_name(bone)
	data["lowest_bone"].append(lowest)
	data["lowest_name"].append(lowest_name)
	var lowest_skin := INF
	var lowest_skin_name := &""
	for bone in _skin_bones:
		var origin := _skeleton.to_global(_skeleton.get_bone_global_pose(bone).origin)
		var height := origin.y - _player.global_position.y
		if height < lowest_skin:
			lowest_skin = height
			lowest_skin_name = _skeleton.get_bone_name(bone)
	data["lowest_skin"].append(lowest_skin)
	data["lowest_skin_name"].append(lowest_skin_name)
	var head := _skeleton.find_bone(&"Head")
	var pelvis := _skeleton.find_bone(&"pelvis")
	if head >= 0 and pelvis >= 0:
		data["head_y"].append(
			_skeleton.to_global(_skeleton.get_bone_global_pose(head).origin).y
			- _player.global_position.y)
		data["pelvis_y"].append(
			_skeleton.to_global(_skeleton.get_bone_global_pose(pelvis).origin).y
			- _player.global_position.y)
	else:
		data["head_y"].append(INF)
		data["pelvis_y"].append(INF)


func _check_rotation(data: Dictionary) -> void:
	var rotation: Array = data["rotation"]
	var progress: Array = data["progress"]
	var count := rotation.size()
	_expect(count >= 20, "The roll is sampled for at least 20 ticks (%d)" % count)
	if count < 20:
		return
	var monotonic := true
	var track_error := 0.0
	for index in count:
		var expected := -CharacterVisual.ROLL_TURN * smoothstep(0.0, 1.0, float(progress[index]))
		track_error = maxf(track_error, absf(float(rotation[index]) - expected))
		if index > 0 and float(rotation[index]) > float(rotation[index - 1]) + 0.002:
			monotonic = false
	_expect(monotonic, "The body turns forward without ever unwinding")
	_expect(track_error < 0.02,
		"The flip angle tracks the eased controller progress (max error %.3f rad)" % track_error)
	var first := float(rotation[0])
	_expect(first < -0.001 and first > -1.0,
		"The flip starts from the neutral pose (%.3f rad)" % first)
	var last := float(rotation[count - 1])
	_expect(last < -5.2, "The flip nearly completes the turn (%.3f rad)" % last)
	_expect(absf(last + CharacterVisual.ROLL_TURN) < 0.50,
		"The last active frame is one turn from neutral (%.3f rad)" % absf(last + CharacterVisual.ROLL_TURN))
	var mid := _nearest_index(progress, 0.5)
	_expect(absf(float(rotation[mid]) + PI) < 0.50,
		"Mid-roll turns the body upside down (%.3f rad)" % float(rotation[mid]))
	_expect(float(data["world_up_y"][mid]) < -0.70,
		"The rendered body's up axis is inverted at mid-roll (%.2f)" % float(data["world_up_y"][mid]))
	var quarter := _nearest_index(progress, 0.30)
	_expect(absf(float(data["world_up_y"][quarter])) < 0.50,
		"A third through, the rendered body is on its side (%.2f)" %
		float(data["world_up_y"][quarter]))
	# No yaw snap: local and world yaw stay locked for the whole flip.
	var yaw: Array = data["body_yaw"]
	var model_yaw: Array = data["model_yaw"]
	var yaw_locked := true
	var world_yaw_locked := true
	for index in count:
		if absf(angle_difference(float(yaw[index]), float(yaw[0]))) > 0.001:
			yaw_locked = false
		if absf(angle_difference(float(model_yaw[index]), float(model_yaw[0]))) > 0.001:
			world_yaw_locked = false
	_expect(yaw_locked, "The body keeps one local yaw for the whole flip")
	_expect(world_yaw_locked, "The model world yaw never snaps during the flip")
	var direction: Vector3 = data["direction"]
	_expect(direction.distance_to(Vector3.RIGHT) < 0.05, "The sampled roll travels to the right")
	var visual_direction: Vector3 = data["visual_direction"][mid]
	_expect(visual_direction.distance_to(direction) < 0.05,
		"The visual receives the controller's frozen roll direction")
	# Regression proof: the old animation yawed the body toward the travel.
	var travel_yaw := atan2(-direction.x, -direction.z)
	_expect(absf(angle_difference(float(yaw[mid]), travel_yaw)) > 0.5,
		"A lateral roll does not yaw the body toward its travel (%.2f vs %.2f)" %
		[float(yaw[mid]), travel_yaw])
	# The pivot really turns about the actual body axis of the rightward travel.
	var local_axis: Vector3 = data["roll_local_axis"][mid]
	var world_axis: Vector3 = data["roll_axis"][mid]
	_expect(world_axis.distance_to(Vector3(0.0, 0.0, 1.0)) < 0.01,
		"A rightward roll tumbles about the body's forward axis (%.2f, %.2f, %.2f)" %
		[world_axis.x, world_axis.y, world_axis.z])
	var model_yaw_mid := float(data["model_yaw"][mid])
	var rendered_axis := Basis(Vector3.UP, model_yaw_mid) * local_axis
	_expect(rendered_axis.distance_to(Vector3(0.0, 0.0, 1.0)) < 0.02,
		"The rendered tumble axis is the body's forward axis (%.2f, %.2f, %.2f)" %
		[rendered_axis.x, rendered_axis.y, rendered_axis.z])
	_expect(absf(rendered_axis.dot(direction)) < 0.02,
		"The rendered tumble axis stays transverse to the travel")
	var axis_held := true
	var basis_matches := true
	for index in count:
		var sample_world: Vector3 = data["roll_axis"][index]
		var sample_local: Vector3 = data["roll_local_axis"][index]
		axis_held = axis_held and sample_world.distance_to(world_axis) < 0.001 \
			and sample_local.distance_to(local_axis) < 0.001
		var sample_basis: Basis = data["pivot_basis"][index]
		basis_matches = basis_matches and sample_basis.is_equal_approx(
			Basis(sample_local, float(rotation[index])))
	_expect(axis_held, "The tumble axis stays frozen for the whole flip")
	_expect(basis_matches, "The rendered pivot turns about that frozen body axis")


func _check_tuck(data: Dictionary) -> void:
	var tuck: Array = data["tuck"]
	var pivot: Array = data["pivot"]
	var pivot_node: Array = data["pivot_node"]
	var progress: Array = data["progress"]
	var count := tuck.size()
	var hips := _visual.get_hips_height()
	var max_tuck := 0.0
	var min_pivot := INF
	var pivot_matches := true
	for index in count:
		max_tuck = maxf(max_tuck, float(tuck[index]))
		min_pivot = minf(min_pivot, float(pivot[index]))
		if absf(float(pivot[index]) - float(pivot_node[index])) > 0.01:
			pivot_matches = false
	_expect(max_tuck > 0.99, "The tuck reaches full weight (%.3f)" % max_tuck)
	_expect(float(tuck[0]) < 0.20, "The roll starts untucked (%.3f)" % float(tuck[0]))
	_expect(float(tuck[count - 1]) < 0.20, "The tuck releases before the end (%.3f)" % float(tuck[count - 1]))
	_expect(min_pivot < hips - 0.20,
		"The hip pivot drops by at least 0.20 m (min %.3f m)" % min_pivot)
	_expect(absf(float(pivot[0]) - hips) < 0.08, "The pivot starts at hip height (%.3f m)" % float(pivot[0]))
	_expect(absf(float(pivot[count - 1]) - hips) < 0.08,
		"The pivot returns to hip height (%.3f m)" % float(pivot[count - 1]))
	var mid := _nearest_index(progress, 0.5)
	_expect(float(tuck[mid]) > 0.98, "The body is fully tucked at mid-roll (%.3f)" % float(tuck[mid]))
	_expect(float(pivot[mid]) < hips - 0.20,
		"The pivot stays low at mid-roll (%.3f m)" % float(pivot[mid]))
	_expect(pivot_matches, "get_roll_pivot_height() reports the rendered pivot height")
	var bones: Array = data["bones"]
	var mid_bones: Array = bones[mid]
	var bent := 0
	for index in _tuck_bone_indices.size():
		if _rest_bone_rotations[index].angle_to(mid_bones[index] as Quaternion) > 0.10:
			bent += 1
	_expect(bent >= 4, "The rig actually curls into the tuck (%d of %d bones bent)" %
		[bent, _tuck_bone_indices.size()])
	var lowest := INF
	var lowest_index := 0
	for index in data["lowest_skin"].size():
		if float(data["lowest_skin"][index]) < lowest:
			lowest = float(data["lowest_skin"][index])
			lowest_index = index
	var lowest_all := INF
	var lowest_all_name := &""
	for index in data["lowest_bone"].size():
		if float(data["lowest_bone"][index]) < lowest_all:
			lowest_all = float(data["lowest_bone"][index])
			lowest_all_name = data["lowest_name"][index]
	print("Floor evidence: skinned minimum %.3f m (%s, progress %.2f); overall minimum %.3f m (%s)" %
		[lowest, data["lowest_skin_name"][lowest_index], float(progress[lowest_index]),
		lowest_all, lowest_all_name])
	_expect(lowest > -0.05,
		"The skinned body never sinks through the floor (%s at progress %.2f, %.3f m)" %
		[data["lowest_skin_name"][lowest_index], float(progress[lowest_index]), lowest])
	var head_y := float(data["head_y"][mid])
	var pelvis_y := float(data["pelvis_y"][mid])
	_expect(head_y < pelvis_y - 0.10,
		"The tucked head drops below the hips at mid-roll (head %.2f, hips %.2f)" % [head_y, pelvis_y])
	var axis: Vector3 = data["roll_axis"][mid]
	_expect(absf(axis.dot(data["direction"])) < 0.05,
		"The somersault axis stays transverse to the travel direction")


func _check_camera(data: Dictionary) -> void:
	var tilt: Array = data["camera_tilt"]
	var dip: Array = data["camera_dip"]
	var progress: Array = data["progress"]
	var tuck: Array = data["tuck"]
	var peak := 0
	for index in tilt.size():
		if absf(float(tilt[index])) > absf(float(tilt[peak])):
			peak = index
	_expect(absf(float(tilt[peak])) > deg_to_rad(6.0),
		"The camera leans with the roll (%.1f deg)" % rad_to_deg(absf(float(tilt[peak]))))
	_expect(float(tilt[peak]) < 0.0, "A rightward roll leans the camera to the same side")
	_expect(float(dip[peak]) < -0.08,
		"The camera dips with the body (%.2f m)" % float(dip[peak]))
	_expect(absf(float(progress[peak]) - 0.5) < 0.15,
		"The camera peak lands on mid-roll (progress %.2f)" % float(progress[peak]))
	_expect(float(tuck[peak]) > 0.90, "The camera dips while the body is tucked")


func _check_reset() -> void:
	await _frames(2)
	_expect(_visual.get_roll_rotation() == 0.0, "The roll angle resets to exactly zero")
	_expect(_pivot.basis.is_equal_approx(Basis.IDENTITY),
		"The rendered RollPivot returns to neutral")
	# The last fraction of the tuck (released before the roll ends) decays over
	# ROLL_FINISH_TIME; wait for the exact neutral pose instead of sampling early.
	var settle_ticks := 0
	while _visual.is_roll_visual_active() and settle_ticks < 30:
		await physics_frame
		settle_ticks += 1
	while _visual.get_roll_tuck_weight() != 0.0 and settle_ticks < 40:
		await physics_frame
		settle_ticks += 1
	_expect(settle_ticks <= 20,
		"The roll pose settles within 0.33 s (%d ticks)" % settle_ticks)
	_expect(_visual.get_roll_tuck_weight() == 0.0, "The tuck clears exactly")
	var hips := _visual.get_hips_height()
	_expect(absf(_visual.get_roll_pivot_height() - hips) < 0.001,
		"The pivot returns to pelvis height")
	_expect(not _visual.is_roll_visual_active(), "No roll pose remains after the roll")
	_expect(_pivot.global_basis.y.y > 0.999, "The rendered body is upright again")
	_expect(absf(_pivot.position.y + _model_facing.position.y) < 0.01,
		"Pivot and facing offsets cancel again after the roll")
	_expect(_player.get_roll_progress() == 0.0 and _player.get_roll_direction().is_zero_approx(),
		"The controller reports a cleared roll")
	var waited := 0
	while _player.horizontal_speed > 0.20 and waited < 120:
		await physics_frame
		waited += 1
	await _frames(20)
	# Compare the settled idle pose with the pre-roll idle pose, once the legs
	# stop cycling: a walk cycle would otherwise hide a real tuck residue.
	var neutral := true
	var worst_deviation := 0.0
	for index in _tuck_bone_indices.size():
		var deviation := _rest_bone_rotations[index].angle_to(
			_skeleton.get_bone_pose_rotation(_tuck_bone_indices[index]))
		worst_deviation = maxf(worst_deviation, deviation)
		if deviation > 0.12:
			neutral = false
	_expect(neutral, "The rig leaves the tuck pose after the roll (max %.3f rad)" % worst_deviation)
	_expect(absf(_camera.rotation.z) < 0.01,
		"The camera returns to level after the roll (%.3f deg)" % rad_to_deg(absf(_camera.rotation.z)))
	_expect(_camera.effects_offset.y > -0.02,
		"The camera dip recovers after the roll (%.3f m)" % _camera.effects_offset.y)


func _check_second_roll() -> void:
	_release_all()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, FLAT_SPAWN))
	await _frames(12)
	await _await_ready_roll()
	Input.action_press(&"move_right")
	await _frames(3)
	_player.request_dodge_roll()
	var started := false
	for index in 30:
		await physics_frame
		if _player.is_dodge_rolling():
			started = true
			break
	_expect(started, "A second roll starts after the cooldown")
	if started:
		var rotation := _visual.get_roll_rotation()
		_expect(rotation < -0.001 and rotation > -1.0,
			"The second flip restarts from neutral (%.3f rad)" % rotation)
		_expect(_visual.get_roll_tuck_weight() < 0.20, "The second roll starts untucked")
		_expect(absf(_visual.get_roll_pivot_height() - CharacterVisual.HIPS_HEIGHT) < 0.08,
			"The second roll starts at hip height")
		await _await_roll_end()
	Input.action_release(&"move_right")


## An interrupted roll must finish its turn forward and release every pose.
func _check_interrupted_roll() -> void:
	_release_all()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, FLAT_SPAWN))
	await _frames(12)
	await _await_ready_roll()
	Input.action_press(&"move_right")
	await _frames(3)
	_player.request_dodge_roll()
	for index in 30:
		await physics_frame
		if _player.is_dodge_rolling():
			break
	_expect(_player.is_dodge_rolling(), "The interruption test has an active roll")
	await _frames(8)
	_player.respawn()
	var rotation_track: Array[float] = []
	for index in 14:
		await physics_frame
		rotation_track.append(_visual.get_roll_rotation())
	var settled := 0
	for index in rotation_track.size():
		if absf(rotation_track[index]) < 0.000001:
			settled += 1
	_expect(settled > 0, "An interrupted flip settles to neutral within 0.23 s")
	_expect(absf(_visual.get_roll_rotation()) < 0.000001,
		"The interrupted flip ends exactly upright (%.3f rad)" % _visual.get_roll_rotation())
	_expect(not _visual.is_roll_visual_active(), "The interrupted pose is fully released")
	_expect(_visual.get_roll_rotation() == 0.0, "The interrupted roll exposes no angle")
	_expect(_visual.get_roll_tuck_weight() < 0.05,
		"The interrupted tuck releases (%.3f)" % _visual.get_roll_tuck_weight())
	_expect(absf(_visual.get_roll_pivot_height() - CharacterVisual.HIPS_HEIGHT) < 0.05,
		"The interrupted pivot returns to hip height")
	var uphill := true
	for index in range(1, rotation_track.size()):
		# The only allowed forward jump is the -TAU -> 0 snap of a complete turn.
		if rotation_track[index] > rotation_track[index - 1] + 0.05 \
				and not (rotation_track[index - 1] < -5.0 and absf(rotation_track[index]) < 0.001):
			uphill = false
	_expect(uphill, "An interrupted flip never unwinds backwards")
	_release_all()


## An air roll keeps the same world-facing somersault while the capsule keeps
## falling: presentation must neither freeze gravity nor yaw-snap the body.
func _check_air_roll_pose() -> void:
	_release_all()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, FLAT_SPAWN))
	await _frames(12)
	await _await_ready_roll()
	_player.request_jump()
	await _frames(3)
	_expect(not _player.is_on_floor(), "The jump leaves the floor for the air pose check")
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "The air roll starts for the pose check")
	var direction := _player.get_roll_direction()
	var axis := _visual.get_roll_axis()
	var local_axis := _visual.get_roll_local_axis()
	var entry_yaw := _visual.get_roll_entry_yaw()
	var body_yaw := _body.rotation.y
	var model_yaw := wrapf(_visual.global_rotation.y + _body.rotation.y, -PI, PI)
	var yaw_held := true
	var world_yaw_held := true
	var axis_held := true
	var basis_matches := true
	var fell := false
	var descends := false
	var peak := _player.global_position.y
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < 60:
		await physics_frame
		ticks += 1
		peak = maxf(peak, _player.global_position.y)
		fell = fell or peak - _player.global_position.y > 0.05
		descends = descends or _player.velocity.y < -0.5
		yaw_held = yaw_held and absf(angle_difference(_body.rotation.y, body_yaw)) < 0.001
		world_yaw_held = world_yaw_held and absf(angle_difference(
			wrapf(_visual.global_rotation.y + _body.rotation.y, -PI, PI), model_yaw)) < 0.001
		axis_held = axis_held and _visual.get_roll_axis().distance_to(axis) < 0.001 \
			and _visual.get_roll_local_axis().distance_to(local_axis) < 0.001
		basis_matches = basis_matches and _pivot.basis.is_equal_approx(
			Basis(_visual.get_roll_local_axis(), _visual.get_roll_rotation()))
	_expect(ticks >= 28, "The air roll keeps its full timer (%d ticks)" % ticks)
	_expect(absf(_visual.get_roll_entry_yaw() - entry_yaw) < 0.001,
		"The air roll keeps its entry yaw")
	_expect(axis.distance_to(Vector3(1.0, 0.0, 0.0)) < 0.01,
		"The air roll tumbles about the body's lateral axis (%.2f, %.2f, %.2f)" %
		[axis.x, axis.y, axis.z])
	_expect(direction.distance_to(Vector3(0.0, 0.0, -1.0)) < 0.05,
		"The air roll keeps the forward fallback direction")
	_expect(fell, "The air roll keeps falling instead of hovering under the roll")
	_expect(descends, "Gravity turns the air roll's vertical speed downward")
	_expect(yaw_held, "The air roll never snaps the body yaw")
	_expect(world_yaw_held, "The air roll holds the model world yaw exactly")
	_expect(axis_held, "The air roll keeps one frozen tumble axis")
	_expect(basis_matches, "The air pivot turns about that body axis for the whole roll")
	_expect(_player.get_movement_state() == FpsController.State.AIRBORNE,
		"The finished air roll hands back to AIRBORNE")
	_expect(_player.velocity.y < 0.0,
		"The air roll keeps its remaining fall speed (%.2f m/s)" % _player.velocity.y)


func _present_roll(visual: CharacterVisual, phase: float,
		direction: Vector3 = Vector3(0.0, 0.0, -1.0)) -> void:
	visual.present(CharacterVisual.Motion.ROLL, direction * 6.0, false, 0.0, TICK,
		phase, false, 0.0, direction)


func _await_ready_roll() -> void:
	var waited := 0
	while not _player.can_dodge_roll() and waited < 90:
		await physics_frame
		waited += 1


func _await_roll_end() -> int:
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < ROLL_TICK_LIMIT:
		await physics_frame
		ticks += 1
	return ticks


func _nearest_index(values: Array, target: float) -> int:
	var best := 0
	var best_distance := INF
	for index in values.size():
		var distance := absf(float(values[index]) - target)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


func _release_all() -> void:
	for action: StringName in INPUT_ACTIONS:
		if InputMap.has_action(action):
			Input.action_release(action)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _on_timeout() -> void:
	printerr("FAIL: Body roll visual suite exceeded its time limit.")
	quit(1)
