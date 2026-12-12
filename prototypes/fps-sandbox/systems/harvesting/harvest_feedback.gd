extends Node3D

## Harvest feedback: impact particles, sounds and a very light camera kick.
## Pure presentation — it never touches a reserve, a deposit or an inventory, so
## a confirmed effect can be replayed on any peer without changing gameplay.

const RecordedAudio = preload("res://systems/gunplay/recorded_audio.gd")

const STONE: StringName = &"stone"
const IRON: StringName = &"iron"
const WOOD: StringName = &"wood"
const MAX_SIMULTANEOUS_SOUNDS := 6
const DUST_LIFETIME := 0.5
const CHIP_LIFETIME := 0.4
const CAMERA_KICK_DECAY := 6.0

## Camera feedback is a taste setting: small, configurable and switchable off.
@export var camera_kick_enabled := true
@export_range(0.0, 2.0, 0.05) var camera_kick_strength := 0.35

var _audio: Array[AudioStreamPlayer3D] = []
var _next_audio := 0
var _streams: Dictionary = {}
var _whoosh_stream: AudioStreamWAV
var _dust: CPUParticles3D
var _chips: CPUParticles3D
var _camera: Camera3D
var _kick := 0.0


func _ready() -> void:
	# Particles are built in every mode: only the audio voices need a real
	# device. Headless runs exercise the particle setup, so a wrong property
	# fails a test instead of the first player.
	_dust = _cloud(12, 0.055, Color("b7ada2"), DUST_LIFETIME)
	_chips = _cloud(14, 0.022, Color("9aa2a8"), CHIP_LIFETIME)

	if DisplayServer.get_name() == "headless":
		return
	_whoosh_stream = _whoosh()
	for bank: StringName in [&"stone_impact", &"metal_impact", &"gravel"]:
		_streams[bank] = RecordedAudio.randomizer(bank, 1.02, 1.6)
	for index in MAX_SIMULTANEOUS_SOUNDS:
		var voice := AudioStreamPlayer3D.new()
		voice.max_polyphony = 1
		add_child(voice)
		_audio.append(voice)


func _exit_tree() -> void:
	for voice: AudioStreamPlayer3D in _audio:
		voice.stop()
		voice.stream = null
	_streams.clear()
	_whoosh_stream = null


func bind_camera(camera: Camera3D) -> void:
	_camera = camera


# A strike that landed: sparks and chips at the contact, material-specific.
func strike(point: Vector3, normal: Vector3, material: StringName) -> void:

	_burst(_chips, point, normal, _chip_color(material), 1.0)
	_burst(_dust, point, normal, _dust_color(material), 0.7)
	_play(_impact_bank(material), point, -3.0, 1.0)
	if material != IRON:
		# A dry mineral crack needs weight: a low second layer under the hit.
		_play(&"stone_impact", point, -11.0, 0.62)
	_kick_camera(1.0)


# A cell finally came loose: a heavier hit, the same dust, a deeper cue.
func detach(point: Vector3, normal: Vector3, material: StringName) -> void:

	_burst(_chips, point, normal, _chip_color(material), 1.8)
	_burst(_dust, point, normal, _dust_color(material), 1.6)
	_play(_impact_bank(material), point, -1.0, 0.86)
	# A second, deeper layer reads as the material giving way.
	_play(_impact_bank(material), point, -6.0, 0.68)
	_kick_camera(1.6)


# Several cells fell at once: one rumble and one dust burst, never one voice per
# cell, so a collapse stays readable instead of turning into a wall of noise.
func collapse(points: Array, material: StringName) -> void:
	if points.is_empty():
		return
	var centre := Vector3.ZERO
	for point: Vector3 in points:
		centre += point
	centre /= float(points.size())
	_burst(_dust, centre, Vector3.UP, _dust_color(material), 2.2)
	_play(&"gravel", centre, -2.0, 0.72)
	_kick_camera(2.0)


# A harvested resource hits the ground.
func landing(point: Vector3) -> void:

	_play(&"gravel", point, -8.0, 1.12)


# The tool is on its way: a soft air movement, and the lightest kick.
func swing() -> void:

	if _audio.is_empty():
		return
	var voice := _audio[_next_audio]
	_next_audio = (_next_audio + 1) % _audio.size()
	voice.stream = _whoosh_stream
	voice.global_position = _camera.global_position if _camera != null else global_position
	voice.volume_db = -16.0
	voice.pitch_scale = randf_range(0.96, 1.06)
	voice.play()
	_kick_camera(0.35)


