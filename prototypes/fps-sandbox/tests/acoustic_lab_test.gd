extends SceneTree

const SCENE := "res://labs/acoustic_lab/acoustic_lab.tscn"
var _checks := 0
var _failed := 0
var _lab: AcousticLab


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var before := LabAudioMix.snapshot()
	var effects := AudioServer.get_bus_index(&"Effects")
	var count := AudioServer.get_bus_effect_count(effects)
	_expect(change_scene_to_file(SCENE) == OK, "Acoustic recipe scene loads")
	await scene_changed
	_lab = current_scene as AcousticLab
	await _sync()
	_expect(_lab != null and _lab.camera.current and _lab.feedback._world_audio != null,
		"Scene uses the real observed-shot feedback and listener")
	_expect(AudioServer.get_bus_effect_count(effects) == count + 1,
		"Lab capture is appended to the existing Effects chain")
	_expect(LabAudioMix.snapshot() == before and not _lab._busy,
		"Opening the recipe does not change trims or start audio")
	await _check_geometry()
	await _check_modes()
	_lab.queue_free()
	await process_frame
	await process_frame
	_expect(AudioServer.get_bus_effect_count(effects) == count and LabAudioMix.snapshot() == before,
		"Leaving the lab removes only its capture and preserves the mix")
	OS.delay_msec(150)
	await process_frame
	print("Acoustic lab: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _check_geometry() -> void:
	var geo := _lab.geometry
	_expect(_paths().is_empty(), "Open reference has no geometric reflection")
	geo.set_distance_index(5)
	_lab._sync_positions()
	_expect(is_equal_approx(geo.source_position.distance_to(geo.listener_position()), 251.0),
		"Distance control reaches beyond the 250 m gunshot presentation range")
	geo.set_source_side(-1)
	_expect(geo.source_position.x < 0, "Left reference moves the actual audio emitter")
	_lab.select_scenario(AcousticLabGeometry.Scenario.FACADE)
	await _sync()
	_expect(not _paths().is_empty(), "Outdoor facade produces a real reflected path")
	_lab.select_scenario(AcousticLabGeometry.Scenario.REFLECTION)
	await _sync()
	var reflected := _paths()
	_expect(not reflected.is_empty() and reflected[0].point.x > 0.0, "Blocked source has a right-side return")
	geo.set_reflector_enabled(false)
	await _sync()
	_expect(_paths().is_empty(), "Removing reflector removes the valid side return")
	geo.set_reflector_enabled(true)
	geo.set_reflector_material(&"fabric")
	await _sync()
	_expect(not _paths().is_empty() and _paths()[0].surface == &"fabric", "Material control updates actual hit surface")
	_lab.select_scenario(AcousticLabGeometry.Scenario.CORNER)
	await _sync()
	_expect(not _detours().is_empty(), "Finite corner has a valid free-space detour")
	_lab.select_scenario(AcousticLabGeometry.Scenario.DOOR)
	await _sync()
	_expect(not _detours().is_empty(), "Offset opening admits an indirect path")
	geo.set_door_open(false)
	await _sync()
	_expect(_detours().is_empty(), "Closing real door invalidates the opening")
	geo.set_door_open(true)
	await _sync()
	_expect(not _detours().is_empty(), "Reopening restores the path")
	_lab.select_scenario(AcousticLabGeometry.Scenario.ROOM)
	geo.set_door_open(false)
	await _sync()
	var closed := _late()
	_expect(closed.connected > 0 and closed.openness == 0.0, "Closed concrete room has a late field")
	geo.set_door_open(true)
	await _sync()
	_expect(_late().openness > closed.openness, "Opening rear changes sampled escape")
	geo.set_outside(true)
	_lab._sync_positions()
	await _sync()
	_expect(_late().openness > closed.openness, "Exterior listener changes geometric environment")
	_lab.select_scenario(AcousticLabGeometry.Scenario.WAREHOUSE)
	await _sync()
	_expect(_late().path.get("bus") == &"AcousticLateLong", "Large metal volume uses long late route")
	_lab.select_scenario(AcousticLabGeometry.Scenario.TUNNEL)
	await _sync()
	_expect(_late().connected > 0 and _late().openness > 0.0, "Open-ended tunnel is not a closed room")
	_lab.select_scenario(AcousticLabGeometry.Scenario.ABSORBENT)
	await _sync()
	_expect(_late().path.get("amplitude", 0.0) < closed.path.get("amplitude", 0.0),
		"Small fabric room absorbs more than concrete reference")


func _check_modes() -> void:
	_lab.select_scenario(AcousticLabGeometry.Scenario.REFLECTION)
	_lab.select_mode(AcousticLab.Mode.CLEAR)
	_expect(not LabEarlyReflections.any_enabled(_lab) and not _lab.feedback._world_audio.occlusion_enabled,
		"Clear mode disables all propagation processing")
	_lab.select_mode(AcousticLab.Mode.OCCLUSION)
	_expect(not LabEarlyReflections.any_enabled(_lab) and _lab.feedback._world_audio.occlusion_enabled,
		"Occlusion-only mode isolates the direct path")
	_lab.select_mode(AcousticLab.Mode.FULL)
	_expect(LabEarlyReflections.enabled(_lab) and LabEarlyReflections.detours_enabled(_lab)
		and LabEarlyReflections.late_enabled(_lab) and LabEarlyReflections.cache_enabled(_lab),
		"Full mode enables all indirect contributions and cache")
	_lab.select_mode(AcousticLab.Mode.UNCACHED)
	_expect(LabEarlyReflections.any_enabled(_lab) and not LabEarlyReflections.cache_enabled(_lab),
		"Uncached mode preserves propagation and bypasses cache")
	_lab.select_mode(AcousticLab.Mode.FULL)
	await _lab.play_reference()
	var report: Dictionary = _lab._last_measurement
	_expect(not report.is_empty() and report.sample.ends_with("shot_1.wav")
		and report.paths.size() > 0 and not _lab._busy, "Reference playback produces a report through the actual renderer")
	_expect(report.schema_version == 1 and report.mix == LabAudioMix.snapshot()
		and report.diagnostics.raycasts > 0, "Report carries reproducible sample, mix and diagnostic metadata")


func _paths() -> Array:
	return LabReflectionGeometry.find_paths(root.world_3d.direct_space_state, _lab.geometry.source_position,
		_lab.geometry.listener_position(), 30.0, [], true).paths


func _detours() -> Array:
	return LabIndirectGeometry.find_path(root.world_3d.direct_space_state, _lab.geometry.source_position,
		_lab.geometry.listener_position()).paths


func _late() -> Dictionary:
	return LabLateFieldGeometry.estimate(root.world_3d.direct_space_state, _lab.geometry.source_position,
		_lab.geometry.listener_position(), LabSpatialAudio.PROFILES[&"Gunshots"])


func _sync() -> void:
	await physics_frame
	await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
