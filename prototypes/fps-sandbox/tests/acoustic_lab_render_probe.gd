extends SceneTree
## Real-time capture of the same visible lab and recorded reference
## the user can launch from the menu. Run with Dummy to avoid speaker output.

const SCENE := "res://labs/acoustic_lab/acoustic_lab.tscn"
var _lab: AcousticLab
var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Effects"), 0.0)
	if change_scene_to_file(SCENE) != OK:
		quit(1)
		return
	await scene_changed
	_lab = current_scene as AcousticLab
	root.audio_listener_enable_3d = true
	await _distance_and_direction()
	await _reflection_and_door()
	await _rooms()
	_lab.queue_free()
	await process_frame
	await create_timer(0.25).timeout
	print("Acoustic lab render: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _distance_and_direction() -> void:
	_lab.select_scenario(AcousticLabGeometry.Scenario.FIELD)
	_lab.select_mode(AcousticLab.Mode.CLEAR)
	var peaks: Array[float] = []
	for index in AcousticLabGeometry.DISTANCES.size():
		_lab.geometry.set_distance_index(index)
		_lab._sync_positions()
		var result := await _measure("distance_%d" % int(AcousticLabGeometry.DISTANCES[index]))
		peaks.append(float(result.peak))
	var decreasing := true
	for index in range(1, peaks.size()):
		decreasing = decreasing and peaks[index] < peaks[index - 1]
	_expect(decreasing and peaks[0] > 0.05 and peaks[-2] > 0.0001 and peaks[-1] < 0.00001,
		"Distance ladder decreases through 200 m and is silent beyond 250 m")
	_lab.geometry.set_distance_index(1)
	_lab.geometry.set_source_side(-1)
	_lab._sync_positions()
	var left := await _measure("left")
	_lab.geometry.set_source_side(1)
	_lab._sync_positions()
	var right := await _measure("right")
	_expect(left.left_norm > left.right_norm * 1.1 and right.right_norm > right.left_norm * 1.1,
		"Left and right positions reverse the captured stereo dominance")


func _reflection_and_door() -> void:
	_lab.select_scenario(AcousticLabGeometry.Scenario.FACADE)
	_lab.select_mode(AcousticLab.Mode.REFLECTIONS)
	var facade := await _measure("facade")
	_expect(facade.paths.size() > 0, "Outdoor facade is represented in the actual shot render")
	_lab.select_scenario(AcousticLabGeometry.Scenario.REFLECTION)
	_lab.select_mode(AcousticLab.Mode.OCCLUSION)
	var direct := await _measure("blocked_direct")
	_lab.select_mode(AcousticLab.Mode.REFLECTIONS)
	var reflected := await _measure("blocked_reflection")
	_expect(reflected.peak > direct.peak * 1.2 and reflected.right_norm > reflected.left_norm,
		"Blocked direct path gains a right-side reflected contribution")
	_lab.geometry.set_reflector_enabled(false)
	var removed := await _measure("reflector_removed")
	_expect(removed.paths.is_empty() and absf(removed.peak - direct.peak) < 0.003,
		"Removing the visible reflector restores the blocked direct reference")
	_lab.select_scenario(AcousticLabGeometry.Scenario.CORNER)
	_lab.select_mode(AcousticLab.Mode.DETOURS)
	var corner := await _measure("corner")
	_expect(corner.paths.size() == 1 and corner.paths[0].kind == &"detour",
		"Corner render includes a valid detour")
	_lab.select_scenario(AcousticLabGeometry.Scenario.DOOR)
	var opened := await _measure("door_open")
	_lab.geometry.set_door_open(false)
	var closed := await _measure("door_closed")
	_lab.geometry.set_door_open(true)
	var reopened := await _measure("door_reopened")
	_expect(opened.paths.size() == 1 and closed.paths.is_empty() and reopened.paths.size() == 1
		and opened.peak > closed.peak * 1.2 and absf(opened.peak - reopened.peak) < 0.003,
		"Opening, closing and reopening the real door changes and restores the rendered signal")


func _rooms() -> void:
	_lab.select_scenario(AcousticLabGeometry.Scenario.ROOM)
	_lab.geometry.set_door_open(false)
	_lab.select_mode(AcousticLab.Mode.FULL)
	var closed := await _measure("room_closed")
	_lab.geometry.set_door_open(true)
	var opened := await _measure("room_open")
	_lab.geometry.set_outside(true)
	_lab._sync_positions()
	var outside := await _measure("room_exterior")
	_expect(closed.late.connected > 0 and opened.late.openness > closed.late.openness
		and outside.late.openness > closed.late.openness,
		"Full playback records different room and exterior geometric responses")
	_lab.select_scenario(AcousticLabGeometry.Scenario.WAREHOUSE)
	var warehouse := await _measure("warehouse")
	_expect(warehouse.late.path.get("bus") == &"AcousticLateLong", "Warehouse render selects long reverb")
	_lab.select_scenario(AcousticLabGeometry.Scenario.TUNNEL)
	var tunnel := await _measure("tunnel")
	_expect(tunnel.late.connected > 0 and tunnel.late.openness > 0.0, "Tunnel render records open ends")
	_lab.select_scenario(AcousticLabGeometry.Scenario.ABSORBENT)
	var fabric := await _measure("absorbent")
	_expect(fabric.late.path.get("amplitude", 0.0) < closed.late.path.get("amplitude", 0.0),
		"Absorbent room reduces the geometric late amplitude")


func _measure(label: String) -> Dictionary:
	await _lab.play_reference()
	var result: Dictionary = _lab._last_measurement.duplicate(true)
	_expect(result.frames > 0 and result.peak <= db_to_linear(-1.0) + 0.015,
		"%s capture exists and respects limiter" % label)
	print("RECIPE %s peak=%.6f left=%.6f right=%.6f paths=%d late_connected=%d baseline=%.7f" % [
		label, result.peak, result.left_norm, result.right_norm, result.paths.size(),
		int(result.late.get("connected", 0)), result.baseline_peak])
	return result


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
