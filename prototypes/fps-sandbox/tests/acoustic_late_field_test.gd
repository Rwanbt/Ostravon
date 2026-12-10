extends SceneTree

const LISTENER := Vector3(0, 1.5, 0)
const SOURCE := Vector3(1, 1.5, -2)
var _checks := 0
var _failed := 0
var _walls: Array[StaticBody3D] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var empty := _estimate()
	_expect(empty.path.is_empty() and is_equal_approx(empty.openness, 1.0), "No late field in empty space")
	_room(&"concrete")
	await _sync()
	var closed := _estimate()
	_expect(closed.connected > 0 and not closed.path.is_empty(), "Closed room has validated two-bounce paths")
	_expect(closed.queries <= LabLateFieldGeometry.MAX_QUERIES and closed.openness < 0.01,
		"Closed room estimate has bounded queries and no sampled escape")
	if not closed.path.is_empty():
		_expect(closed.path.extra_delay_s >= LabLateFieldGeometry.MIN_DELAY_S
			and closed.path.extra_delay_s <= LabLateFieldGeometry.MAX_DELAY_S,
			"Late return is separated from early reflections")
		_expect(closed.path.amplitude <= LabLateFieldGeometry.MAX_AMPLITUDE
			and closed.path.length_m > SOURCE.distance_to(LISTENER), "Late return has bounded gain and genuine path length")
	_wall(SOURCE, Vector3(0.6, 0.6, 0.6), &"concrete")
	await _sync()
	var isolated := _estimate()
	_expect(isolated.connected == 0 and isolated.path.is_empty(),
		"An obstructed source leg cannot feed a late field")
	_walls.pop_back().free()
	await _sync()
	for wall in _walls:
		wall.set_meta(CombatSurface.META, &"fabric")
	var fabric := _estimate()
	_expect(not fabric.path.is_empty() and fabric.path.amplitude < closed.path.get("amplitude", 0.0) * 0.2,
		"Absorbent surfaces reduce repeated-bounce energy")
	_expect(fabric.path.get("decay_proxy_s", INF) < closed.path.get("decay_proxy_s", 0.0),
		"Absorption reduces the decay proxy")
	for wall in _walls:
		wall.set_meta(CombatSurface.META, &"concrete")
	for index in 3:
		_walls.pop_back().free()
	await _sync()
	var open := _estimate()
	_expect(open.openness > closed.openness and open.path.get("amplitude", 0.0) < closed.path.get("amplitude", 0.0),
		"Removing three walls increases escape and reduces late energy")
	_expect(open.path.get("decay_proxy_s", 0.0) < closed.path.get("decay_proxy_s", 0.0),
		"Open geometry shortens the decay proxy in this room")
	_clear()
	await _sync()
	_room(&"metal", Vector3(13.0, 5.0, 13.0))
	await _sync()
	var large := _estimate()
	_expect(large.path.get("bus", &"") == &"AcousticLateLong"
		and large.path.get("decay_proxy_s", 0.0) > closed.path.get("decay_proxy_s", INF),
		"Larger reflective space selects the long decay route")
	_clear()
	await _sync()
	_room(&"metal")
	await _sync()
	await _renderer_check()
	_clear()
	print("LATE_GEOMETRY closed=%s fabric=%s open=%s" % [closed, fabric, open])
	print("Acoustic late field: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _renderer_check() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = LISTENER
	camera.current = true
	var emitter := Node3D.new()
	root.add_child(emitter)
	emitter.position = SOURCE
	_expect(not LabEarlyReflections.late_enabled(emitter), "Late field is opt-in before calibration")
	LabEarlyReflections.set_late_enabled(emitter, true)
	var renderer := LabEarlyReflections.acquire(emitter)
	var clip: AudioStream = RecordedAudio.BANKS[&"pistol_shot"][0]
	var before := LabAudioMix.snapshot()
	for index in LabEarlyReflections.MAX_PENDING_EVENTS:
		renderer.submit(emitter, SOURCE, clip, -11.0, 1.0)
	await _sync()
	var late_slots := 0
	for slot in renderer._slots:
		if slot.kind == &"late":
			late_slots += 1
	_expect(late_slots > 0 and renderer._slots.size() == LabEarlyReflections.MAX_VOICES,
		"Late returns reuse the bounded shared pool")
	var amplitude := 0.0
	for path in renderer.last_paths:
		amplitude += float(path.amplitude)
	amplitude += float(renderer.last_late.get("path", {}).get("amplitude", 0.0))
	_expect(amplitude <= LabEarlyReflections.MAX_AMPLITUDE_SUM + 0.00001
		and renderer.max_rays_per_tick <= LabEarlyReflections.MAX_EVENTS_PER_TICK * (
			LabReflectionGeometry.MAX_QUERIES + LabLateFieldGeometry.MAX_QUERIES)
			+ LabEarlyReflections.MAX_DETOUR_RAYS_PER_TICK, "Combined amplitude and ray budget stays bounded")
	var routed := true
	for bus in LabLateFieldGeometry.BUSES:
		var index := AudioServer.get_bus_index(bus)
		var effect := AudioServer.get_bus_effect(index, 0) as AudioEffectReverb
		routed = routed and index >= 0 and AudioServer.get_bus_send(index) == &"Gunshots" \
			and effect != null and is_zero_approx(effect.dry) and is_equal_approx(effect.wet, 1.0)
	_expect(routed and LabAudioMix.snapshot() == before, "Wet-only native buses preserve category trims")
	LabEarlyReflections.set_late_enabled(emitter, false)
	var cancelled := true
	for slot in renderer._slots:
		cancelled = cancelled and slot.kind != &"late"
	_expect(cancelled and renderer.last_late.is_empty() and LabEarlyReflections.enabled(emitter),
		"Late bypass stops its inputs without disabling early reflections")
	renderer.cancel_source(emitter)
	renderer.free()
	emitter.free()
	camera.free()
	OS.delay_msec(150)
	await process_frame


func _estimate() -> Dictionary:
	return LabLateFieldGeometry.estimate(root.world_3d.direct_space_state, SOURCE, LISTENER,
		LabSpatialAudio.PROFILES[&"Gunshots"])


func _room(surface: StringName, half_extents: Vector3 = Vector3(5, 2, 5)) -> void:
	var h := half_extents
	_wall(Vector3(h.x + 0.1, h.y, 0), Vector3(0.2, h.y * 2.0, h.z * 2.0 + 0.4), surface)
	_wall(Vector3(-h.x - 0.1, h.y, 0), Vector3(0.2, h.y * 2.0, h.z * 2.0 + 0.4), surface)
	_wall(Vector3(0, -0.1, 0), Vector3(h.x * 2.0 + 0.4, 0.2, h.z * 2.0 + 0.4), surface)
	_wall(Vector3(0, h.y * 2.0 + 0.1, 0), Vector3(h.x * 2.0 + 0.4, 0.2, h.z * 2.0 + 0.4), surface)
	_wall(Vector3(0, h.y, -h.z - 0.1), Vector3(h.x * 2.0 + 0.4, h.y * 2.0, 0.2), surface)
	_wall(Vector3(0, h.y, h.z + 0.1), Vector3(h.x * 2.0 + 0.4, h.y * 2.0, 0.2), surface)


func _wall(position: Vector3, size: Vector3, surface: StringName) -> void:
	var body := StaticBody3D.new()
	body.position = position
	body.set_meta(CombatSurface.META, surface)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	root.add_child(body)
	_walls.append(body)


func _clear() -> void:
	for wall in _walls:
		wall.free()
	_walls.clear()


func _sync() -> void:
	await physics_frame
	await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
