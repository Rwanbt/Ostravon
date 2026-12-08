class_name GunplayFeedback
extends Node3D
## Presentation of confirmed shot events. Effects own no collision or damage state.

const FLASH_DURATION: float = 0.045
const IMPACT_DURATION: float = 0.19
const RATE: int = 22050
const EFFECTS_BUS: StringName = &"Effects"
# Overlapping voices let an automatic burst keep each shot's tail.
const SHOT_POLYPHONY: int = 4
const OBSERVED_SHOT_DISTANCE: float = 60.0
var _flashes: Array[Node3D] = []
var _impact: Node3D
var _impact_pieces: Array[MeshInstance3D] = []
var _impact_directions: Array[Vector3] = []
var _effect_material: StandardMaterial3D
var _audio: AudioStreamPlayer
var _world_audio: AudioStreamPlayer3D
var _confirmation: AudioStreamPlayer
var _shot: AudioStreamWAV
var _reload: AudioStreamWAV
var _hit: AudioStreamWAV
var _head: AudioStreamWAV
var _surface_audio: AudioStreamPlayer3D
var _surface_cues: Dictionary[StringName, AudioStreamWAV] = {}
var _burst_scale := 1.0
var _flash_age: float = FLASH_DURATION
var _impact_age: float = IMPACT_DURATION
var _gain: float = 1.0


func _ready() -> void:
	_audio = AudioStreamPlayer.new()
	_confirmation = AudioStreamPlayer.new()
	_audio.bus = EFFECTS_BUS
	_audio.max_polyphony = SHOT_POLYPHONY
	_confirmation.bus = EFFECTS_BUS
	add_child(_audio)
	add_child(_confirmation)
	_shot = _cue(0.135, 125.0, 0.52, 33.0)
	_reload = _cue(0.069, 810.0, 0.31, 57.0)
	_hit = _cue(0.07, 710.0, 0.04, 49.0)
	_head = _cue(0.095, 1050.0, 0.04, 38.0)
	_build_impact()
	_surface_audio = AudioStreamPlayer3D.new()
	_surface_audio.bus = EFFECTS_BUS
	_surface_audio.max_distance = OBSERVED_SHOT_DISTANCE
	_surface_audio.max_polyphony = SHOT_POLYPHONY
	add_child(_surface_audio)
	_surface_audio.top_level = true
	# The cues are synthesized, not third-party assets. Five families cover the
	# material catalogue; pitch and burst scale add per-surface variation.
	_surface_cues[&"hard"] = _cue(0.075, 420.0, 0.55, 48.0)
	_surface_cues[&"ring"] = _cue(0.14, 890.0, 0.22, 32.0)
	_surface_cues[&"dust"] = _cue(0.11, 150.0, 0.82, 31.0)
	_surface_cues[&"soft"] = _cue(0.08, 190.0, 0.40, 45.0)
	_surface_cues[&"brittle"] = _cue(0.095, 1400.0, 0.67, 45.0)


func add_muzzle(parent: Node3D, at: Vector3) -> void:
	var burst := Node3D.new()
	burst.name = "MuzzleFlash"
	parent.add_child(burst)
	burst.position = at
	var hot := _material(Color(1.0, 0.89, 0.55), 2.0)
	var warm := _material(Color(1.0, 0.43, 0.12), 1.45)
	for index in range(3):
		var ray := MeshInstance3D.new()
		var diamond := PrismMesh.new()
		diamond.size = Vector3(0.028, 0.065, 0.025)
		diamond.material = hot if index == 0 else warm
		ray.mesh = diamond
		ray.rotation = Vector3(-PI * 0.45, 0.0, TAU * index / 3.0)
		ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		burst.add_child(ray)
	burst.hide()
	_flashes.append(burst)


func retire_muzzles() -> void:
	for burst in _flashes:
		burst.hide()
	_flashes.clear()


## Another player's weapon: its sounds come from that player's position and
## the hit confirmation, which belongs to the shooter, stays silent here.
func attach_observed_source(source: Node3D) -> void:
	_world_audio = AudioStreamPlayer3D.new()
	_world_audio.bus = EFFECTS_BUS
	_world_audio.max_polyphony = SHOT_POLYPHONY
	_world_audio.max_distance = OBSERVED_SHOT_DISTANCE
	_world_audio.position = Vector3.UP * 1.4
	source.add_child(_world_audio)


func shot(result: Dictionary, visual_gain: float, audio_gain: float, ordinal: int) -> void:
	_gain = visual_gain
	_flash_age = 0.0
	_play(_audio, _shot, audio_gain, -11.0, 1.0 + 0.022 * float(ordinal % 5 - 2))
	if result.has("normal"):
		impact(result, visual_gain, audio_gain)
	elif not result.has("projectile_id"):
		_impact_age = IMPACT_DURATION


func impact(result: Dictionary, visual_gain: float, audio_gain: float) -> void:
	_gain = visual_gain
	if float(result.get("damage", 0.0)) > 0.0 and _world_audio == null:
		_play(_confirmation, _head if result.get("zone") == &"head" else _hit, audio_gain, -22.0)
	if result.get("blocked", false):
		_play_surface(result, audio_gain)
	if visual_gain > 0.0 and result.has("normal"):
		_start_impact(result)
	else:
		_impact_age = IMPACT_DURATION


