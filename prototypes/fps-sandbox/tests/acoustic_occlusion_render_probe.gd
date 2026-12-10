extends SceneTree
## Silent real-signal measurement, not a listening test or a transmission model.

const RATE := 48000
const TONE_SECONDS := 0.3
const CAPTURE_SECONDS := 0.7

var _feedback: GunplayFeedback
var _source: Node3D
var _voice: LabOcclusionVoice
var _wall: StaticBody3D
var _capture: AudioEffectCapture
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
	_source.position = Vector3(0, 0, -10)
	_feedback = GunplayFeedback.new()
	root.add_child(_feedback)
	_feedback.attach_observed_source(_source)
	_voice = _feedback._world_audio
	var bank := AudioStreamRandomizer.new()
	bank.add_stream(0, RecordedAudio.BANKS[&"pistol_shot"][0], 1.0)
	_feedback._shot_banks[GunplayWeapon.Slot.PISTOL] = bank
	_wall = StaticBody3D.new()
	_wall.collision_layer = 1
	_wall.set_meta(CombatSurface.META, &"concrete")
	root.add_child(_wall)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3, 3, 0.4)
	collider.shape = shape
	_wall.add_child(collider)
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 2.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Effects"), _capture)
	await _check_recorded()
	await _check_spectrum()
	_voice.cancel_cue()
	_wall.free()
	_feedback.free()
	_source.free()
	camera.free()
	await create_timer(0.15).timeout
	print("Acoustic render checks: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _check_recorded() -> void:
	var clear := await _measure(false)
	var masked := await _measure(true)
	_voice.occlusion_enabled = false
	var bypass := await _measure(true)
	_voice.occlusion_enabled = true
	print("SHOT clear=%.6f masked=%.6f bypass=%.6f peak_ratio=%.3f" % [
		clear.peak, masked.peak, bypass.peak, masked.peak / maxf(clear.peak, 0.000001)])
	_expect(clear.peak > 0.01 and masked.peak > 0.0001 and masked.peak < clear.peak * 0.4,
		"Concrete attenuates the actual recorded shot at the same distance")
	_expect(absf(bypass.peak / maxf(clear.peak, 0.000001) - 1.0) < 0.05,
		"Bypass restores the clear recorded signal behind the wall")


func _check_spectrum() -> void:
	var low := _tone(250.0)
	var high := _tone(6000.0)
	var low_clear := await _measure(false, low)
	var low_masked := await _measure(true, low)
	var high_clear := await _measure(false, high)
	var high_masked := await _measure(true, high)
	var low_ratio: float = sqrt(low_masked.energy / maxf(low_clear.energy, 0.000001))
	var high_ratio: float = sqrt(high_masked.energy / maxf(high_clear.energy, 0.000001))
	print("SPECTRUM low_ratio=%.4f high_ratio=%.4f relative_high=%.4f" % [
		low_ratio, high_ratio, high_ratio / maxf(low_ratio, 0.000001)])
	_expect(low_ratio > 0.01 and low_ratio < 0.4 and high_ratio < low_ratio * 0.8,
		"Masked signal reduces high frequencies more than low frequencies")


func _measure(blocked: bool, stream_override: AudioStream = null) -> Dictionary:
	_voice.cancel_cue()
	_wall.position = Vector3(0.0 if blocked else 8.0, 1.4, -5.0)
	await create_timer(0.12).timeout
	_capture.clear_buffer()
	_feedback.shot({"weapon_slot": GunplayWeapon.Slot.PISTOL}, 0.0, 1.0, 1)
	if stream_override != null:
		_voice.stream = stream_override
	# Headless normally suppresses playback; explicitly drive the same queue.
	if not _voice.is_busy():
		_voice.queue_cue()
	await create_timer(CAPTURE_SECONDS).timeout
	_voice.cancel_cue()
	var frames := _capture.get_frames_available()
	var samples := _capture.get_buffer(frames) if frames > 0 else PackedVector2Array()
	var peak := 0.0
	var energy := 0.0
	for sample in samples:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		energy += sample.length_squared()
	_expect(frames > 0 and peak <= db_to_linear(-1.0) + 0.015, "Capture remains within Effects limiter")
	return {"peak": peak, "energy": energy}


func _tone(frequency: float) -> AudioStreamWAV:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = RATE
	var frames := int(RATE * TONE_SECONDS)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for frame in frames:
		var fade := minf(1.0, minf(frame, frames - 1 - frame) / 480.0)
		data.encode_s16(frame * 2, int(sin(TAU * frequency * frame / RATE) * fade * 8000.0))
	sample.data = data
	return sample


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
