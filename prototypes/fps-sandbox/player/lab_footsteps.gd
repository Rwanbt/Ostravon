class_name LabFootsteps
extends Node3D
## Distance-based footsteps from actual ground travel, not key presses.

signal stepped(surface: StringName, posture: int)
const RATE := 22050
var steps := 0
var _player: FpsController
var _previous := Vector3.ZERO
var _distance := 0.0
var _audio: AudioStreamPlayer3D
var _cues: Dictionary[StringName, AudioStreamWAV] = {}


func _ready() -> void:
	_player = get_parent() as FpsController
	_previous = _player.global_position
	_player.respawned.connect(_reset)
	_audio = AudioStreamPlayer3D.new()
	_audio.bus = &"Effects"
	_audio.max_distance = 25.0
	_audio.max_polyphony = 2
	add_child(_audio)
	if DisplayServer.get_name() != "headless":
		_cues[&"hard"] = _cue(290.0, 0.5)
		_cues[&"ring"] = _cue(620.0, 0.35)
		_cues[&"dust"] = _cue(140.0, 0.9)
		_cues[&"soft"] = _cue(100.0, 0.65)
		_cues[&"brittle"] = _cue(920.0, 0.7)


func _reset() -> void:
	_previous = _player.global_position
	_distance = 0.0


func _physics_process(_delta: float) -> void:
	var here := _player.global_position
	var travel := Vector2(here.x - _previous.x, here.z - _previous.z).length()
	_previous = here
	var state := _player.get_movement_state()
	if not _player.is_on_floor() or travel > 2.0 or state not in [FpsController.State.WALKING, FpsController.State.SPRINTING, FpsController.State.CROUCHED, FpsController.State.PRONE]:
		_distance = 0.0
		return
	var stride := 0.76
	var gain := 0.6
	match state:
		FpsController.State.SPRINTING: stride = 1.0; gain = 0.95
		FpsController.State.CROUCHED: stride = 0.48; gain = 0.3
		FpsController.State.PRONE: stride = 0.55; gain = 0.2
	_distance += travel
	if _distance < stride:
		return
	_distance = fmod(_distance, stride)
	steps += 1
	stepped.emit(_player.ground_surface, state)
	if _cues.is_empty():
		return
	var data := CombatSurface.profile(_player.ground_surface)
	_audio.stream = _cues[data["cue"]]
	_audio.pitch_scale = float(data["pitch"]) * (0.95 if steps % 2 == 0 else 1.05)
	_audio.volume_db = -20.0 + linear_to_db(gain)
	_audio.play()


func _cue(tone: float, noise: float) -> AudioStreamWAV:
	var count := int(RATE * 0.12)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(tone)
	for index in count:
		var time := float(index) / RATE
		var wave := sin(TAU * time * tone) * (1.0 - noise) + rng.randf_range(-1.0, 1.0) * noise
		var envelope := exp(-time * 38.0) * minf(time * 400.0, 1.0)
		bytes.encode_s16(index * 2, int(wave * envelope * 15000.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = bytes
	return clip