func _play_surface(result: Dictionary, gain: float) -> void:
	if gain <= 0.0 or DisplayServer.get_name() == "headless":
		return
	var data := CombatSurface.profile(result.get("surface", CombatSurface.DEFAULT))
	_surface_audio.global_position = result["position"]
	_surface_audio.stream = _surface_cues[data["cue"]]
	_surface_audio.volume_db = -20.0 + linear_to_db(gain)
	_surface_audio.pitch_scale = float(data["pitch"])
	_surface_audio.play()


func reload_cue(gain: float, pitch: float = 1.0) -> void:
	_play(_audio, _reload, gain, -18.0, pitch)


## A strike has no gunshot: only a landing one reports, quieter than a bullet hit.
func melee(landed: bool, gain: float = 1.0) -> void:
	if landed:
		_play(_audio, _hit, gain, -16.0, 0.72)


func advance(delta: float, gain: float) -> void:
	_flash_age = minf(FLASH_DURATION, _flash_age + delta)
	_impact_age = minf(IMPACT_DURATION, _impact_age + delta)
	for burst in _flashes:
		burst.visible = _flash_age < FLASH_DURATION and gain > 0.0
		if burst.visible:
			var progress := _flash_age / FLASH_DURATION
			burst.scale = Vector3.ONE * (0.65 + gain * 0.55) * (1.0 - 0.5 * progress)
	_impact.visible = _impact_age < IMPACT_DURATION and gain > 0.0
	if _impact.visible:
		var step := _impact_age / IMPACT_DURATION
		_effect_material.albedo_color.a = (1.0 - smoothstep(0.25, 1.0, step)) * minf(_gain, gain)
		for index in _impact_pieces.size():
			var particle := _impact_pieces[index]
			particle.position = _impact_directions[index] * (0.026 + step * 0.22) * _burst_scale
			particle.scale = Vector3.ONE * (1.0 - 0.55 * step) * _burst_scale


func reset() -> void:
	_flash_age = FLASH_DURATION
	_impact_age = IMPACT_DURATION
	for burst in _flashes:
		burst.hide()
	_impact.hide()


func _build_impact() -> void:
	_impact = Node3D.new()
	_impact.name = "ImpactBurst"
	_impact.top_level = true
	add_child(_impact)
	_impact.hide()
	_effect_material = _material(Color(0.65, 0.86, 0.94), 1.1)
	_effect_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.009, 0.011, 0.034)
	mesh.material = _effect_material
	for index in range(6):
		var particle := MeshInstance3D.new()
		particle.mesh = mesh
		particle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_impact.add_child(particle)
		var heading := TAU * index / 6.0
		var direction := Vector3(cos(heading) * 0.64, sin(heading) * 0.64, -0.75).normalized()
		particle.basis = Basis.looking_at(direction)
		_impact_pieces.append(particle)
		_impact_directions.append(direction)


func _start_impact(result: Dictionary) -> void:
	var normal: Vector3 = result["normal"]
	if normal.is_zero_approx():
		_impact_age = IMPACT_DURATION
		return
	var position: Vector3 = result["position"]
	var up := Vector3.FORWARD if absf(normal.dot(Vector3.UP)) > 0.94 else Vector3.UP
	_impact.global_transform = Transform3D(Basis.looking_at(normal, up), position + normal * 0.014)
	_impact.reset_physics_interpolation()
	var data := CombatSurface.profile(result.get("surface", &"target" if result.has("damage") else &"generic"))
	var color: Color = data["color"]
	_burst_scale = float(data["burst_scale"])
	_effect_material.albedo_color = color
	_effect_material.emission = color
	_impact_age = 0.0


func _material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _play(local_player: AudioStreamPlayer, clip: AudioStreamWAV, gain: float,
		volume: float, pitch: float = 1.0) -> void:
	if gain <= 0.0 or DisplayServer.get_name() == "headless":
		return
	var player: Node = _world_audio if _world_audio != null and local_player == _audio else local_player
	player.stream = clip
	player.volume_db = volume + linear_to_db(gain)
	player.pitch_scale = pitch
	player.play()


func _cue(duration: float, tone: float, noise: float, decay: float) -> AudioStreamWAV:
	var count := int(duration * RATE)
	var samples := PackedByteArray()
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(tone) + 47
	for index in count:
		var time := float(index) / RATE
		var body := sin(TAU * time * tone * (1.0 - time * 0.6)) * exp(-time * decay)
		var snap := rng.randf_range(-1.0, 1.0) * exp(-time * decay * 1.6)
		var window := minf(1.0, index / 13.0) * minf(1.0, (count - index - 1) / 80.0)
		var value := clampf((body * (1.0 - noise) + snap * noise) * window, -1.0, 1.0)
		samples.encode_s16(index * 2, int(value * 26500.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = samples
	return clip

