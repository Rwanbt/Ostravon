extends SceneTree

var world: OmgWorld
var emitter: OmgSource
var capture: AudioEffectCapture
var data: Dictionary
var out: String

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	printerr(reason)
	quit(1)

func vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func save(name: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(out.path_join(name), FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	return file.get_error() == OK

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		fail("Expected reference and output directories")
		return
	out = args[1]
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("metadata.json")))
	if not parsed is Dictionary:
		fail("Invalid metadata")
		return
	data = parsed
	var rate := int(AudioServer.get_mix_rate())
	if rate != int(data.sample_rate_hz):
		fail("Sample rate mismatch")
		return
	var level := Node3D.new()
	level.name = "Level"
	root.add_child(level)
	var mappings := {}
	var count := 0
	for fixture: Dictionary in data.fixtures:
		if not fixture.enabled:
			continue
		var material: String = fixture.surface
		if not OmgWorld.material_presets().has(material):
			fail("Unsupported material: " + material)
			return
		var mesh := BoxMesh.new()
		mesh.size = vec(fixture.size_m)
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.set_meta("omg_material", material)
		level.add_child(instance)
		var cols: Array = fixture.basis_columns
		instance.global_transform = Transform3D(Basis(vec(cols[0]), vec(cols[1]), vec(cols[2])), vec(fixture.center_m))
		mappings[fixture.id] = material
		count += 1
	var listener := OmgListener.new()
	root.add_child(listener)
	listener.position = vec(data.listener_m)
	listener.look_at(listener.position + vec(data.listener_forward), vec(data.listener_up))
	emitter = OmgSource.new()
	emitter.playing = false
	emitter.level_db = 90.0
	root.add_child(emitter)
	emitter.position = vec(data.source_m)
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, "Effects")
	capture = AudioEffectCapture.new()
	capture.buffer_length = float(data.requested_capture_seconds) + 4.0
	AudioServer.add_bus_effect(bus, capture)
	world = OmgWorld.new()
	world.geometry_root = NodePath("../Level")
	world.use_gpu = false
	world.quality = 2
	world.bus = &"Effects"
	root.add_child(world)
	var geometry := world.rebuild_geometry()
	world.set_ear(false)
	world.set_render_budget(1)
	print("geometry: ", geometry)
	if int(geometry.get("triangles", 0)) != count * 12:
		fail("Geometry triangle count mismatch")
		return
	var pcm := FileAccess.get_file_as_bytes(args[0].path_join("stimulus.s16le"))
	if pcm.size() != int(data.stimulus_frames) * 2:
		fail("Stimulus size mismatch")
		return
	var samples := PackedFloat32Array()
	samples.resize(pcm.size() / 2)
	for i in samples.size():
		samples[i] = float(pcm.decode_s16(i * 2)) / 32768.0
	var clip := world.add_clip(samples)
	await create_timer(1.0).timeout
	world.update_now()
	capture.clear_buffer()
	var dropped := capture.get_discarded_frames()
	var before := world.stats()
	await create_timer(1.0).timeout
	var baseline := capture.get_buffer(capture.get_frames_available())
	var at_submit := world.stats()
	capture.clear_buffer()
	var started := Time.get_ticks_usec()
	if not emitter.play_clip(clip, 1.0, 1.0):
		fail("Native clip playback refused")
		return
	world.update_now()
	await create_timer(float(data.requested_capture_seconds)).timeout
	var response := capture.get_buffer(capture.get_frames_available())
	var elapsed := Time.get_ticks_usec() - started
	var after := world.stats()
	dropped = capture.get_discarded_frames() - dropped
	data.backend = "omg_audio_4f8ff13"
	data.capture_bus = "Effects/pre_limiter"
	data.backend_settings = {"internal_limiter": "enabled; capture post-OMG limiter", "ear": false, "compute": "cpu", "quality": 2, "render_budget": 1, "level_db_at_1m": 90.0, "gain": 1.0, "materials": mappings, "geometry": geometry, "dynamic_fixture_policy": "snapshot only; rebuild required for movement"}
	data.baseline_frames = baseline.size()
	data.response_frames = response.size()
	data.discarded_frames = dropped
	data.elapsed_usec = elapsed
	data.diagnostics = {"before": before, "at_submit": at_submit, "after": after,
		"baseline_fallback_frames": int(at_submit.late) - int(before.late),
		"response_fallback_frames": int(after.late) - int(at_submit.late)}
	data.paths = []
	data.late = {}
	data.timing = {"absolute_event_to_output_valid": false, "driver": "Dummy", "reason": "Not hardware/sample-clock synchronized"}
	data.mix = {"Effects": 0.0}
	data.mode_label = "OMG full propagation"
	data.mode_index = -1
	data.os = OS.get_name()
	data.cpu = OS.get_processor_name()
	data.logical_cpus = OS.get_processor_count()
	data.godot = Engine.get_version_info().string
	var peak := 0.0
	for frame in response:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	print("capture peak=", peak, " baseline=", baseline.size(), " response=", response.size(), " dropped=", dropped, " stats=", after)
	if dropped != 0 or baseline.is_empty() or response.is_empty():
		fail("Missing capture frames")
		return
	if not save("baseline.f32le", baseline.to_byte_array()) or not save("response.f32le", response.to_byte_array()) or not save("stimulus.s16le", pcm) or not save("metadata.json", JSON.stringify(data, "  ").to_utf8_buffer()):
		fail("Capture write failed")
		return
	capture = null
	await preload("res://shutdown.gd").release(self, world, bus)
	quit(0)
