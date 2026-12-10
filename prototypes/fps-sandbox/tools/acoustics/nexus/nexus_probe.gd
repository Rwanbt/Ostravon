extends SceneTree
## Runs exclusively inside an isolated Nexus test project.

const BASELINE_SECONDS := 1.0
const IMPULSE_SECONDS := 0.05
const CLIP_SECONDS := 0.12
const AMPLITUDE_S16 := 4096
const RESPONSE_SECONDS := 1.0
const DIRECTIONS := {
	"left": Vector3(-8.0, 0.0, -6.0),
	"right": Vector3(8.0, 0.0, -6.0),
	"front": Vector3(0.0, 0.0, -10.0),
	"rear": Vector3(0.0, 0.0, 10.0),
	"above": Vector3(0.0, 8.0, -6.0),
	"below": Vector3(0.0, -8.0, -6.0),
}

var _output_dir := ""
var _mode := "nexus"
var _direction := "left"
var _geometry := "floor"
var _check_virtual := false
var _reference_dir := ""
var _reference: Dictionary = {}
var _response_seconds := RESPONSE_SECONDS
var _active_fixture_count := 0
var _material_mapping: Dictionary = {}
var _tracer := "default"
var _static_snapshot := false
var _reflection_type := 0
var _wet_bus := &"ResonanceWet"
var _wet_capture: AudioEffectCapture


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _read_arguments():
		_fail("Expected --out=/empty/directory --mode=nexus|godot|passthrough --direction=left|right|front|rear|above|below")
		return
	var runtime: Node = null
	if _mode != "godot":
		if not ClassDB.class_exists(&"ResonanceRuntime"):
			_fail("Nexus GDExtension classes unavailable")
			return
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, &"Effects")
		# Godot processes buses from right to left. Pre-create the wet bus after
		# Effects so Nexus cannot move it ahead of its send destination.
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, _wet_bus)
		runtime = ClassDB.instantiate(&"ResonanceRuntime") as Node
		var config := ResonanceRuntimeConfig.new()
		config.bus = &"Effects"
		config.reverb_bus_name = _wet_bus
		config.scene_type = 1 if _tracer == "embree" else 0
		config.reflection_type = _reflection_type
		config.direct_binaural = true
		config.pathing_enabled = false
		if not _reference.is_empty() and int(_reference.get("mode_index", 0)) != 0:
			config.realtime_rays = 128
		runtime.set("runtime", config)
		root.add_child(runtime)
	else:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, &"Effects")
	var camera := Camera3D.new()
	if not _reference.is_empty():
		camera.position = _vec(_reference["listener_m"])
		var forward := _vec(_reference["listener_forward"]).normalized()
		var up := _vec(_reference["listener_up"]).normalized()
		var right := forward.cross(up).normalized()
		camera.basis = Basis(right, right.cross(forward).normalized(), -forward)
	root.add_child(camera)
	camera.current = true
	root.audio_listener_enable_3d = true
	if runtime != null:
		camera.add_child(ClassDB.instantiate(&"ResonanceListener"))
	if runtime != null and _geometry == "floor":
		# The default Phonon tracer requires a committed triangle mesh before it starts simulation.
		var reference_floor := MeshInstance3D.new()
		var floor_mesh := BoxMesh.new()
		floor_mesh.size = Vector3(200.0, 0.5, 200.0)
		reference_floor.mesh = floor_mesh
		reference_floor.position = Vector3(0.0, -20.0, 0.0)
		root.add_child(reference_floor)
		reference_floor.add_child(ClassDB.instantiate(&"ResonanceStaticGeometry"))
		await create_timer(0.5).timeout
	if runtime != null and not _reference.is_empty():
		if not _replay_fixtures():
			_fail("Cannot recreate reference acoustic fixtures")
			return
		await create_timer(0.5).timeout
	var capture := AudioEffectCapture.new()
	capture.buffer_length = BASELINE_SECONDS + _response_seconds + 4.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Effects"), capture, 0)
	if runtime != null:
		var wet_index := AudioServer.get_bus_index(_wet_bus)
		if wet_index <= AudioServer.get_bus_index(&"Effects") or AudioServer.get_bus_send(wet_index) != &"Effects":
			_fail("Invalid wet bus routing")
			return
		_wet_capture = AudioEffectCapture.new()
		_wet_capture.buffer_length = capture.buffer_length
		AudioServer.add_bus_effect(wet_index, _wet_capture)
	var player: AudioStreamPlayer3D
	if _mode == "godot":
		player = AudioStreamPlayer3D.new()
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	else:
		player = ClassDB.instantiate(&"ResonancePlayer") as AudioStreamPlayer3D
		if _mode == "nexus":
			var player_config := ResonancePlayerConfig.new()
			player_config.direct_binaural_override = 1
			var mode_index := int(_reference.get("mode_index", 0))
			var full_processing := not _reference.is_empty() and mode_index != 0
			player_config.reflections_enabled = full_processing and mode_index in [2, 4, 5, 6, 7]
			player_config.simulation_occlusion_enabled = full_processing
			player_config.simulation_transmission_enabled = full_processing
			player_config.air_absorption_enabled = full_processing
			player.set("player_config", player_config)
	player.bus = &"Effects"
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	player.position = _vec(_reference["source_m"]) if not _reference.is_empty() else DIRECTIONS[_direction]
	var rate := int(AudioServer.get_mix_rate())
	if not _reference.is_empty() and int(_reference["sample_rate_hz"]) != rate:
		_fail("Reference and actual mix rate differ (%d != %d Hz)" % [int(_reference["sample_rate_hz"]), rate])
		return
	var stimulus := _impulse(rate)
	if not _reference.is_empty():
		var raw_stimulus := FileAccess.get_file_as_bytes(_reference_dir.path_join("stimulus.s16le"))
		if raw_stimulus.size() != roundi(CLIP_SECONDS * rate) * 2:
			_fail("Reference stimulus size does not match expected impulse length")
			return
		stimulus.data = raw_stimulus
	player.set("stream", stimulus)
	root.add_child(player)
	await create_timer(0.5).timeout
	capture.clear_buffer()
	if _wet_capture != null:
		_wet_capture.clear_buffer()
	var discarded_before := capture.get_discarded_frames()
	var wet_discarded_before := _wet_capture.get_discarded_frames() if _wet_capture != null else 0
	await create_timer(BASELINE_SECONDS).timeout
	var baseline := capture.get_buffer(capture.get_frames_available())
	var wet_baseline := PackedVector2Array()
	if _wet_capture != null:
		wet_baseline = _wet_capture.get_buffer(_wet_capture.get_frames_available())
		_wet_capture.clear_buffer()
	capture.clear_buffer()
	var started := Time.get_ticks_usec()
	player.play()
	await create_timer(0.06).timeout
	var playback := player.get_stream_playback()
	var internal_playback: AudioStreamPlayback = player.call("get_inner_stream_playback") if _mode != "godot" else playback
	var diagnostics := {
		"playing_at_60ms": player.playing,
		"stream_playback_class": playback.get_class() if playback != null else "<null>",
		"inner_playback_class": internal_playback.get_class() if internal_playback != null else "<null>",
		"stream_playback_is_playing": playback.is_playing() if playback != null else null,
		"inner_playback_is_playing": internal_playback.is_playing() if internal_playback != null else null,
		"playback_position_seconds": playback.get_playback_position() if playback != null and _mode != "nexus" else null,
		"inner_playback_position_seconds": internal_playback.get_playback_position() if internal_playback != null else null,
	}
	if _check_virtual and playback != null:
		diagnostics["checked_native_playback_position_seconds"] = playback.get_playback_position()
	if _mode != "godot":
		var raw: Dictionary = player.call("get_audio_instrumentation")
		for key in ["mix_calls", "blocks_processed", "audio_thread_id", "zero_input_count", "output_underrun", "param_sync_count", "polyphony_voice_count"]:
			diagnostics[key] = raw.get(key)
		diagnostics["spatial_output_ready"] = player.call("is_spatial_output_ready")
		diagnostics["source_outputs_at_60ms"] = player.call("get_outputs")
		var server: Object = Engine.get_singleton("ResonanceServer")
		if server != null:
			diagnostics["simulating"] = server.call("is_simulating")
			diagnostics["triangles"] = server.call("get_global_triangle_count")
	await create_timer(_response_seconds).timeout
	var response := capture.get_buffer(capture.get_frames_available())
	var wet_response := PackedVector2Array()
	if _wet_capture != null:
		wet_response = _wet_capture.get_buffer(_wet_capture.get_frames_available())
	var elapsed := Time.get_ticks_usec() - started
	if _mode != "godot":
		diagnostics["initial_mix_calls"] = diagnostics.get("mix_calls")
		var final_raw: Dictionary = player.call("get_audio_instrumentation")
		diagnostics["native_audio_final"] = final_raw
		diagnostics["source_outputs_final"] = player.call("get_outputs")
		diagnostics["wet_activator"] = runtime.call("get_activator_instrumentation")
		diagnostics["wet_send_active"] = player.call("is_reverb_send_active")
		for key in ["mix_calls", "blocks_processed", "audio_thread_id", "zero_input_count", "output_underrun", "param_sync_count", "polyphony_voice_count", "block_time_total_us", "max_block_time_us", "late_mix_count", "mix_frames_min", "mix_frames_max", "last_output_rms"]:
			diagnostics[key] = final_raw.get(key)
		var final_server: Object = Engine.get_singleton("ResonanceServer")
		if final_server != null:
			diagnostics["simulating_final"] = final_server.call("is_simulating")
			diagnostics["triangles_final"] = final_server.call("get_global_triangle_count")
			diagnostics["simulation_worker"] = final_server.call("get_simulation_worker_timing")
			diagnostics["convolution_audio"] = final_server.call("get_convolution_audio_timing")
			diagnostics["tracer_profile"] = final_server.call("get_simulation_tracer_profile")
	var discarded := capture.get_discarded_frames() - discarded_before
	var wet_discarded := _wet_capture.get_discarded_frames() - wet_discarded_before if _wet_capture != null else 0
	# GDScript scalars accumulate as float64; Vector2 is float32 in the
	# standard Godot build and can drift after summing thousands of frames.
	var energy_left := 0.0
	var energy_right := 0.0
	var peak := Vector2.ZERO
	for frame in response:
		energy_left += float(frame.x) * float(frame.x)
		energy_right += float(frame.y) * float(frame.y)
		peak.x = maxf(peak.x, absf(frame.x))
		peak.y = maxf(peak.y, absf(frame.y))
	var audible := energy_left > 0.0 or energy_right > 0.0
	var valid := audible and discarded == 0 and not baseline.is_empty() and not response.is_empty()
	if _mode == "nexus" and int(diagnostics.get("mix_calls", 0)) <= 0:
		valid = false
	if _wet_capture != null and (wet_discarded != 0 or wet_baseline.is_empty() or wet_response.is_empty()):
		valid = false
	var metadata := {
		"schema_version": 1,
		"backend": "nexus_resonance_1.2.0" if _mode == "nexus" else "godot_control",
		"capture_mode": _mode,
		"direction": _direction,
		"sample_format": "f32le_interleaved_stereo",
		"capture_bus": "Effects/pre_limiter",
		"sample_rate_hz": rate,
		"baseline_frames": baseline.size(),
		"response_frames": response.size(),
		"requested_capture_seconds": _response_seconds,
		"elapsed_usec": elapsed,
		"discarded_frames": discarded,
		"stimulus_format": "s16le_mono",
		"stimulus_amplitude_s16": AMPLITUDE_S16,
		"stimulus_offset_frames": roundi(IMPULSE_SECONDS * rate),
		"stimulus_frames": roundi(CLIP_SECONDS * rate),
		"source_m": _reference["source_m"] if not _reference.is_empty() else [player.position.x, player.position.y, player.position.z],
		"fixtures": _reference["fixtures"] if not _reference.is_empty() else ({"reference_floor": {"type": "BoxMesh", "size_m": [200.0, 0.5, 200.0], "center_m": [0.0, -20.0, 0.0], "acoustic_geometry": "ResonanceStaticGeometry"}} if _mode != "godot" and _geometry == "floor" else {}),
		"listener_m": _reference["listener_m"] if not _reference.is_empty() else [0.0, 0.0, 0.0],
		"listener_forward": _reference["listener_forward"] if not _reference.is_empty() else [0.0, 0.0, -1.0],
		"listener_up": _reference["listener_up"] if not _reference.is_empty() else [0.0, 1.0, 0.0],
		"scenario_index": _reference.get("scenario_index", -1),
		"mode_index": _reference.get("mode_index", -1),
		"mode_label": _reference.get("mode_label", "isolated smoke"),
		"geometry": _reference.get("geometry", {}),
		"backend_settings": {"scene_type_requested": _tracer, "direct_binaural": true,
			"pathing_enabled": false, "material_presets": _material_mapping,
			"static_snapshot_control": _static_snapshot, "reflection_type": _reflection_type,
			"wet_bus": str(_wet_bus) if runtime != null else "", "wet_bus_send": "Effects" if runtime != null else "",
			"active_mesh_fixtures": _active_fixture_count,
			"realtime_rays": 128 if not _reference.is_empty() and int(_reference.get("mode_index", 0)) != 0 else 0,
			"capture_stage": "Effects/pre_limiter (combined direct and routed wet)" if runtime != null else "Effects/pre_limiter", "gain_mapping": "ResonancePlayer 0 dB; native attenuation and HRTF; no additional Godot spatial panning",
			"native_library_sha256": FileAccess.get_sha256("res://addons/nexus_resonance/bin/linux/libnexus_resonance.so") if _mode != "godot" else "",
			"native_plugin_patch": "unattested; match library digest to rebuilt binary"},
		"godot": Engine.get_version_info().string,
		"energy": [energy_left, energy_right],
		"peak": [peak.x, peak.y],
		"valid": valid,
		"invalid_reason": "" if valid else "zero_or_missing_audio_or_native_mix_or_discarded_frames_including_wet",
		"diagnostics": diagnostics,
	}
	var saved := _save("baseline.f32le", baseline.to_byte_array()) \
		and _save("response.f32le", response.to_byte_array()) \
		and _save("stimulus.s16le", stimulus.data) \
		and _save("metadata.json", JSON.stringify(metadata, "  ").to_utf8_buffer())
	if _wet_capture != null:
		saved = saved and _save("wet-baseline.f32le", wet_baseline.to_byte_array()) \
			and _save("wet-response.f32le", wet_response.to_byte_array()) \
			and _save("wet-metadata.json", JSON.stringify({"sample_rate_hz": rate,
				"baseline_frames": wet_baseline.size(), "response_frames": wet_response.size(),
				"discarded_frames": wet_discarded, "bus_index": AudioServer.get_bus_index(_wet_bus),
				"destination_index": AudioServer.get_bus_index(&"Effects")}, "  ").to_utf8_buffer())
	if runtime != null:
		runtime.call("prepare_for_shutdown")
	await create_timer(0.2).timeout
	player.queue_free()
	camera.queue_free()
	if runtime != null:
		runtime.queue_free()
	await process_frame
	print("NEXUS_PROBE mode=", _mode, " direction=", _direction, " valid=", valid,
		" energy=", Vector2(energy_left, energy_right), " mix_calls=", diagnostics.get("mix_calls"))
	if not saved:
		_fail("Cannot write complete audio capture")
		return
	quit(0 if valid else 2)


