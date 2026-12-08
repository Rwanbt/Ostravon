class_name GunplayFeedback
extends Node3D
## Presentation of confirmed shot events. Effects own no collision or damage state.

const FLASH_DURATION: float = 0.045
const IMPACT_DURATION: float = 0.19
const RATE: int = 22050
const EFFECTS_BUS: StringName = &"Effects"
# Overlapping voices let an automatic burst keep each shot's tail.
const SHOT_POLYPHONY: int = 12
const OBSERVED_SHOT_DISTANCE: float = 60.0
var _flashes: Array[Node3D] = []
const IMPACT_SLOTS := 8
const MARK_SLOTS := 32
const MARK_DURATION := 6.0
const TRACER_SLOTS := 16
const TRACER_LENGTH := 2.2

class TracerSlot:
	var node: MeshInstance3D
	var material: StandardMaterial3D
	var start := Vector3.ZERO
	var finish := Vector3.ZERO
	var age := 1.0
	var duration := 0.0
	var gain := 1.0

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
var _tracers: Array[TracerSlot] = []
var _audio: AudioStreamPlayer
var _world_audio: AudioStreamPlayer3D
var _confirmation: AudioStreamPlayer
var _shot_banks: Array[AudioStreamRandomizer] = []
var _reload_banks: Array[AudioStreamRandomizer] = []
var _handling: AudioStreamRandomizer
var _reload_audio: AudioStreamPlayer
var _world_reload_audio: AudioStreamPlayer3D
var _hit: AudioStreamWAV
var _head: AudioStreamWAV
var _surface_cues: Dictionary[StringName, AudioStream] = {}
var _flash_age: float = FLASH_DURATION


func _ready() -> void:
	_audio = AudioStreamPlayer.new()
	_confirmation = AudioStreamPlayer.new()
	_audio.bus = EFFECTS_BUS
	_audio.max_polyphony = SHOT_POLYPHONY
	_confirmation.bus = EFFECTS_BUS
	add_child(_audio)
	add_child(_confirmation)
	_reload_audio = AudioStreamPlayer.new()
	_reload_audio.bus = EFFECTS_BUS
	add_child(_reload_audio)
	_shot_banks.assign([RecordedAudio.randomizer(&"pistol_shot", 1.025, 0.6), RecordedAudio.randomizer(&"smg_shot", 1.025, 0.6)])
	_reload_banks.assign([RecordedAudio.randomizer(&"pistol_reload", 1.0, 0.0), RecordedAudio.randomizer(&"smg_reload", 1.0, 0.0)])
	_handling = RecordedAudio.randomizer(&"handling", 1.035, 0.5)
	_hit = _cue(0.07, 710.0, 0.04, 49.0)
	_head = _cue(0.095, 1050.0, 0.04, 38.0)
	_impacts.append(_build_impact())
	# Recorded impact Foley is separate from the deliberately synthetic UI cue.
	_surface_cues[&"hard"] = RecordedAudio.randomizer(&"wood_impact")
	_surface_cues[&"ring"] = RecordedAudio.randomizer(&"metal_impact")
	_surface_cues[&"dust"] = RecordedAudio.randomizer(&"stone")
	_surface_cues[&"soft"] = RecordedAudio.randomizer(&"wood_impact")
	_surface_cues[&"brittle"] = RecordedAudio.randomizer(&"metal_impact")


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
	_world_reload_audio = AudioStreamPlayer3D.new()
	_world_reload_audio.bus = EFFECTS_BUS
	_world_reload_audio.max_distance = 25.0
	_world_reload_audio.position = Vector3.UP * 1.4
	source.add_child(_world_reload_audio)


func shot(result: Dictionary, visual_gain: float, audio_gain: float, _ordinal: int) -> void:
	_flash_age = 0.0
	var slot := clampi(int(result.get("weapon_slot", 0)), 0, _shot_banks.size() - 1)
	_play(_audio, _shot_banks[slot], audio_gain, -9.0)
	if visual_gain > 0.0 and result.has("tracer_origin") and not result.has("projectile_id"):
		_start_tracer(result["tracer_origin"], result["position"], visual_gain)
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
		slot.audio.pitch_scale = 1.0
		slot.audio.play()
	# Marks are presentation-only. Never leave world-space marks on moving
	# actors, nor on an object that just broke and disappeared.
	if visual_gain > 0.0 and result.get("static_surface", false) and not result.get("surface_destroyed", false):
		_add_mark(position, normal, up)


