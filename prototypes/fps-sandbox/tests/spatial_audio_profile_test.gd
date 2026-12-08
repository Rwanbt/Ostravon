extends SceneTree

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var feedback := GunplayFeedback.new()
	root.add_child(feedback)
	var source := Node3D.new()
	root.add_child(source)
	feedback.attach_observed_source(source)
	_check_profile(feedback._world_audio, &"Gunshots", 8.0, 250.0, 0.0)
	_check_profile(feedback._world_reload_audio, &"Reloads", 2.0, 25.0, 0.0)
	_check_profile(feedback._world_handling_audio, &"Handling", 1.5, 15.0, 0.0)
	_check_profile(feedback._world_melee_audio, &"Melee", 2.0, 20.0, 0.0)
	_expect(feedback._world_audio.max_polyphony == GunplayFeedback.SHOT_POLYPHONY
		and feedback._world_audio.get_parent() == source, "Spatial shot voices retain their parent and polyphony")
	_expect(feedback._audio.bus == &"Gunshots" and feedback._audio is AudioStreamPlayer,
		"Local gunshot stays non-positioned on its own category")
	_expect(LabSpatialAudio.PROFILES.size() == LabAudioMix.DEFAULTS.size(),
		"Spatial profiles cover the eight existing categories")
	feedback.shot({"weapon_slot": GunplayWeapon.Slot.PISTOL}, 0.0, 0.25, 1)
	_expect(is_equal_approx(feedback._world_audio.max_db, LabAudioMix.event_gain_db(&"Gunshots", &"", 0.25)),
		"Close cap follows the event level instead of flattening quiet shots")
	_check_impact_reuse(feedback)
	feedback.set_occlusion_enabled(false)
	_expect(not feedback._world_audio.occlusion_enabled and not feedback._impacts[0].audio.occlusion_enabled,
		"Bypass reaches observed weapons and existing impact voices")
	feedback.impact({"normal": Vector3.UP, "position": Vector3.ZERO, "blocked": true}, 1.0, 1.0)
	_expect(feedback._impacts.size() == 2 and not feedback._impacts[1].audio.occlusion_enabled,
		"New impact slots inherit the session bypass")
	feedback.free()
	source.free()
	print("Spatial audio profiles: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _check_impact_reuse(feedback: GunplayFeedback) -> void:
	var event := {"normal": Vector3.UP, "position": Vector3.ZERO, "surface": &"concrete",
		"impact_kind": &"plate"}
	var original := feedback._impacts[0].audio
	feedback.impact(event, 1.0, 1.0)
	_check_profile(original, &"TargetHits", 5.0, 100.0, 0.0)
	_expect(original.stream == feedback._target_impact, "Target impact uses recorded plate bank")
	feedback.advance(GunplayFeedback.IMPACT_DURATION, 1.0)
	event["impact_kind"] = &"body"
	feedback.impact(event, 1.0, 0.5)
	_check_profile(original, &"BodyHits", 3.0, 40.0, 0.0)
	_expect(original.stream == feedback._body_impact
		and is_equal_approx(original.volume_db, LabAudioMix.event_gain_db(&"BodyHits", &"", 0.5)),
		"Reused body impact receives its own bank and gain")
	feedback.advance(GunplayFeedback.IMPACT_DURATION, 1.0)
	event["impact_kind"] = &""
	event["blocked"] = true
	feedback.impact(event, 1.0, 1.0)
	_check_profile(original, &"WorldImpacts", 4.0, 80.0, 0.0)
	_expect(feedback._impacts.size() == 1 and not original.playing,
		"Impact pool is reused and headless does not play audio")


func _check_profile(voice: AudioStreamPlayer3D, category: StringName,
		unit_size: float, distance: float, cap: float) -> void:
	_expect(voice.bus == category and is_equal_approx(voice.unit_size, unit_size)
		and is_equal_approx(voice.max_distance, distance) and is_equal_approx(voice.max_db - voice.volume_db, cap),
		"%s has its intended distance and close gain profile" % category)
	_expect(voice.attenuation_model == AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		and is_equal_approx(voice.attenuation_filter_cutoff_hz, 5000.0)
		and is_equal_approx(voice.attenuation_filter_db, -24.0),
		"%s retains inverse attenuation and the existing distance filter" % category)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