func _read_arguments() -> bool:
	return _parse_arguments(OS.get_cmdline_user_args())


func _parse_arguments(arguments: PackedStringArray) -> bool:
	for argument in arguments:
		var pair := argument.split("=", true, 1)
		if pair.size() != 2:
			return false
		match pair[0]:
			"--out": _output_dir = pair[1]
			"--mode": _mode = pair[1]
			"--direction": _direction = pair[1]
			"--geometry": _geometry = pair[1]
			"--check-virtual": _check_virtual = pair[1] == "true"
			"--reference": _reference_dir = pair[1]
			"--tracer": _tracer = pair[1]
			"--static-snapshot": _static_snapshot = pair[1] == "true"
			"--reflection-type": _reflection_type = int(pair[1])
			_: return false
	if not (_mode in ["nexus", "godot", "passthrough"] and _geometry in ["floor", "none"] and DIRECTIONS.has(_direction) \
			and _tracer in ["default", "embree"] and _reflection_type in [0, 1, 2] \
			and DirAccess.dir_exists_absolute(_output_dir) and DirAccess.get_files_at(_output_dir).is_empty() \
			and DirAccess.get_directories_at(_output_dir).is_empty()):
		return false
	if _reference_dir.is_empty():
		return true
	if _mode != "nexus" or _geometry != "none" or not _reference_dir.is_absolute_path():
		return false
	var raw := FileAccess.get_file_as_string(_reference_dir.path_join("metadata.json"))
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return false
	_reference = parsed
	for key in ["fixtures", "source_m", "listener_m", "listener_forward", "listener_up", "sample_rate_hz", "requested_capture_seconds", "mode_index"]:
		if not _reference.has(key):
			return false
	if not (_reference["fixtures"] is Array):
		return false
	_response_seconds = float(_reference["requested_capture_seconds"])
	return _response_seconds >= 1.0 and _response_seconds <= 30.0


