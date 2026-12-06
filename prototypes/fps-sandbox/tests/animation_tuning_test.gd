extends SceneTree

const SETTINGS_PATH: String = "user://__animation_tuning_test.json"

var _visual: CharacterVisual
var _model: MeshInstance3D
var _skeleton: Skeleton3D
var _player: FpsController
var _panel: FpsSettingsPanel
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func(): quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	var store := MovementSettingsStore.new()
	store.clear()
	if change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_panel = current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	var presentation := _player.get_node("Presentation") as FpsPresentation
	_visual = _player.get_node("CharacterVisual") as CharacterVisual
	_model = _visual.find_child("Mannequin", true, false) as MeshInstance3D
	_skeleton = _model.get_node(_model.skeleton) as Skeleton3D
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	var local := _player.get_node("LocalInput") as LocalFpsInput
	local.set_suspended(true)
	await _frames(18)

	await _check_tuning_settings(store)
	await _check_runtime_contacts()
	_check_recoveries(presentation)
	_check_baked_contacts(presentation)
	store.clear()
	print("Animation tuning: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_tuning_settings(store: MovementSettingsStore) -> void:
	_panel.set_category_filter(&"animations")
	_expect(_panel.active_category() == &"animations", "Animations has a dedicated F1 category")
	_panel.set_parameter(&"crawl_cadence_multiplier", 99.0)
	_panel.set_parameter(&"prone_visual_offset", 0.045)
	_panel.set_parameter(&"animation_debug", 1.0)
	_expect(is_equal_approx(_visual.crawl_cadence_multiplier, 1.8)
		and is_equal_approx(_visual.prone_visual_offset, 0.045),
		"F1 applies bounded visual values immediately")
	_panel.save_custom_profile()
	var saved: Dictionary = store.load_settings().get("values", {})
	_expect(is_equal_approx(saved.get(&"prone_visual_offset", 0.0), 0.045)
		and is_equal_approx(saved.get(&"animation_debug", 0.0), 1.0),
		"Versioned settings persist animation tuning and diagnostics")
	var second_panel := (load("res://ui/fps_settings_panel.tscn") as PackedScene).instantiate() as FpsSettingsPanel
	second_panel.player = _player
	_panel.reset_animation_defaults()
	current_scene.add_child(second_panel)
	_expect(is_equal_approx(_visual.prone_visual_offset, 0.045)
		and _visual.animation_debug == 1.0, "Opening another panel restores actual visual properties")
	second_panel.queue_free()
	await process_frame
	_panel.reset_animation_defaults()
	_expect(is_equal_approx(_visual.crawl_cadence_multiplier, 1.0)
		and is_zero_approx(_visual.prone_visual_offset)
		and is_zero_approx(_visual.animation_debug), "Animation reset restores scene defaults")


func _check_runtime_contacts() -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 29)))
	await _frames(12)
	var original_height := _player.standing_height
	_player.request_prone_toggle()
	var entering := await _observe_lowest(28)
	await _frames(12)
	var idle := _lowest_mesh_y()
	_player.set_move_intent(Vector2.UP, false, false)
	await _frames(12)
	var crawl := await _observe_lowest(45)
	_expect(_visual.get_playback_rate() >= 1.35 and _visual.get_playback_rate() <= 1.65,
		"Default crawl rate at 1.2 m/s is near 1.5× (%.2f)" % _visual.get_playback_rate())
	_visual.crawl_cadence_multiplier = 0.65
	await _frames(24)
	_expect(_visual.get_playback_rate() < 1.05, "Live crawl multiplier changes the applied cadence")
	_player.set_move_intent(Vector2.ZERO, false, false)
	_visual.prone_visual_offset = 0.04
	await _frames(20)
	_expect(_visual.get_vertical_correction() > 0.035,
		"Prone offset survives the out-of-mantle IK update")
	_visual.prone_visual_offset = 0.0
	_player.request_prone_toggle()
	var rising := await _observe_lowest(38)
	await _frames(18)
	var mesh_min := minf(minf(entering, idle), minf(crawl, rising))
	_expect(mesh_min > -0.045, "Blended live mesh min Y: down %.3f, idle %.3f, crawl %.3f, up %.3f m" % [
		entering, idle, crawl, rising])
	var capsule := _player.get_node("Capsule") as CollisionShape3D
	_expect(is_equal_approx((capsule.shape as CapsuleShape3D).height, original_height)
		and absf(_visual.get_vertical_correction()) < 0.002, "Rising restores the capsule and clears visual offset")


