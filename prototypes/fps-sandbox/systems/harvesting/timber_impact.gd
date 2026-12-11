extends Node3D

var _audio: AudioStreamPlayer3D
var _chips: CPUParticles3D
var _break: AudioStreamPlayer3D
var _ground: AudioStreamPlayer3D


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		_audio = AudioStreamPlayer3D.new()
		_audio.stream = RecordedAudio.randomizer(&"wood_impact")
		_audio.volume_db = -6
		add_child(_audio)
		_break = _cue(&"wood_impact", 0.63, -3.0)
		_ground = _cue(&"gravel", 0.48, 0.0)
	_chips = CPUParticles3D.new()
	_chips.amount = 16
	_chips.one_shot = true
	_chips.emitting = false
	_chips.local_coords = false
	_chips.lifetime = 0.36
	_chips.explosiveness = 1.0
	_chips.spread = 36.0
	_chips.gravity = Vector3.DOWN * 8.0
	_chips.initial_velocity_min = 1.2
	_chips.initial_velocity_max = 3.6
	_chips.angular_velocity_max = 300.0
	var chip := BoxMesh.new()
	chip.size = Vector3(0.028, 0.012, 0.019)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("d9a167")
	chip.material = material
	_chips.mesh = chip
	add_child(_chips)


func impact(point: Vector3, normal: Vector3, felling: bool) -> void:
	if _audio != null:
		_audio.global_position = point
		_audio.play()
	if felling and _break != null:
		_break.global_position = point
		_break.play()
	_chips.amount = 25 if felling else 16
	_chips.global_position = point + normal * 0.015
	_chips.direction = normal
	_chips.restart()


func landing(point: Vector3) -> void:
	if _ground != null:
		_ground.global_position = point
		_ground.play()


func _cue(bank: StringName, pitch: float, gain_db: float) -> AudioStreamPlayer3D:
	var cue := AudioStreamPlayer3D.new()
	cue.stream = RecordedAudio.randomizer(bank)
	cue.pitch_scale = pitch
	cue.volume_db = gain_db
	add_child(cue)
	return cue