func _vec(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _replay_fixtures() -> bool:
	for fixture in _reference["fixtures"]:
		if not (fixture is Dictionary) or not fixture.has("enabled") or not fixture.has("size_m") or not fixture.has("center_m") or not fixture.has("basis_columns") or not fixture.has("surface"):
			return false
		if not bool(fixture["enabled"]):
			continue
		var surface := str(fixture["surface"])
		if surface not in ["concrete", "wood", "metal", "fabric"]:
			push_error("Unsupported material for exact fixture geometry: " + surface)
			return false
		var mesh_node := MeshInstance3D.new()
		mesh_node.name = str(fixture.get("id", "Fixture"))
		var box := BoxMesh.new()
		box.size = _vec(fixture["size_m"])
		mesh_node.mesh = box
		mesh_node.position = _vec(fixture["center_m"])
		var basis_cols: Array = fixture["basis_columns"]
		mesh_node.basis = Basis(_vec(basis_cols[0]), _vec(basis_cols[1]), _vec(basis_cols[2]))
		root.add_child(mesh_node)
		var geometry_class: StringName = &"ResonanceDynamicGeometry" if bool(fixture.get("dynamic", false)) and not _static_snapshot else &"ResonanceStaticGeometry"
		var geo: Node3D = ClassDB.instantiate(geometry_class) as Node3D
		if geo == null:
			return false
		var path := "res://addons/nexus_resonance/materials/%s.tres" % surface
		var material: Resource = load(path)
		if material == null:
			return false
		geo.set("material", material)
		mesh_node.add_child(geo)
		_material_mapping[surface] = "Nexus 1.2.0 " + surface + " (Steam Audio preset)"
		_active_fixture_count += 1
	return true


func _impulse(rate: int) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = rate
	clip.stereo = false
	var pcm := PackedByteArray()
	pcm.resize(roundi(CLIP_SECONDS * rate) * 2)
	pcm.encode_s16(roundi(IMPULSE_SECONDS * rate) * 2, AMPLITUDE_S16)
	clip.data = pcm
	return clip


func _save(name: String, data: PackedByteArray) -> bool:
	var file := FileAccess.open(_output_dir.path_join(name), FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(data)
	file.flush()
	return file.get_error() == OK


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