func _check_recoveries(presentation: FpsPresentation) -> void:
	presentation.set_physics_process(false)
	var speed := Vector3.FORWARD * 4.5
	var crouched_phase := _simulate_slide_exit(CharacterVisual.Motion.CROUCH, speed)
	var standing_phase := _simulate_slide_exit(CharacterVisual.Motion.GROUND, speed)
	_expect(crouched_phase > 0.30 and crouched_phase < standing_phase,
		"Crouched exit retains recovery and stops earlier than upright (%.2f vs %.2f)" % [
			crouched_phase, standing_phase])
	_visual.present(CharacterVisual.Motion.MANTLE, Vector3.ZERO, false, 0.7, 1.0 / 60.0, 0.36)
	_visual.present(CharacterVisual.Motion.MANTLE, Vector3.ZERO, false, 0.7, 1.0 / 60.0, 0.62)
	var filtered := _visual.get_animation_phase()
	_visual.present(CharacterVisual.Motion.MANTLE, Vector3.ZERO, false, 0.7, 1.0 / 60.0, 1.0)
	_expect(filtered > 0.36 and filtered < 0.62 and is_equal_approx(_visual.get_animation_phase(), 1.0),
		"Mantle smoothing absorbs phase changes and reaches the verified endpoint")


func _simulate_slide_exit(motion: CharacterVisual.Motion, speed: Vector3) -> float:
	for frame in range(13):
		_visual.present(CharacterVisual.Motion.SLIDE, speed, false, 1.0, 1.0 / 60.0)
	for frame in range(14):
		_visual.present(motion, speed, false, 0.0, 1.0 / 60.0)
	_expect(_visual.get_requested_clip() == CharacterVisual.SLIDE_EXIT,
		"Slide recovery remains visible beyond the old 80 ms cutoff")
	return _visual.get_animation_phase()


func _check_baked_contacts(presentation: FpsPresentation) -> void:
	presentation.set_physics_process(false)
	var mixer := _visual.get_node("AnimationTree") as AnimationTree
	mixer.active = false
	var animation_player := _visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for clip: StringName in [CharacterVisual.PRONE_IDLE, CharacterVisual.CRAWL,
			CharacterVisual.PRONE_ENTER, CharacterVisual.PRONE_EXIT, CharacterVisual.SLIDE_LOOP]:
		var bounds := _sample_clip(animation_player, clip)
		_expect(bounds.x > -0.045 and bounds.y < 0.060,
			"%s imported skinned Y range [%.3f, %.3f] m" % [clip, bounds.x, bounds.y])
	for clip: StringName in [CharacterVisual.TAKEOFF, CharacterVisual.NINJA_START]:
		var bounds := _sample_clip(animation_player, clip)
		_expect(bounds.x > -0.075 and bounds.y < 0.20,
			"%s imported impulse Y range [%.3f, %.3f] m" % [clip, bounds.x, bounds.y])


func _sample_clip(animation_player: AnimationPlayer, clip: StringName) -> Vector2:
	animation_player.play(clip)
	var duration := animation_player.get_animation(clip).length
	var bounds := Vector2(INF, -INF)
	for index in range(41):
		animation_player.seek(duration * float(index) / 40.0, true)
		_skeleton.force_update_all_bone_transforms()
		var height := _lowest_mesh_y()
		bounds.x = minf(bounds.x, height)
		bounds.y = maxf(bounds.y, height)
	return bounds


func _lowest_mesh_y() -> float:
	var matrices: Array[Transform3D] = []
	for index in _model.skin.get_bind_count():
		var bone := _model.skin.get_bind_bone(index)
		if bone < 0:
			bone = _skeleton.find_bone(_model.skin.get_bind_name(index))
		matrices.append(_skeleton.global_transform * _skeleton.get_bone_global_pose(bone)
			* _model.skin.get_bind_pose(index))
	var lowest := INF
	for surface in _model.mesh.get_surface_count():
		var data := _model.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var stride := weights.size() / points.size()
		for vertex in points.size():
			var height := 0.0
			for influence in stride:
				var entry := vertex * stride + influence
				if weights[entry] > 0.0001:
					height += weights[entry] * (matrices[bones[entry]] * points[vertex]).y
			lowest = minf(lowest, height)
	return lowest - _player.global_position.y


func _observe_lowest(count: int) -> float:
	var lowest := INF
	for frame in count:
		await physics_frame
		if frame % 2 == 0:
			lowest = minf(lowest, _lowest_mesh_y())
	return lowest


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)

