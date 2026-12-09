extends SceneTree

var _checks := 0
var _failed := 0
var _player: FpsController
var _visual: CharacterVisual
var _weapon: GunplayWeapon
var _footsteps: LabFootsteps

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])

func _frames(count: int) -> void:
	for frame in count:
		await physics_frame

func _place() -> void:
	_player.set_move_intent(Vector2.ZERO, false, false)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 20)))
	await _frames(18)

func _run() -> void:
	create_timer(50.0).timeout.connect(func(): quit(1))
	if change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_visual = _player.get_node("CharacterVisual") as CharacterVisual
	_weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	_footsteps = _player.get_node("SurfaceFootsteps") as LabFootsteps
	(_player.get_node("LocalInput") as LocalFpsInput).set_suspended(true)
	await _check_gait()
	await _check_sprint()
	await _check_swimming()
	_check_mix()
	print("Lab audio and mobility: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))

func _check_gait() -> void:
	var voice := _footsteps._audio
	_expect(voice.bus == &"Footsteps" and is_equal_approx(voice.unit_size, 10.0)
		and is_equal_approx(voice.max_distance, 25.0) and is_equal_approx(voice.max_db - voice.volume_db, 24.0)
		and voice.max_polyphony == 1, "Real lab footsteps use their own spatial profile and preserve near gain")
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-65, 0.09, -26)))
	await _frames(18)
	_weapon.set_equipped(false)
	_player.set_move_intent(Vector2.LEFT, false, false)
	await _frames(30)
	var events: Array[int] = []
	var listener := func(foot: int, _clip: StringName): events.append(foot)
	_visual.foot_contact.connect(listener)
	var start_count := _footsteps.steps
	var wraps := 0
	var phase := _visual.get_animation_phase()
	var previous_clip := _visual.get_requested_clip()
	var valid := previous_clip == CharacterVisual.JOG
	for frame in 180:
		await physics_frame
		var next := _visual.get_animation_phase()
		if next < phase: wraps += 1
		phase = next
		valid = valid and _visual.get_requested_clip() == previous_clip and _player.is_on_floor()
	var alternating := true
	for index in range(1, events.size()):
		alternating = alternating and events[index] != events[index - 1]
	_expect(valid and wraps >= 2, "Steady jogging samples at least two genuine animation cycles")
	_expect(events.size() > 0 and abs(events.size() - wraps * 2) <= 1 and alternating, "Two alternating contact markers per cycle, including loop seam")
	_expect(_footsteps.steps - start_count == events.size(), "Exactly one footstep event per grounded animation contact")
	print("GAIT cycles=%d contacts=%d sounds=%d over 3s" % [wraps, events.size(), _footsteps.steps - start_count])
	_player.set_move_intent(Vector2.ZERO, false, false)
	await _frames(35)
	var idle_count := _footsteps.steps
	await _frames(45)
	_expect(_footsteps.steps == idle_count, "Idle does not generate footsteps")
	_visual.foot_contact.disconnect(listener)
	_expect(CharacterVisual.crossed_contact(0.98, 0.03, 0.02) and not CharacterVisual.crossed_contact(0.03, 0.04, 0.02), "Contact crossing detects wrapped marker exactly once")

func _check_sprint() -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-20, 0.05, 42)))
	await _frames(18)
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	panel.set_category_filter(&"movement")
	var keys := panel.parameter_keys()
	var rows := panel.get_node("Panel/Margin/Layout/Parameters/Rows")
	_expect(keys.has(&"armed_sprint_multiplier") and rows.get_child(keys.find(&"armed_sprint_multiplier")).visible
		and rows.get_child(keys.find(&"sprint_speed")).visible, "Both sprint controls are visible under F1 movement")
	panel.set_parameter(&"sprint_speed", 8.0)
	panel.set_parameter(&"armed_sprint_multiplier", 0.75)
	_expect(is_equal_approx(_player.sprint_speed, 8.0) and is_equal_approx(_player.armed_sprint_multiplier, 0.75), "Panel writes both sprint settings to the controller")
	_weapon.set_equipped(true)
	_player.set_move_intent(Vector2.RIGHT, true, false)
	await _frames(65)
	var armed := _player.horizontal_speed
	# Deliver the actual holster input through the viewport while sprinting.
	var local := _player.get_node("LocalInput") as LocalFpsInput
	local.set_suspended(false)
	local.set_capture(true)
	local.set_suspended(true)
	_player.set_move_intent(Vector2.RIGHT, true, false)
	var event := InputEventAction.new()
	event.action = &"holster_weapon"
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventAction.new()
	event.action = &"holster_weapon"
	event.pressed = false
	Input.parse_input_event(event)
	await _frames(65)
	var free := _player.horizontal_speed
	_expect(not _weapon.equipped, "The actual holster input unequips the weapon")
	_expect(absf(armed - _player.sprint_speed * _player.armed_sprint_multiplier) < 0.15, "Armed sprint reaches its reduced target speed")
	_expect(absf(free - _player.sprint_speed) < 0.15 and free > armed * 1.25, "Holstering during a continuous sprint increases measured speed")
	print("SPRINT armed=%.3f unarmed=%.3f m/s" % [armed, free])
	_player.set_move_intent(Vector2.ZERO, false, false)
	panel.apply_profile(MovementProfiles.ORIGINAL)

