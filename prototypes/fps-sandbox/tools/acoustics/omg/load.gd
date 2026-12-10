extends SceneTree

const HZ := 60
const GAIN_DB := -36.0
const TICK_PART_NAMES := ["direct", "one_edge", "two_edge", "early", "late", "chains", "fold", "portals"]
var world: OmgWorld
var listener: OmgListener
var sources: Array[OmgSource] = []
var phases: Array[Array] = []
var capture: AudioEffectCapture
var clip: int
var count: int
var warmup: int
var seconds: int
var out: String
var events := 0
var refused := 0
var timings: Array[float] = []
var ticks: Array[float] = []
var load_samples: Array[float] = []
var memory_peak := 0.0
var tick_observations: Array[Dictionary] = []
var last_observed_tick := 0
var instrument_requested := false
var instrument := false
var instrument_samples: Array[Dictionary] = []
var instrument_final: Dictionary = {}

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	printerr(reason)
	quit(1)

func vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func build_level(fixtures: Array) -> int:
	var level := Node3D.new()
	level.name = "Level"
	root.add_child(level)
	var enabled := 0
	for fixture: Dictionary in fixtures:
		if not fixture.enabled:
			continue
		if not OmgWorld.material_presets().has(str(fixture.surface)):
			return -1
		var mesh := BoxMesh.new()
		mesh.size = vec(fixture.size_m)
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.set_meta("omg_material", fixture.surface)
		level.add_child(instance)
		var cols: Array = fixture.basis_columns
		instance.global_transform = Transform3D(Basis(vec(cols[0]), vec(cols[1]), vec(cols[2])), vec(fixture.center_m))
		enabled += 1
	return enabled

func setup_sources() -> Array:
	var positions := []
	for phase in HZ:
		phases.append([])
	for index in count:
		var source := OmgSource.new()
		source.playing = false
		source.level_db = 90.0
		root.add_child(source)
		var angle := TAU * index / count
		source.position = Vector3(10.0 * cos(angle), 1.4 if index % 2 == 0 else 3.0, 10.0 * sin(angle))
		positions.append([source.position.x, source.position.y, source.position.z])
		sources.append(source)
		phases[floori(float(index * HZ) / count)].append(index)
	return positions

func phase(length: int, offset: int, record: bool) -> void:
	for tick in length:
		await physics_frame
		var absolute := tick + offset
		var angle := TAU * float(absolute % 240) / 240.0
		listener.position = Vector3(0.7 * cos(angle), 1.4, 0.7 * sin(angle))
		var started := Time.get_ticks_usec()
		for index: int in phases[absolute % HZ]:
			var accepted := sources[index].play_clip(clip, db_to_linear(GAIN_DB), 1.0)
			if record:
				events += 1
				refused += int(not accepted)
		world.update_now()
		if record:
			timings.append(float(Time.get_ticks_usec() - started))
			if instrument and absolute % HZ == HZ - 1:
				poll_instrument(absolute)
			var stats := world.stats()
			ticks.append(float(stats.get("tick_ms", 0.0)))
			load_samples.append(float(stats.get("load", 0.0)))
			memory_peak = maxf(memory_peak, Performance.get_monitor(Performance.MEMORY_STATIC))
			observe_tick(stats)

## Adds one per-second snapshot of the native counters (instrumented extension only).
func poll_instrument(absolute: int) -> void:
	var snapshot: Dictionary = world.call("get_instrumentation_stats")
	if snapshot.is_empty():
		return
	instrument_samples.append({"second": float(absolute + 1) / HZ, "stats": snapshot})

func observe_tick(stats: Dictionary) -> void:
	var native_tick := int(stats.get("ticks", 0))
	if native_tick <= last_observed_tick:
		return
	last_observed_tick = native_tick
	var parts: Dictionary = {}
	var values: PackedFloat32Array = stats.get("tick_parts", PackedFloat32Array())
	if values.size() == TICK_PART_NAMES.size():
		for index in values.size():
			parts[TICK_PART_NAMES[index]] = values[index]
	tick_observations.append({"tick": native_tick, "tick_ms": float(stats.get("tick_ms", 0.0)), "parts_ms": parts})

func observed_tick_summary() -> Dictionary:
	var durations: Array[float] = []
	var parts: Dictionary = {}
	for observation in tick_observations:
		durations.append(observation.tick_ms)
	for part in TICK_PART_NAMES:
		var values: Array[float] = []
		for observation in tick_observations:
			if observation.parts_ms.has(part):
				values.append(observation.parts_ms[part])
		parts[part] = summary(values)
	return {"tick_ms": summary(durations), "parts_ms": parts, "observations": tick_observations,
		"scope": "Latest native stats on observed tick counter changes; may miss ticks and fields are not an atomic snapshot"}

