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
const IMPACT_SLOTS := 8
const MARK_SLOTS := 32
const MARK_DURATION := 6.0

class ImpactSlot:
	var node: Node3D
	var pieces: Array[MeshInstance3D] = []
	var directions: Array[Vector3] = []
	var material: StandardMaterial3D
	var audio: AudioStreamPlayer3D
	var age := IMPACT_DURATION
	var gain := 1.0
	var scale := 1.0

class MarkSlot:
	var node: MeshInstance3D
	var age := MARK_DURATION

var _impacts: Array[ImpactSlot] = []
var _marks: Array[MarkSlot] = []
var _audio: AudioStreamPlayer
var _world_audio: AudioStreamPlayer3D
var _confirmation: AudioStreamPlayer
var _shot: AudioStreamWAV
var _reload: AudioStreamWAV
var _hit: AudioStreamWAV
var _head: AudioStreamWAV
var _surface_cues: Dictionary[StringName, AudioStreamWAV] = {}
var _flash_age: float = FLASH_DURATION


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
	_impacts.append(_build_impact())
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
	_flash_age = 0.0
	_play(_audio, _shot, audio_gain, -11.0, 1.0 + 0.022 * float(ordinal % 5 - 2))
	if result.has("normal"):
		impact(result, visual_gain, audio_gain)


func impact(result: Dictionary, visual_gain: float, audio_gain: float) -> void:
	if float(result.get("damage", 0.0)) > 0.0 and _world_audio == null:
		_play(_confirmation, _head if result.get("zone") == &"head" else _hit, audio_gain, -22.0)
	if not result.has("normal"):
		return
	var normal: Vector3 = result["normal"]
	if normal.is_zero_approx():
		return
	var has_audio := bool(result.get("blocked", false)) and audio_gain > 0.0 and DisplayServer.get_name() != "headless"
	if visual_gain <= 0.0 and not has_audio:
		return
	var slot := _acquire_impact()
	var data := CombatSurface.profile(result.get("surface", &"target" if result.has("damage") else &"generic"))
	var position: Vector3 = result["position"]
	var up := Vector3.FORWARD if absf(normal.dot(Vector3.UP)) > 0.94 else Vector3.UP
	slot.node.global_transform = Transform3D(Basis.looking_at(normal, up), position + normal * 0.014)
	slot.node.reset_physics_interpolation()
	slot.gain = visual_gain
	slot.scale = float(data["burst_scale"])
	slot.material.albedo_color = data["color"]
	slot.material.emission = data["color"]
	slot.age = 0.0
	slot.node.visible = visual_gain > 0.0
	slot.audio.stop()
	if has_audio:
		slot.audio.stream = _surface_cues[data["cue"]]
		slot.audio.volume_db = -20.0 + linear_to_db(audio_gain)
		slot.audio.pitch_scale = float(data["pitch"])
		slot.audio.play()
	# Marks are presentation-only. Never leave world-space marks on moving
	# actors, nor on an object that just broke and disappeared.
	if visual_gain > 0.0 and result.get("static_surface", false) and not result.get("surface_destroyed", false):
		_add_mark(position, normal, up)


func reload_cue(gain: float, pitch: float = 1.0) -> void:
	_play(_audio, _reload, gain, -18.0, pitch)


## A strike has no gunshot: only a landing one reports, quieter than a bullet hit.
func melee(landed: bool, gain: float = 1.0) -> void:
	if landed:
		_play(_audio, _hit, gain, -16.0, 0.72)


