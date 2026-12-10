extends SceneTree

var _checks := 0
var _failed := 0
var _camera: Camera3D
var _voice: LabOcclusionVoice
var _feedback: GunplayFeedback
var _source: Node3D
var _wall: StaticBody3D
var _actor: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.audio_listener_enable_3d = true
	_camera = Camera3D.new()
	root.add_child(_camera)
	_camera.position = Vector3(0, 1.4, 0)
	_camera.current = true
	_source = Node3D.new()
	root.add_child(_source)
	_source.position = Vector3(0, 0, -10)
	_feedback = GunplayFeedback.new()
	root.add_child(_feedback)
	_feedback.attach_observed_source(_source)
	_voice = _feedback._world_audio
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(16000)
	sample.data = data
	sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sample.loop_end = 8000
	_voice.stream = sample
	_voice.set_nominal_gain(-11.0)
	_wall = StaticBody3D.new()
	_wall.collision_layer = 1
	_wall.set_meta(CombatSurface.META, &"concrete")
	root.add_child(_wall)
	_wall.position = Vector3(0, 1.4, -5)
	_add_box(_wall, Vector3(3, 3, 0.4))
	await _frames(3)
	_expect(_voice.ray_count == 0, "Idle source performs no acoustic raycasts")
	_voice.queue_cue()
	await _frames(2)
	_expect(_voice.occlusion_surface == &"concrete" and is_equal_approx(_voice.occlusion_loss_db, -16.0),
		"First cue is already attenuated by the concrete wall")
	_expect(is_equal_approx(_voice.volume_db, -27.0)
		and is_equal_approx(_voice.max_db, -27.0), "Occlusion preserves the event-relative close cap")
	_expect(is_equal_approx(_voice.attenuation_filter_cutoff_hz, 1200.0),
		"Blocked voice uses material-dependent spectral parameters")
	_wall.position.x = 8.0
	await _frames(8)
	_expect(_voice.occlusion_loss_db > -16.0 and _voice.occlusion_loss_db < -1.0,
		"An opening path is smoothed rather than jumping to full level")
	await _frames(48)
	_expect(absf(_voice.occlusion_loss_db) < 0.1 and _voice.occlusion_surface.is_empty(),
		"Clear path restores nominal gain")
	var count := _voice.ray_count
	await _frames(60)
	_expect(_voice.ray_count - count <= 11 and _voice.ray_count - count >= 7,
		"Continuous source samples at bounded cadence")
	_voice.cancel_cue()
	count = _voice.ray_count
	await _frames(12)
	_expect(_voice.ray_count == count and not _voice.is_busy(), "Cancelled source has no query or pending cue")

	_wall.position.x = 0.0
	_wall.set_meta(CombatSurface.META, &"wood")
	_actor = CharacterBody3D.new()
	root.add_child(_actor)
	_actor.position = Vector3(0, 1.4, -2.0)
	_add_box(_actor, Vector3(1, 2, 0.5))
	await _frames(3)
	_voice.queue_cue()
	await _frames(2)
	_expect(_voice.occlusion_surface == &"wood" and is_equal_approx(_voice.occlusion_loss_db, -8.0),
		"Character does not conceal the wooden obstacle behind it")
	_voice.cancel_cue()
	_wall.set_meta(CombatSurface.META, &"glass")
	await _frames(2)
	_voice.queue_cue()
	await _frames(2)
	_expect(is_equal_approx(_voice.occlusion_loss_db, -5.0), "Glass uses its own provisional transmission")
	_voice.cancel_cue()
	_voice.occlusion_enabled = false
	count = _voice.ray_count
	_voice.queue_cue()
	await _frames(2)
	_expect(_voice.ray_count == count and is_zero_approx(_voice.occlusion_loss_db),
		"Disabled occlusion bypasses the ray query and restores the original gain")
	_voice.cancel_cue()
	_voice.occlusion_enabled = true
	_wall.collision_layer = 0
	await _frames(3)
	_voice.queue_cue()
	await _frames(2)
	_expect(is_zero_approx(_voice.occlusion_loss_db), "Non-colliding broken wall and characters do not block audio")
	_voice.cancel_cue()
	_source.position.z = -300.0
	count = _voice.ray_count
	_voice.queue_cue()
	await _frames(2)
	_expect(_voice.ray_count == count, "Out-of-range source skips acoustic raycast")
	_voice.cancel_cue()
	_source.position.z = -10.0
	_voice.queue_cue()
	_voice.cancel_cue()
	await _frames(2)
	_expect(not _voice.is_busy(), "Cancellation before physics prevents stale playback")
	print("OCCLUSION queries=%d physics_query_usec=%d" % [_voice.ray_count, _voice.ray_time_usec])
	_actor.free()
	_wall.free()
	_feedback.free()
	_source.free()
	_camera.free()
	# Fixed-FPS tests can finish before the real-time audio mixer retires
	# stopped playbacks. Let the mixer consume its shutdown commands.
	OS.delay_msec(150)
	await process_frame
	print("Acoustic occlusion: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _add_box(body: CollisionObject3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