func summary(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {"valid": false}
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	for value in sorted:
		total += value
	return {"samples": sorted.size(), "mean": total / sorted.size(), "p50": sorted[ceili(sorted.size() * 0.5) - 1], "p95": sorted[ceili(sorted.size() * 0.95) - 1], "max": sorted[-1]}

## Enables polling only when the loaded extension exposes the instrument, then starts a clean window.
func begin_instrumentation() -> void:
	instrument = instrument_requested and world.has_method("get_instrumentation_stats") \
		and world.has_method("reset_instrumentation")
	if instrument:
		# WHY reset after warmup: the means should describe the measured window only.
		world.call("reset_instrumentation")

## Builds listener, sources, capture bus and the OMG world.
## @return {"ok": bool, "geometry": Dictionary, "bus": int, "positions": Array}
func build_scene(args: PackedStringArray, reference: Dictionary, rate: int, enabled: int) -> Dictionary:
	self.listener = OmgListener.new()
	root.add_child(self.listener)
	self.listener.position = vec(reference.listener_m)
	self.listener.look_at(self.listener.position + vec(reference.listener_forward), vec(reference.listener_up))
	var positions := setup_sources()
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, "Effects")
	self.capture = AudioEffectCapture.new()
	self.capture.buffer_length = float(warmup + seconds + 5)
	AudioServer.add_bus_effect(bus, self.capture)
	self.world = OmgWorld.new()
	self.world.geometry_root = NodePath("../Level")
	self.world.use_gpu = args[10] == "gpu"
	self.world.quality = int(args[5])
	self.world.rays = int(args[7])
	self.world.bounces = int(args[8])
	self.world.late_rays = int(args[9])
	self.world.engine_v6 = args[12] != "v3"
	self.world.engine_v4 = false
	self.world.engine_v5 = false
	self.world.engine_v66 = args[12] == "v66"
	self.world.diffraction = args[13] == "0"
	self.world.engine_portals = args[14] == "0"
	self.world.bus = &"Effects"
	root.add_child(self.world)
	var geometry := self.world.rebuild_geometry()
	if int(geometry.get("triangles", 0)) != enabled * 12:
		fail("Geometry triangle count mismatch")
		return {"ok": false}
	self.world.set_ear(false)
	self.world.set_render_budget(int(args[6]))
	return {"ok": true, "geometry": geometry, "bus": bus, "positions": positions}

