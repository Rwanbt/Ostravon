class_name LabFootsteps
extends Node3D
## Distance-based footsteps from actual ground travel, not key presses.

signal stepped(surface: StringName, posture: int)
var steps := 0
var _player: FpsController
var _previous := Vector3.ZERO
var _distance := 0.0
var _last_surface: StringName = &""
var _audio: AudioStreamPlayer3D
var _cues: Dictionary[StringName, AudioStreamRandomizer] = {}


func _ready() -> void:
	_player = get_parent() as FpsController
	_previous = _player.global_position
	_player.respawned.connect(_reset)
	_audio = AudioStreamPlayer3D.new()
	_audio.bus = &"Effects"
	_audio.max_distance = 25.0
	_audio.max_polyphony = 2
	add_child(_audio)
	for bank in RecordedAudio.FOOTSTEPS.values():
		if not _cues.has(bank):
			_cues[bank] = RecordedAudio.randomizer(bank)


func _reset() -> void:
	_previous = _player.global_position
	_distance = 0.0
	_last_surface = &""


func _physics_process(_delta: float) -> void:
	var here := _player.global_position
	var travel := Vector2(here.x - _previous.x, here.z - _previous.z).length()
	_previous = here
	var state := _player.get_movement_state()
	if _last_surface != _player.ground_surface:
		_last_surface = _player.ground_surface
		_audio.stop()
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
	if DisplayServer.get_name() == "headless":
		return
	var bank := RecordedAudio.footstep_bank(_player.ground_surface)
	_audio.stream = _cues[bank]
	# Use subtle variation only; extreme pitch shifts change the material's timbre.
	_audio.pitch_scale = 1.0
	_audio.volume_db = -13.0 + linear_to_db(gain) + RecordedAudio.footstep_gain_db(bank)
	_audio.play()
