extends SceneTree

var _checks := 0
var _failed := 0
const SOURCE := Vector3(0, 1.4, -10)
const LISTENER := Vector3(0, 1.4, 0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var complete := true
	var conserved := true
	for surface: StringName in CombatSurface.PROFILES:
		complete = complete and LabAcousticMaterial.PROFILES.has(surface)
		var p := LabAcousticMaterial.profile(surface)
		complete = complete and p.x >= 0.0 and p.x <= 1.0 and p.z >= 0.0 and p.z <= 1.0
		complete = complete and int(p.y) in LabAcousticMaterial.CUTOFFS
		var reflected := pow(LabAcousticMaterial.specular_factor(surface), 2)
		reflected += pow(LabAcousticMaterial.scattered_factor(surface, 1.0), 2)
		conserved = conserved and is_equal_approx(reflected, p.x * p.x)
	_expect(complete, "Every known surface has an independent bounded acoustic profile")
	_expect(conserved, "Specular and scattered energy split does not create reflected energy")
	_expect(LabAcousticMaterial.profile(&"unknown") == LabAcousticMaterial.profile(&"generic"),
		"Unknown surfaces use the explicit generic profile")
	_expect(LabAcousticMaterial.profile(&"metal").x > LabAcousticMaterial.profile(&"fabric").x
		and LabAcousticMaterial.profile(&"metal").y > LabAcousticMaterial.profile(&"fabric").y,
		"Metal reflects more strongly and retains more high frequencies than fabric")
	_expect(LabAcousticMaterial.profile(&"stone").z > LabAcousticMaterial.profile(&"glass").z,
		"Rough stone redistributes more of the reflected energy than smooth glass")

	var wall := _box(Vector3(5.1, 1.4, -5), Vector3(0.2, 4, 14), &"stone")
	var blocker := _box(Vector3(0, 1.4, -5), Vector3(2, 4, 0.3), &"concrete")
	await _sync()
	var space := root.world_3d.direct_space_state
	var result := LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 30, [], true)
	var spec := _path(result.paths, &"specular")
	var scatter := _path(result.paths, &"scattered")
	_expect(not spec.is_empty() and not scatter.is_empty(), "Rough finite wall provides two distinct validated directions")
	if not spec.is_empty() and not scatter.is_empty():
		_expect(spec.point.is_equal_approx(Vector3(5, 1.4, -5))
			and scatter.point.is_equal_approx(Vector3(5, 1.4, 0)),
			"Scattered contribution originates from its own actual surface patch")
		_expect(scatter.point.distance_to(spec.point) > 1.0
			and scatter.length_m > spec.length_m, "Different reflection points have independent path lengths")
		_expect(is_equal_approx(scatter.extra_delay_s, (scatter.length_m - 10.0) / LabReflectionGeometry.SOUND_SPEED),
			"Scattered path has its own travel-time delay")
		print("SCATTER spec_length=%.6f scattered_length=%.6f spec_factor=%.6f scattered_factor=%.6f" %
			[spec.length_m, scatter.length_m, spec.factor, scatter.factor])
	_expect(result.queries <= LabReflectionGeometry.MAX_QUERIES, "Material search stays inside its ray budget")
	var occluder := _box(Vector3(2.5, 1.4, -5), Vector3(0.8, 3, 0.8), &"wood")
	await _sync()
	result = LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 30, [], true)
	_expect(not _path(result.paths, &"specular").is_empty() and _path(result.paths, &"scattered").is_empty(),
		"Blocking the scattered segment rejects it without erasing a valid specular path")
	occluder.free()
	wall.position.x = 100.0
	await _sync()
	result = LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 30, [], true)
	_expect(_path(result.paths, &"scattered").is_empty(), "Removing wall eliminates the scattered path")
	wall.position.x = 5.1
	await _sync()
	await _check_renderer_budget()
	wall.free()
	blocker.free()
	print("Acoustic materials: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _check_renderer_budget() -> void:
	root.audio_listener_enable_3d = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = LISTENER
	camera.current = true
	var source := Node3D.new()
	root.add_child(source)
	source.position = SOURCE - Vector3.UP * 1.4
	var feedback := GunplayFeedback.new()
	root.add_child(feedback)
	feedback.attach_observed_source(source)
	var renderer := LabEarlyReflections.acquire(feedback)
	var clip: AudioStream = RecordedAudio.BANKS[&"pistol_shot"][0]
	var before := LabAudioMix.snapshot()
	for index in LabEarlyReflections.MAX_PENDING_EVENTS:
		renderer.submit(feedback, SOURCE, clip, -11.0, 1.0)
	await _sync()
	await _sync()
	_expect(renderer.max_rays_per_tick <= LabEarlyReflections.MAX_EVENTS_PER_TICK * LabReflectionGeometry.MAX_QUERIES
		+ LabEarlyReflections.MAX_DETOUR_RAYS_PER_TICK and renderer.rendered_paths > 0,
		"Combined material and detour searches stay within the global indirect ray cap")
	var routed := true
	for slot in renderer._slots:
		if slot.original != null:
			var index := AudioServer.get_bus_index(slot.voice.bus)
			routed = routed and index >= 0 and AudioServer.get_bus_send(index) == &"Gunshots"
	_expect(routed and renderer._slots.size() == LabEarlyReflections.MAX_VOICES
		and renderer._events.is_empty(), "Filtered paths retain the shared voice limit and category routing")
	_expect(renderer.last_paths.size() <= LabEarlyReflections.MAX_PATHS_PER_EVENT,
		"Specular, scattered and detour paths share the two-path event budget")
	var total := 0.0
	for path in renderer.last_paths:
		total += float(path.amplitude)
	_expect(total <= LabEarlyReflections.MAX_AMPLITUDE_SUM + 0.00001
		and LabAudioMix.snapshot() == before, "Shared amplitude cap and mixer remain unchanged")
	print("MATERIAL_BUDGET max_rays=%d paths_rendered=%d" % [renderer.max_rays_per_tick, renderer.rendered_paths])
	feedback.reset()
	feedback.free()
	source.free()
	camera.free()
	renderer.free()
	OS.delay_msec(150)
	await process_frame


func _path(paths: Array, mode: StringName) -> Dictionary:
	for path: Dictionary in paths:
		if path.surface == &"stone" and path.get("mode") == mode:
			return path
	return {}


func _box(position: Vector3, size: Vector3, surface: StringName) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	body.set_meta(CombatSurface.META, surface)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	root.add_child(body)
	return body


func _sync() -> void:
	await physics_frame
	await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