func wait_for_gpu(timeout_seconds: int) -> Dictionary:
	var started := Time.get_ticks_usec()
	var stats := world.stats()
	while Time.get_ticks_usec() - started < timeout_seconds * 1000000:
		if bool(stats.get("gpu", false)) and float(stats.get("gpu_ms", 0.0)) > 0.0:
			break
		await physics_frame
		world.update_now()
		stats = world.stats()
	return {"timeout_seconds": timeout_seconds, "elapsed_usec": Time.get_ticks_usec() - started, "stats": stats,
		"ready": bool(stats.get("gpu", false)) and float(stats.get("gpu_ms", 0.0)) > 0.0}

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 17:
		fail("Expected reference output count warmup seconds quality render_budget rays bounces late_rays compute gpu_ready_seconds engine_version no_diffraction no_portals native_record instrument")
		return
	out = args[1]
	instrument_requested = args[16] == "1"
	count = int(args[2])
	warmup = int(args[3])
	seconds = int(args[4])
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("metadata.json")))
	if not parsed is Dictionary:
		fail("Invalid fixture metadata")
		return
	var reference: Dictionary = parsed
	var rate := int(AudioServer.get_mix_rate())
	if rate != int(reference.sample_rate_hz) or int(reference.scenario_index) != 6 or Engine.physics_ticks_per_second != HZ:
		fail("Wrong warehouse fixture, sample rate or physics rate")
		return
	var enabled := build_level(reference.fixtures)
	if enabled < 0:
		fail("Unsupported material")
		return
	var scene := build_scene(args, reference, rate, enabled)
	if not scene.ok:
		return
	var geometry: Dictionary = scene.geometry
	var bus: int = scene.bus
	var positions: Array = scene.positions
	var pcm := FileAccess.get_file_as_bytes(args[0].path_join("stimulus.s16le"))
	if pcm.size() != roundi(0.12 * rate) * 2:
		fail("Unexpected stimulus size")
		return
	var samples := PackedFloat32Array()
	samples.resize(pcm.size() / 2)
	for index in samples.size():
		var value := pcm.decode_s16(index * 2)
		if value != (4096 if index == roundi(0.05 * rate) else 0):
			fail("Unexpected impulse")
			return
		samples[index] = float(value) / 32768.0
	clip = world.add_clip(samples)
	await physics_frame
	await physics_frame
	var gpu_readiness := {"requested": world.use_gpu, "wait": {}}
	if world.use_gpu:
		gpu_readiness.wait = await wait_for_gpu(int(args[11]))
	await phase(warmup * HZ, 0, false)
	var before := world.stats()
	last_observed_tick = int(before.get("ticks", 0))
	var native_record := args[15] == "1"
	if native_record and not world.start_recording(out.path_join("native.wav")):
		fail("Native recording could not start")
		return
	capture.clear_buffer()
	var discarded_before := capture.get_discarded_frames()
	begin_instrumentation()
	var started := Time.get_ticks_usec()
	await phase(seconds * HZ, warmup * HZ, true)
	var elapsed := Time.get_ticks_usec() - started
	var after := world.stats()
	observe_tick(after)
	if instrument:
		instrument_final = world.call("get_instrumentation_stats")
	var response := capture.get_buffer(capture.get_frames_available())
	var discarded := capture.get_discarded_frames() - discarded_before
	var native_dropped := world.stop_recording() if native_record else -1
	var energy := Vector2.ZERO
	var peak := 0.0
	for frame in response:
		energy += frame * frame
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	var clock_error := float(response.size()) / rate - elapsed / 1000000.0
	var reasons: Array[String] = []
	if peak <= 0.0 or peak >= 1.0:
		reasons.append("silent_or_clipped")
	if discarded != 0:
		reasons.append("capture_discarded")
	if refused != 0 or events != count * seconds or int(after.sources) != count:
		reasons.append("source_or_event_count_mismatch")
	if absf(clock_error) >= 0.4:
		reasons.append("capture_clock_differs_from_wall_time")
	if world.use_gpu and (not bool(after.get("gpu", false)) or float(after.get("gpu_ms", 0.0)) <= 0.0):
		reasons.append("gpu_not_ready")
	var report := {"schema_version": 1, "backend": "omg_audio_4f8ff13", "valid": reasons.is_empty(),
		"invalid_reasons": reasons, "workload": "staggered", "scene": 6, "sources": count,
		"positions_m": positions, "fixtures": reference.fixtures, "geometry": geometry,
		"event_gain_db": GAIN_DB, "level_db_at_1m": 90.0, "gain_mapping": "raw PCM / 32768; event gain linear; OMG 90 dB SPL reference, not calibrated to reference amplitude",
		"warmup_seconds": warmup, "requested_measure_seconds": seconds, "elapsed_usec": elapsed,
		"events_submitted": events, "expected_events": count * seconds, "refused": refused,
		"audio": {"capture_bus": "Effects/pre_limiter (post-OMG limiter)", "frames": response.size(), "discarded_frames": discarded,
		"rate_hz": rate, "capture_clock_minus_wall_s": clock_error, "peak": peak, "left_energy": energy.x, "right_energy": energy.y,
		"late_fallback_frames": int(after.late) - int(before.late), "driver": AudioServer.get_driver_name()},
		"engine_timing_usec": {"submission_and_update": summary(timings)},
		"simulation_tick_ms_sampled": summary(ticks), "native_load_sampled": summary(load_samples),
		"simulation_tick_observations": observed_tick_summary(),
		"simulation_ticks_completed": int(after.ticks) - int(before.ticks),
		"native_recording_dropped_frames": native_dropped,
		"instrumentation": {"requested": instrument_requested, "available": instrument,
			"polling": {"interval_seconds": 1.0, "after_warmup": true, "samples": instrument_samples,
				"final": instrument_final},
			"scope": "Relaxed-atomic counters read from the main thread; spans cover the measured window after reset; frame age is pickup-relative (see INSTRUMENTATION.md)"},
		"counters_before": before, "counters_after": after, "godot_static_memory_peak_bytes": memory_peak,
		"gpu_readiness": gpu_readiness,
		"hardware_latency": {"valid": false, "reason": "Dummy driver"},
		"backend_settings": {"quality": world.quality, "render_budget": int(args[6]), "compute": args[10], "effective_compute": after.get("compute", "unknown"), "ear": false, "internal_limiter": true,
			"rays_override": world.rays, "bounces_override": world.bounces, "late_rays_override": world.late_rays, "effective_budget": world.effective_budget(),
			"engine_version": args[12], "diffraction": world.diffraction, "portals_effective": world.engine_v6 and world.engine_portals,
			"v66_late_ray_factor": 8 if world.engine_v66 and world.engine_v6 else 1,
			"native_simulation_hz": 20, "native_exact_hz": 120},
		"os": OS.get_name(), "cpu": OS.get_processor_name(), "godot": Engine.get_version_info().string}
	var file := FileAccess.open(out.path_join("report.json"), FileAccess.WRITE)
	if file == null:
		fail("Cannot write report")
		return
	file.store_string(JSON.stringify(report, "  "))
	file.flush()
	if file.get_error() != OK:
		fail("Cannot flush report")
		return
	var audio_file := FileAccess.open(out.path_join("response.f32le"), FileAccess.WRITE)
	if audio_file == null:
		fail("Cannot write response")
		return
	audio_file.store_buffer(response.to_byte_array())
	audio_file.flush()
	if audio_file.get_error() != OK:
		fail("Cannot flush response")
		return
	print("OMG LOAD ", count, " events=", events, " frames=", response.size(), " peak=", peak, " late=", report.audio.late_fallback_frames, " valid=", report.valid)
	capture = null
	await preload("res://shutdown.gd").release(self, world, bus)
	quit(int(not report.valid))
