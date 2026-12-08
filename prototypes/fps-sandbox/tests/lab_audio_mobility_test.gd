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
	await _place()
	_weapon.set_equipped(true)
	_player.set_move_intent(Vector2.UP, true, false)
	await _frames(70)
	var armed := _player.horizontal_speed
	await _place()
	_weapon.set_equipped(false)
	_player.set_move_intent(Vector2.UP, true, false)
	await _frames(70)
	var free := _player.horizontal_speed
	_expect(absf(armed - _player.sprint_speed * _player.armed_sprint_multiplier) < 0.15, "Armed sprint reaches its reduced target speed")
	_expect(absf(free - _player.sprint_speed) < 0.15 and free > armed * 1.10, "Holstering gives a measured sprint advantage")
	print("SPRINT armed=%.3f unarmed=%.3f m/s" % [armed, free])
	_player.set_move_intent(Vector2.ZERO, false, false)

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
	var count := _footsteps.steps
	_player.set_move_intent(Vector2.UP, false, true)
	await _frames(28)
	_expect(_player.swimming and _player.swim_pitch < -1.65 and absf(body.rotation.x - _player.swim_pitch) < 0.02, "Diving pitches the physical envelope and visible body together")
	_expect(_footsteps.steps == count, "Swimming and diving never produce land footsteps")
	_player.set_move_intent(Vector2.ZERO, false, false)
	await _place()
	_expect(not _player.swimming and absf(capsule.basis.y.y - 1.0) < 0.01 and absf(body.rotation.x) < 0.05 and not stroke.active, "Leaving water restores the upright envelope and land animation")
	_weapon.set_equipped(false)

func _check_mix() -> void:
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	panel.set_category_filter(&"audio_lab")
	var mixer := panel.find_child("LabAudioMix", true, false) as LabAudioMixPanel
	_expect(mixer != null and mixer.visible, "F1 exposes a dedicated audio mixer")
	var all_routed := true
	for bus: StringName in LabAudioMix.DEFAULTS:
		var index := AudioServer.get_bus_index(bus)
		all_routed = all_routed and index >= 0 and AudioServer.get_bus_send(index) == &"Effects"
	_expect(all_routed, "All eight category buses route through the existing Effects preference")
	var saved := LabAudioMix.snapshot()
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