func reload_cue(gain: float, duration: float, slot: int) -> void:
	if gain <= 0.0 or DisplayServer.get_name() == "headless":
		return
	var voice: Node = _world_reload_audio if _world_reload_audio != null else _reload_audio
	var bank := _reload_banks[clampi(slot, 0, _reload_banks.size() - 1)]
	voice.stop()
	voice.stream = bank
	voice.pitch_scale = clampf(bank.get_stream(0).get_length() / maxf(duration, 0.1), 0.75, 1.5)
	voice.volume_db = -17.0 + linear_to_db(gain)
	voice.play()


func cancel_reload() -> void:
	_reload_audio.stop()
	if _world_reload_audio != null:
		_world_reload_audio.stop()


func handling_cue(gain: float) -> void:
	_play(_audio, _handling, gain, -21.0)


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
	for tracer in _tracers:
		tracer.age = minf(tracer.duration, tracer.age + delta)
		_update_tracer(tracer, gain)
	for mark in _marks:
		mark.age = minf(MARK_DURATION, mark.age + delta)
		mark.node.visible = mark.age < MARK_DURATION and gain > 0.0


func reset() -> void:
	_flash_age = FLASH_DURATION
	cancel_reload()
	for burst in _flashes:
		burst.hide()
	for slot in _impacts:
		slot.age = IMPACT_DURATION
		slot.node.hide()
		slot.audio.stop()
	for mark in _marks:
		mark.age = MARK_DURATION
		mark.node.hide()
	for tracer in _tracers:
		tracer.age = tracer.duration
		tracer.node.hide()


func active_tracer_count() -> int:
	var count := 0
	for tracer in _tracers:
		count += int(tracer.age < tracer.duration)
	return count


func _start_tracer(start: Vector3, finish: Vector3, gain: float) -> void:
	var distance := start.distance_to(finish)
	if distance < 0.08:
		return
	var slot: TracerSlot
	for tracer in _tracers:
		if tracer.age >= tracer.duration:
			slot = tracer
			break
	if slot == null and _tracers.size() < TRACER_SLOTS:
		slot = TracerSlot.new()
		slot.node = MeshInstance3D.new()
		slot.node.top_level = true
		slot.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.005
		mesh.bottom_radius = 0.010
		mesh.height = 1.0
		mesh.radial_segments = 6
		slot.material = _material(Color(1.0, 0.83, 0.53, 0.85), 1.1)
		slot.material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material = slot.material
		slot.node.mesh = mesh
		add_child(slot.node)
		slot.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_tracers.append(slot)
	if slot == null:
		slot = _tracers[0]
		for tracer in _tracers:
			if tracer.age / maxf(tracer.duration, 0.001) > slot.age / maxf(slot.duration, 0.001):
				slot = tracer
	slot.start = start
	slot.finish = finish
	slot.duration = clampf(distance / 350.0, 0.045, 0.11)
	slot.gain = gain
	slot.age = 0.0
	_update_tracer(slot, gain)


func _update_tracer(slot: TracerSlot, gain: float) -> void:
	if slot.age >= slot.duration or gain <= 0.0:
		slot.node.hide()
		return
	var direction := slot.start.direction_to(slot.finish)
	var distance := slot.start.distance_to(slot.finish)
	var progress := slot.age / slot.duration
	var head := minf(distance, lerpf(minf(0.35, distance), distance, progress))
	var tail := maxf(0.0, head - minf(TRACER_LENGTH, distance * 0.7))
	var length := maxf(head - tail, 0.001)
	var axis := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var right := axis.cross(direction).normalized()
	var basis := Basis(right, direction, right.cross(direction).normalized()).scaled_local(Vector3(1.0, length, 1.0))
	slot.node.global_transform = Transform3D(basis, slot.start + direction * (head + tail) * 0.5)
	slot.material.albedo_color.a = minf(gain, slot.gain) * 0.85 * (1.0 - smoothstep(0.65, 1.0, progress))
	slot.node.show()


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


func _play(local_player: AudioStreamPlayer, clip: AudioStream, gain: float,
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