func _check_swimming() -> void:
	var pool := current_scene.get_node("Zones/GunplayLab/WorldPhysics/DeepPool") as LabFluidVolume
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(pool.global_position.x - 3.0, pool.surface_height() - 1.5, pool.global_position.z + 2.0)))
	var presentation := _player.get_node("Presentation") as FpsPresentation
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	_weapon.set_equipped(true)
	await _frames(110)
	var capsule := _player.get_node("Capsule") as CollisionShape3D
	var body := _visual.get_node("Body") as Node3D
	var stroke := _visual.find_child("SwimStroke", true, false) as LabSwimPose
	_expect(_player.swimming and absf(capsule.basis.y.y) < 0.2 and absf(body.rotation.x) > 1.3, "Surface swimming uses a horizontal collision shape and model")
	_expect(stroke.active and not _weapon.can_act(), "Swim stroke is active and both hands are reserved for swimming")
	await _check_swim_anatomy(stroke)
	var count := _footsteps.steps
	_player.set_move_intent(Vector2.UP, false, true)
	await _frames(28)
	_expect(_player.swimming and _player.swim_pitch < -1.65 and absf(body.rotation.x - _player.swim_pitch) < 0.02, "Diving pitches the physical envelope and visible body together")
	_expect(_footsteps.steps == count, "Swimming and diving never produce land footsteps")
	_player.set_move_intent(Vector2.ZERO, false, false)
	await _place()
	_expect(not _player.swimming and absf(capsule.basis.y.y - 1.0) < 0.01 and absf(body.rotation.x) < 0.05 and not stroke.active, "Leaving water restores the upright envelope and land animation")
	_weapon.set_equipped(false)

func _bone(rig: Skeleton3D, name: String) -> Vector3:
	return rig.get_bone_global_pose(rig.find_bone(name)).origin

func _check_swim_anatomy(stroke: LabSwimPose) -> void:
	var rig := stroke.get_skeleton()
	var measurements := {"frames": 0, "clear": true, "ankle": 0.0, "elbow": 0.0,
		"reach": -INF, "push": INF, "recovery": INF, "catch": -INF}
	var inspect := func():
		var pelvis := _bone(rig, "pelvis")
		var chest := _bone(rig, "spine_03")
		measurements.frames += 1
		for suffix: String in ["_l", "_r"]:
			var shoulder := _bone(rig, "upperarm" + suffix)
			var elbow := _bone(rig, "lowerarm" + suffix)
			var wrist := _bone(rig, "hand" + suffix)
			var fingers := _bone(rig, "middle_01" + suffix)
			var ankle := _bone(rig, "foot" + suffix)
			var calf := _bone(rig, "calf" + suffix)
			var toes := _bone(rig, "ball" + suffix)
			measurements.ankle = maxf(measurements.ankle, rad_to_deg((ankle - calf).angle_to(toes - ankle)))
			measurements.elbow = maxf(measurements.elbow, rad_to_deg((elbow - shoulder).angle_to(wrist - elbow)))
			# Geometric clearance proxy for the torso, not a mesh collision test.
			# Sample the upper arm beyond the shoulder joint, the forearm and hand.
			for segment: Array in [[shoulder.lerp(elbow, 0.35), elbow], [elbow, wrist], [wrist, fingers]]:
				for step in 6:
					var point: Vector3 = segment[0].lerp(segment[1], step / 5.0)
					var t := (point.y - pelvis.y) / (chest.y - pelvis.y)
					if t >= 0.0 and t <= 1.0:
						var center := pelvis.lerp(chest, t)
						measurements.clear = measurements.clear and (absf(point.x - center.x) >= 0.17 or absf(point.z - center.z) >= 0.16)
			var relative := wrist - shoulder
			measurements.reach = maxf(measurements.reach, relative.y)
			measurements.push = minf(measurements.push, relative.y)
			measurements.recovery = minf(measurements.recovery, relative.z)
			measurements.catch = maxf(measurements.catch, relative.z)
	_player.set_move_intent(Vector2.UP, false, false)
	await _frames(30)
	stroke.modification_processed.connect(inspect)
	await _frames(120)
	stroke.modification_processed.disconnect(inspect)
	_expect(measurements.frames >= 60 and measurements.clear, "Two full stroke cycles keep sampled arm segments outside a torso clearance proxy")
	_expect(measurements.ankle < 25.0, "Both feet extend along the shins throughout the sampled swim cycle")
	_expect(measurements.elbow < 155.0 and measurements.reach > 0.40 and measurements.push < -0.38
		and measurements.recovery < -0.20 and measurements.catch > 0.28, "Stroke contains reach, catch, push and recovery with bounded elbow flexion")
	print("SWIM frames=%d clear=%s ankle_max=%.2f elbow_max=%.2f reach=%.3f push=%.3f recovery=%.3f catch=%.3f" % [
		measurements.frames, measurements.clear, measurements.ankle, measurements.elbow,
		measurements.reach, measurements.push, measurements.recovery, measurements.catch])

