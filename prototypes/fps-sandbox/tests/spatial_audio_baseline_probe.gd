extends SceneTree
## Optional silent measurement of actual observed-weapon audio, with a fixed sample.
## --legacy restores the previous native distance parameters for A/B measurement.

const SAMPLE_TIME := 0.7
const SILENCE_THRESHOLD := 0.0001

var _feedback: GunplayFeedback
var _source: Node3D
var _voice: AudioStreamPlayer3D
var _capture: AudioEffectCapture
var _legacy := false
var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.audio_listener_enable_3d = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 1.4, 0)
	camera.current = true
	_source = Node3D.new()
	root.add_child(_source)
	_feedback = GunplayFeedback.new()
	root.add_child(_feedback)
	_feedback.attach_observed_source(_source)
	_voice = _feedback._world_audio
	_legacy = "--legacy" in OS.get_cmdline_user_args()
	if _legacy:
		_voice.unit_size = 10.0
		_voice.max_db = 3.0
		_voice.max_distance = 60.0
	var bank := AudioStreamRandomizer.new()
	bank.add_stream(0, RecordedAudio.BANKS[&"pistol_shot"][0], 1.0)
	_feedback._shot_banks[GunplayWeapon.Slot.PISTOL] = bank
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	var index := AudioServer.get_bus_index(&"Effects")
	if index < 0:
		push_error("Effects bus missing")
		quit(1)
		return
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 2.0
	AudioServer.add_bus_effect(index, _capture)
	print("VOICE model=", _voice.attenuation_model, " unit_size=", _voice.unit_size,
		" max_db=", _voice.max_db, " max_distance=", _voice.max_distance,
		" cutoff=", _voice.attenuation_filter_cutoff_hz, " filter_db=", _voice.attenuation_filter_db)
	await _check_distance()
	await _check_pan()
	if not _legacy:
		await _check_near_headroom()
	_feedback.free()
	_source.free()
	camera.free()
	print("Spatial baseline: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _check_distance() -> void:
	var previous := INF
	var distances := [1.0, 5.0, 10.0, 20.0, 40.0, 59.0, 61.0,
		100.0, 150.0, 200.0, 249.0, 251.0]
	for distance: float in distances:
		var result := await _measure(Vector3(0, 0, -distance))
		print("DISTANCE %.1f m peak=%.6f rms=%.6f frames=%d" % [
			distance, result.peak, result.rms, result.frames])
		_expect(result.frames > 0 and result.peak <= db_to_linear(-1.0) + 0.015,
			"Captured signal stays within Effects limiter at %.1f m" % distance)
		if distance < _voice.max_distance:
			# Close gain is capped, so a near plateau is intentional.
			_expect(result.peak > 0.000001 and result.peak <= previous + 0.002,
				"Distance attenuation is non-increasing at %.1f m" % distance)
		else:
			_expect(result.peak < SILENCE_THRESHOLD, "Source beyond max_distance is silent")
		previous = result.peak


func _check_near_headroom() -> void:
	LabAudioMix.set_gain(&"Gunshots", 6.0)
	var nominal := await _measure(Vector3(0, 0, -1.0))
	LabAudioMix.set_gain(&"Gunshots", 12.0)
	var boosted := await _measure(Vector3(0, 0, -1.0))
	LabAudioMix.set_gain(&"Gunshots", 6.0)
	print("NEAR nominal=%.6f boosted=%.6f ratio=%.3f" % [
		nominal.peak, boosted.peak, boosted.peak / maxf(nominal.peak, 0.000001)])
	_expect(nominal.peak > 0.01 and boosted.peak > nominal.peak * 1.8
		and boosted.peak < db_to_linear(-1.0) - 0.015,
		"Nearby observed gunshot retains useful +6 dB extra trim without limiting")


func _check_pan() -> void:
	var left := await _measure(Vector3(-10, 0, 0))
	var right := await _measure(Vector3(10, 0, 0))
	print("PAN left source L=%.6f R=%.6f; right source L=%.6f R=%.6f" % [
		left.left, left.right, right.left, right.right])
	_expect(left.left > left.right * 1.1 and left.left > 0.000001,
		"Left source favors the left stereo channel")
	_expect(right.right > right.left * 1.1 and right.right > 0.000001,
		"Right source favors the right stereo channel")


func _measure(at: Vector3) -> Dictionary:
	_source.position = at
	await create_timer(0.1).timeout
	_capture.clear_buffer()
	_feedback.shot({"weapon_slot": GunplayWeapon.Slot.PISTOL}, 0.0, 1.0, 1)
	if _legacy:
		_voice.max_db = 3.0
	if not _voice.playing:
		_voice.play()
	await create_timer(SAMPLE_TIME).timeout
	_voice.stop()
	var frames := _capture.get_frames_available()
	var samples := _capture.get_buffer(frames) if frames > 0 else PackedVector2Array()
	var peak := 0.0
	var energy := Vector2.ZERO
	for sample in samples:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		energy += sample * sample
	var divisor := maxf(frames, 1.0)
	return {"peak": peak, "rms": sqrt((energy.x + energy.y) / (divisor * 2.0)),
		"left": sqrt(energy.x / divisor), "right": sqrt(energy.y / divisor), "frames": frames}


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