func _impact_bank(material: StringName) -> StringName:
	return &"stone_impact" if material != IRON else &"metal_impact"


func _chip_color(material: StringName) -> Color:
	return Color("6f7880") if material == IRON else Color("a89a86")


func _dust_color(material: StringName) -> Color:
	return Color("8b8378") if material != IRON else Color("79736c")


func _burst(particles: CPUParticles3D, point: Vector3, normal: Vector3,
		color: Color, strength: float) -> void:
	if particles == null:
		return
	var shape := particles.mesh as PrimitiveMesh
	var material := shape.material as StandardMaterial3D if shape != null else null
	if material != null:
		material.albedo_color = Color(color, 0.16) if material.transparency \
			== BaseMaterial3D.TRANSPARENCY_ALPHA else color
	particles.global_position = point + normal * 0.02
	particles.direction = normal
	particles.initial_velocity_min = 1.0 * strength
	particles.initial_velocity_max = 2.6 * strength
	particles.amount = int(clampf(14.0 * strength, 6.0, 28.0))
	particles.restart()


func _cloud(amount: int, size: float, color: Color, lifetime: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = amount
	particles.one_shot = true
	particles.emitting = false
	particles.local_coords = false
	particles.lifetime = lifetime
	particles.explosiveness = 1.0
	particles.spread = 42.0
	particles.gravity = Vector3.DOWN * 7.0
	particles.angular_velocity_max = 260.0
	particles.mesh = _chip_shape(size, color) if size > 0.03 else _dust_shape(size, color)
	particles.color_ramp = _fade()
	particles.scale_amount_min = 0.7
	particles.scale_amount_max = 1.5
	add_child(particles)
	return particles


# Small irregular rock: a low-poly sphere reads as stone, a cube reads as a cube.
func _chip_shape(size: float, color: Color) -> SphereMesh:
	var rock := SphereMesh.new()
	rock.radius = size
	rock.height = size * 0.72
	rock.radial_segments = 6
	rock.rings = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	rock.material = material
	return rock


# Dust is a soft billboard: round, semi-transparent, unshaded.
func _dust_shape(size: float, color: Color) -> QuadMesh:
	var puff := QuadMesh.new()
	puff.size = Vector2(size * 3.0, size * 3.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color, 0.16)
	material.albedo_texture = _soft_texture()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	puff.material = material
	return puff


func _soft_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	gradient.offsets = PackedFloat32Array([0.25, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 64
	texture.height = 64
	return texture


# Both families dissipate instead of popping out of existence.
func _fade() -> Gradient:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	return fade


# Voices are pooled and the randomizers are built once: a collapse can never
# open one player per cell, and a strike never allocates.
func _play(bank: StringName, point: Vector3, gain_db: float, pitch: float) -> void:
	var stream: Variant = _streams.get(bank)
	if _audio.is_empty() or stream == null:
		return
	var voice := _audio[_next_audio]
	_next_audio = (_next_audio + 1) % _audio.size()
	voice.stop()
	voice.stream = stream
	voice.global_position = point
	voice.volume_db = gain_db
	voice.pitch_scale = pitch * randf_range(0.97, 1.03)
	voice.play()


func _kick_camera(strength: float) -> void:
	if camera_kick_enabled and _camera != null:
		_kick = minf(_kick + strength * camera_kick_strength, 1.2)


func _process(delta: float) -> void:
	if _camera == null:
		return
	if _kick <= 0.0:
		if _camera.v_offset != 0.0 or _camera.h_offset != 0.0:
			_camera.v_offset = 0.0
			_camera.h_offset = 0.0
		return
	_kick = maxf(0.0, _kick - delta * CAMERA_KICK_DECAY)
	# Offsets only: the look rotation stays owned by the player controller.
	_camera.v_offset = -_kick * 0.012
	_camera.h_offset = _kick * 0.006


# The tool movement has no recorded whoosh in the library: a short filtered
# noise keeps the swing audible without adding an asset or a dependency.
func _whoosh() -> AudioStreamWAV:
	var frames := 3200
	var data := PackedByteArray()
	data.resize(frames * 2)
	var previous := 0.0
	for index in frames:
		var envelope := sin(PI * float(index) / float(frames))
		var white := randf_range(-1.0, 1.0)
		previous = lerpf(previous, white, 0.18)
		var sample := int(clampf(previous * envelope * 0.5, -1.0, 1.0) * 32000.0)
		data.encode_s16(index * 2, sample)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.stereo = false
	stream.data = data
	return stream
