class_name LabFootsteps
extends Node3D
## Exactly one sound per authored foot-contact event, never per travelled metre.

signal stepped(surface: StringName, posture: int)
var steps := 0
var _player: FpsController
var _audio: AudioStreamPlayer3D
var _cues: Dictionary[StringName, AudioStreamRandomizer] = {}

func _ready() -> void:
	_player = get_parent() as FpsController
	var visual := _player.get_node("CharacterVisual") as CharacterVisual
	visual.foot_contact.connect(_on_foot_contact)
	_player.respawned.connect(_reset)
	_audio = AudioStreamPlayer3D.new()
	LabSpatialAudio.configure(_audio, &"Footsteps")
	_audio.max_polyphony = 1
	add_child(_audio)
	for bank in RecordedAudio.FOOTSTEPS.values():
		if not _cues.has(bank):
			_cues[bank] = RecordedAudio.randomizer(bank, 1.015, 0.5)

func _reset() -> void:
	_audio.stop()

func _on_foot_contact(_foot: int, _clip: StringName) -> void:
	if not _player.is_on_floor() or _player.swimming or _player.floating_prone or _player.horizontal_speed < 0.16:
		return
	var state := _player.get_movement_state()
	if state not in [FpsController.State.WALKING, FpsController.State.SPRINTING, FpsController.State.CROUCHED]:
		return
	steps += 1
	stepped.emit(_player.ground_surface, state)
	if DisplayServer.get_name() == "headless":
		return
	var bank := RecordedAudio.footstep_bank(_player.ground_surface)
	_audio.stream = _cues[bank]
	var gain := 0.6
	match state:
		FpsController.State.SPRINTING: gain = 0.9
		FpsController.State.CROUCHED: gain = 0.3
	LabSpatialAudio.apply_event_gain(_audio, LabAudioMix.event_gain_db(&"Footsteps", bank, gain))
	_audio.play()