func advance(delta: float, gain: float) -> void:
	_flash_age = minf(FLASH_DURATION, _flash_age + delta)
	for burst in _flashes:
		burst.visible = _flash_age < FLASH_DURATION and gain > 0.0
		if burst.visible:
			var progress := _flash_age / FLASH_DURATION
			burst.scale = Vector3.ONE * (0.65 + gain * 0.55) * (1.0 - 0.5 * progress)
	for slot in _impacts:
		slot.age = minf(IMPACT_DURATION, slot.age + delta)
		slot.node.visible = slot.age < IMPACT_DURATION and slot.gain > 0.0 and gain > 0.0
		if slot.node.visible:
			var step := slot.age / IMPACT_DURATION
			slot.material.albedo_color.a = (1.0 - smoothstep(0.25, 1.0, step)) * minf(slot.gain, gain)
			for index in slot.pieces.size():
				var particle := slot.pieces[index]
				particle.position = slot.directions[index] * (0.026 + step * 0.22) * slot.scale
				particle.scale = Vector3.ONE * (1.0 - 0.55 * step) * slot.scale
	for mark in _marks:
		mark.age = minf(MARK_DURATION, mark.age + delta)
		mark.node.visible = mark.age < MARK_DURATION and gain > 0.0


func reset() -> void:
	_flash_age = FLASH_DURATION
	for burst in _flashes:
		burst.hide()
	for slot in _impacts:
		slot.age = IMPACT_DURATION
		slot.node.hide()
		slot.audio.stop()
	for mark in _marks:
		mark.age = MARK_DURATION
		mark.node.hide()


func active_impact_count() -> int:
	var count := 0
	for slot in _impacts:
		count += int(slot.age < IMPACT_DURATION)
	return count


func active_mark_count() -> int:
	var count := 0
	for mark in _marks:
		count += int(mark.age < MARK_DURATION)
	return count


func _acquire_impact() -> ImpactSlot:
	for slot in _impacts:
		if slot.age >= IMPACT_DURATION and not slot.audio.playing:
			return slot
	if _impacts.size() < IMPACT_SLOTS:
		var slot := _build_impact()
		_impacts.append(slot)
		return slot
	var oldest := _impacts[0]
	for slot in _impacts:
		if slot.age > oldest.age:
			oldest = slot
	return oldest


func _build_impact() -> ImpactSlot:
	var slot := ImpactSlot.new()
	slot.node = Node3D.new()
	slot.node.name = "ImpactBurst" if _impacts.is_empty() else "ImpactBurst%d" % _impacts.size()
	slot.node.top_level = true
	add_child(slot.node)
	slot.node.hide()
	slot.material = _material(Color(0.65, 0.86, 0.94), 1.1)
	slot.material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.009, 0.011, 0.034)
	mesh.material = slot.material
	for index in range(6):
		var particle := MeshInstance3D.new()
		particle.mesh = mesh
		particle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slot.node.add_child(particle)
		var heading := TAU * index / 6.0
		var direction := Vector3(cos(heading) * 0.64, sin(heading) * 0.64, -0.75).normalized()
		particle.basis = Basis.looking_at(direction)
		slot.pieces.append(particle)
		slot.directions.append(direction)
	slot.audio = AudioStreamPlayer3D.new()
	slot.audio.bus = EFFECTS_BUS
	slot.audio.max_distance = OBSERVED_SHOT_DISTANCE
	slot.node.add_child(slot.audio)
	return slot


func _add_mark(position: Vector3, normal: Vector3, up: Vector3) -> void:
	var slot: MarkSlot
	for mark in _marks:
		if mark.age >= MARK_DURATION:
			slot = mark
			break
	if slot == null and _marks.size() < MARK_SLOTS:
		slot = MarkSlot.new()
		slot.node = MeshInstance3D.new()
		slot.node.top_level = true
		slot.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var quad := QuadMesh.new()
		quad.size = Vector2(0.055, 0.055)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.12, 0.12, 0.12)
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		quad.material = material
		slot.node.mesh = quad
		add_child(slot.node)
		_marks.append(slot)
	if slot == null:
		slot = _marks[0]
		for mark in _marks:
			if mark.age > slot.age:
				slot = mark
	slot.age = 0.0
	slot.node.global_transform = Transform3D(Basis.looking_at(normal, up), position + normal * 0.004)
	slot.node.reset_physics_interpolation()
	slot.node.show()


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