func _check_mix() -> void:
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	panel.set_category_filter(&"audio_lab")
	var mixer := panel.find_child("LabAudioMix", true, false) as LabAudioMixPanel
	_expect(mixer != null and mixer.visible, "F1 exposes a dedicated audio mixer")
	var toggle := mixer.find_child("Occlusion", true, false) as CheckButton
	var feedback := _weapon.find_child("Feedback", true, false) as GunplayFeedback
	_expect(toggle != null and feedback != null and toggle.button_pressed, "F1 exposes the session occlusion A/B switch")
	if toggle != null and feedback != null:
		var mix_before := LabAudioMix.snapshot()
		toggle.button_pressed = false
		_expect(not feedback._impacts[0].audio.occlusion_enabled and LabAudioMix.snapshot() == mix_before,
			"F1 bypass changes spatial processing without changing category trims")
		toggle.button_pressed = true
		_expect(feedback._impacts[0].audio.occlusion_enabled, "F1 restores acoustic processing")
	var reflections := mixer.find_child("EarlyReflections", true, false) as CheckButton
	_expect(reflections != null and reflections.button_pressed, "F1 exposes independent early-reflection bypass")
	if reflections != null and feedback != null:
		var mix_before := LabAudioMix.snapshot()
		reflections.button_pressed = false
		_expect(not LabEarlyReflections.enabled(feedback) and feedback._impacts[0].audio.occlusion_enabled
			and LabAudioMix.snapshot() == mix_before, "Reflection bypass preserves occlusion and the category mix")
		reflections.button_pressed = true
		_expect(LabEarlyReflections.enabled(feedback) and LabEarlyReflections.existing(feedback) == null,
			"Enabling reflections does not allocate audio voices until a real shot")
	var detours := mixer.find_child("IndirectPaths", true, false) as CheckButton
	_expect(detours != null and detours.button_pressed, "F1 exposes independent indirect path bypass")
	if detours != null and feedback != null:
		var mix_before := LabAudioMix.snapshot()
		detours.button_pressed = false
		_expect(not LabEarlyReflections.detours_enabled(feedback) and LabEarlyReflections.enabled(feedback)
			and feedback._impacts[0].audio.occlusion_enabled and LabAudioMix.snapshot() == mix_before,
			"Indirect path bypass preserves other acoustic contributions and mix")
		detours.button_pressed = true
		_expect(LabEarlyReflections.detours_enabled(feedback) and LabEarlyReflections.existing(feedback) == null,
			"Enabling indirect paths does not allocate a pool before the first shot")
	var materials := mixer.find_child("AcousticMaterials", true, false) as CheckButton
	_expect(materials != null and materials.button_pressed, "F1 exposes independent material response bypass")
	if materials != null and feedback != null:
		var mix_before := LabAudioMix.snapshot()
		materials.button_pressed = false
		_expect(not LabEarlyReflections.materials_enabled(feedback) and LabEarlyReflections.enabled(feedback)
			and LabEarlyReflections.detours_enabled(feedback) and LabAudioMix.snapshot() == mix_before,
			"Material response bypass preserves other paths and mix")
		materials.button_pressed = true
		_expect(LabEarlyReflections.materials_enabled(feedback) and LabEarlyReflections.existing(feedback) == null,
			"Enabling materials does not allocate a pool before the first shot")

	var late := mixer.find_child("AcousticLateField", true, false) as CheckButton
	_expect(late != null and not late.button_pressed, "F1 exposes opt-in late field A/B")
	if late != null and feedback != null:
		var mix_before := LabAudioMix.snapshot()
		late.button_pressed = true
		_expect(LabEarlyReflections.late_enabled(feedback) and LabEarlyReflections.existing(feedback) == null,
			"Enabling late field does not allocate a pool before the first shot")
		late.button_pressed = false
		_expect(not LabEarlyReflections.late_enabled(feedback) and LabEarlyReflections.enabled(feedback)
			and LabEarlyReflections.materials_enabled(feedback) and LabAudioMix.snapshot() == mix_before,
			"Late bypass preserves early material processing and category mix")

	var cache := mixer.find_child("AcousticCache", true, false) as CheckButton
	_expect(cache != null and cache.button_pressed, "F1 exposes independent cache A/B")
	if cache != null and feedback != null:
		var mix_before := LabAudioMix.snapshot()
		cache.button_pressed = false
		_expect(not LabEarlyReflections.cache_enabled(feedback) and LabEarlyReflections.enabled(feedback)
			and LabAudioMix.snapshot() == mix_before, "Cache bypass changes neither paths nor mix")
		cache.button_pressed = true
		_expect(LabEarlyReflections.cache_enabled(feedback) and LabEarlyReflections.existing(feedback) == null,
			"Cache A/B does not allocate any voices before a real shot")
	var acoustic_stats := mixer.find_child("AcousticDiagnostics", true, false) as Label
	_expect(acoustic_stats != null and acoustic_stats.text.contains("aucun tir traité")
		and LabEarlyReflections.existing(feedback) == null, "Diagnostics are available without allocating an audio renderer")

	var all_routed := true
	for bus: StringName in LabAudioMix.DEFAULTS:
		var index := AudioServer.get_bus_index(bus)
		all_routed = all_routed and index >= 0 and AudioServer.get_bus_send(index) == &"Effects"
	_expect(all_routed, "All eight category buses route through the existing Effects preference")
	var saved := LabAudioMix.snapshot()
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	_expect(is_equal_approx(LabAudioMix.gain(&"Gunshots"), 6.0), "Default shots reproduce the preferred existing +6 dB setting")
	LabAudioMix.set_gain(&"Gunshots", 12.0)
	var extended := JSON.stringify(LabAudioMix.snapshot())
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	_expect(LabAudioMix.import_json(extended) and is_equal_approx(LabAudioMix.gain(&"Gunshots"), 12.0), "Gunshots have 6 dB additional trim and the extended profile round trips")
	LabAudioMix.apply(saved)
	LabAudioMix.set_gain(&"Gunshots", -7.0)
	_expect(is_equal_approx(LabAudioMix.gain(&"Gunshots"), -7.0) and is_equal_approx(LabAudioMix.gain(&"Footsteps"), float(saved[&"Footsteps"])), "Changing gunshot level leaves footsteps independent")
	var exported := JSON.stringify(LabAudioMix.snapshot())
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	_expect(LabAudioMix.import_json(exported) and is_equal_approx(LabAudioMix.gain(&"Gunshots"), -7.0), "Shared JSON round trips the development mix")
	_expect(not LabAudioMix.import_json('{"Gunshots":1000}') and is_equal_approx(LabAudioMix.gain(&"Gunshots"), -7.0), "Malformed or out-of-range imports leave the mix unchanged")
	var saved_ok := LabAudioMix.save_mix() == OK
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	_expect(saved_ok and LabAudioMix.load_mix() == OK and is_equal_approx(LabAudioMix.gain(&"Gunshots"), -7.0), "Mix can be saved and loaded locally")
	LabAudioMix.apply(saved)
	panel.set_category_filter(&"all")
	_expect(not mixer.visible, "Audio mixer hides when returning to other calibration categories")
	_expect(RecordedAudio.BANKS[&"concrete"].size() == 8 and RecordedAudio.footstep_bank(&"concrete") == &"concrete", "Eight single-event dry concrete clips are the active hard-floor bank")
