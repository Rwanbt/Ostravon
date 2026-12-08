class_name GunplayFeedback
extends Node3D
## Presentation of confirmed shot events. Effects own no collision or damage state.

const FLASH_DURATION: float = 0.045
const IMPACT_DURATION: float = 0.19
# Overlapping voices let an automatic burst keep each shot's tail.
const SHOT_POLYPHONY: int = 12
# Godot's centered 3D panner uses equal-power stereo (-3.0103 dB/channel).
# Compensate for it to match the previous mono 2D dry shot exactly.
const CENTERED_SHOT_COMPENSATION_DB := 3.01029995664
var _flashes: Array[Node3D] = []
const ACOUSTIC_GROUP := &"lab_acoustic_feedback"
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
	var audio: LabOcclusionVoice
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
var _world_audio: LabOcclusionVoice
var _handling_audio: AudioStreamPlayer
var _melee_audio: AudioStreamPlayer
var _world_handling_audio: LabOcclusionVoice
var _world_melee_audio: LabOcclusionVoice
var _shot_banks: Array[AudioStreamRandomizer] = []
var _reload_banks: Array[AudioStreamRandomizer] = []
var _handling: AudioStreamRandomizer
var _reload_audio: AudioStreamPlayer
var _world_reload_audio: LabOcclusionVoice
var _body_impact: AudioStreamRandomizer
var _target_impact: AudioStreamRandomizer
var _surface_cues: Dictionary[StringName, AudioStream] = {}
var _flash_age: float = FLASH_DURATION
var _occlusion_enabled := true
var _direct_shot_voices: Array[Node] = []
var _next_shot_voice := 0
var _last_shot_index: Dictionary = {}


func _ready() -> void:
	add_to_group(ACOUSTIC_GROUP)
	_audio = AudioStreamPlayer.new()
	_audio.bus = &"Gunshots"
	_audio.max_polyphony = SHOT_POLYPHONY
	add_child(_audio)
	_reload_audio = AudioStreamPlayer.new()
	_reload_audio.bus = &"Reloads"
	add_child(_reload_audio)
	_handling_audio = AudioStreamPlayer.new()
	_handling_audio.bus = &"Handling"
	add_child(_handling_audio)
	_melee_audio = AudioStreamPlayer.new()
	_melee_audio.bus = &"Melee"
	add_child(_melee_audio)
	_shot_banks.assign([RecordedAudio.randomizer(&"pistol_shot", 1.025, 0.6), RecordedAudio.randomizer(&"smg_shot", 1.025, 0.6),
		RecordedAudio.randomizer(&"pistol_shot", 1.02, 0.45)])
	_reload_banks.assign([RecordedAudio.randomizer(&"pistol_reload", 1.0, 0.0), RecordedAudio.randomizer(&"smg_reload", 1.0, 0.0),
		RecordedAudio.randomizer(&"pistol_reload", 1.0, 0.0)])
	_handling = RecordedAudio.randomizer(&"handling", 1.035, 0.5)
	_body_impact = RecordedAudio.randomizer(&"body_impact", 1.025, 0.6)
	_target_impact = RecordedAudio.randomizer(&"target_impact", 1.03, 0.6)
	_impacts.append(_build_impact())
	# Recorded impact Foley uses distinct banks for world, body and plates.
	_surface_cues[&"hard"] = RecordedAudio.randomizer(&"wood_impact")
	_surface_cues[&"ring"] = RecordedAudio.randomizer(&"metal_impact")
	_surface_cues[&"dust"] = RecordedAudio.randomizer(&"stone_impact")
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
	_world_audio = _new_spatial_voice(source, &"Gunshots")
	_world_audio.max_polyphony = SHOT_POLYPHONY
	_world_reload_audio = _new_spatial_voice(source, &"Reloads")
	_world_handling_audio = _new_spatial_voice(source, &"Handling")
	_world_melee_audio = _new_spatial_voice(source, &"Melee")


func _new_spatial_voice(source: Node3D, bus: StringName) -> LabOcclusionVoice:
	var voice := LabOcclusionVoice.new()
	voice.occlusion_enabled = _occlusion_enabled
	LabSpatialAudio.configure(voice, bus)
	voice.position = Vector3.UP * 1.4
	source.add_child(voice)
	return voice


func shot(result: Dictionary, visual_gain: float, audio_gain: float, _ordinal: int) -> void:
	_flash_age = 0.0
	var slot := clampi(int(result.get("weapon_slot", 0)), 0, _shot_banks.size() - 1)
	var pitch := 0.82 if slot == GunplayWeapon.Slot.SNIPER else 1.0
	if DisplayServer.get_name() == "headless":
		_play(_audio, _shot_banks[slot], audio_gain, pitch)
	elif audio_gain > 0.0:
		_play_reflective_shot(_shot_banks[slot], audio_gain, pitch,
			result.get("acoustic_origin", result.get("tracer_origin", _shot_origin())))
	if visual_gain > 0.0 and result.has("tracer_origin") and not result.has("projectile_id"):
		_start_tracer(result["tracer_origin"], result["position"], visual_gain)
	if result.has("normal"):
		impact(result, visual_gain, audio_gain)


func impact(result: Dictionary, visual_gain: float, audio_gain: float) -> void:
	if not result.has("normal"):
		return
	var normal: Vector3 = result["normal"]
	if normal.is_zero_approx():
		return
	var impact_bank := impact_audio_kind(result)
	var has_audio := not impact_bank.is_empty() and audio_gain > 0.0
	var audible := has_audio and DisplayServer.get_name() != "headless"
	if visual_gain <= 0.0 and not audible:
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
	slot.audio.cancel_cue()
	if has_audio:
		match impact_bank:
			&"body":
				LabSpatialAudio.configure(slot.audio, &"BodyHits")
				slot.audio.stream = _body_impact
			&"plate":
				LabSpatialAudio.configure(slot.audio, &"TargetHits")
				slot.audio.stream = _target_impact
			_:
				LabSpatialAudio.configure(slot.audio, &"WorldImpacts")
				slot.audio.stream = _surface_cues[data["cue"]]
		slot.audio.set_nominal_gain(LabAudioMix.event_gain_db(slot.audio.bus, &"", audio_gain))
		slot.audio.pitch_scale = 1.0
		if audible:
			slot.audio.queue_cue()
	# Marks are presentation-only. Never leave world-space marks on moving
	# actors, nor on an object that just broke and disappeared.
	if visual_gain > 0.0 and result.get("static_surface", false) and not result.get("surface_destroyed", false):
		_add_mark(position, normal, up)


static func impact_audio_kind(result: Dictionary) -> StringName:
	if result.get("blocked", false):
		return &"surface"
	if result.get("impact_kind", &"") in [&"plate", &"body"]:
		return result["impact_kind"]
	if float(result.get("damage", 0.0)) > 0.0:
		return &"plate" if result.get("zone", &"") == &"plate" else &"body"
	return &""


func reload_cue(gain: float, duration: float, slot: int) -> void:
	if gain <= 0.0 or DisplayServer.get_name() == "headless":
		return
	var voice: Node = _world_reload_audio if _world_reload_audio != null else _reload_audio
	var bank := _reload_banks[clampi(slot, 0, _reload_banks.size() - 1)]
	if voice is LabOcclusionVoice:
		voice.cancel_cue()
	else:
		voice.stop()
	voice.stream = bank
	voice.pitch_scale = clampf(bank.get_stream(0).get_length() / maxf(duration, 0.1), 0.75, 1.5)
	_set_event_gain(voice, LabAudioMix.event_gain_db(&"Reloads", &"", gain))
	_start_voice(voice)


func cancel_reload() -> void:
	_reload_audio.stop()
	if _world_reload_audio != null:
		_world_reload_audio.cancel_cue()


func handling_cue(gain: float) -> void:
	_play(_handling_audio, _handling, gain)


## A strike has no gunshot: only a landing one reports, quieter than a bullet hit.
func melee(landed: bool, gain: float = 1.0) -> void:
	if landed:
		_play(_melee_audio, _body_impact, gain)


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
	_cancel_shot_voices()
	_flash_age = FLASH_DURATION
	cancel_reload()
	for burst in _flashes:
		burst.hide()
	for slot in _impacts:
		slot.age = IMPACT_DURATION
		slot.node.hide()
		slot.audio.cancel_cue()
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
		if slot.age >= IMPACT_DURATION and not slot.audio.is_busy():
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
	slot.audio = LabOcclusionVoice.new()
	slot.audio.occlusion_enabled = _occlusion_enabled
	LabSpatialAudio.configure(slot.audio, &"WorldImpacts")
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
		pitch: float = 1.0) -> void:
	if gain <= 0.0:
		return
	var player: Node = local_player
	if _world_audio != null:
		if local_player == _audio:
			player = _world_audio
		elif local_player == _handling_audio:
			player = _world_handling_audio
		elif local_player == _melee_audio:
			player = _world_melee_audio
	player.stream = clip
	_set_event_gain(player, LabAudioMix.event_gain_db(local_player.bus, &"", gain))
	player.pitch_scale = pitch
	# Keep cue configuration verifiable on dedicated/headless instances.
	if DisplayServer.get_name() != "headless":
		_start_voice(player)



func _set_event_gain(voice: Node, gain_db: float) -> void:
	if voice is LabOcclusionVoice:
		voice.set_nominal_gain(gain_db)
	else:
		voice.volume_db = gain_db


func _start_voice(voice: Node) -> void:
	if voice is LabOcclusionVoice:
		voice.queue_cue()
	else:
		voice.play()


func set_occlusion_enabled(enabled: bool) -> void:
	_occlusion_enabled = enabled
	for voice: LabOcclusionVoice in [_world_audio, _world_reload_audio, _world_handling_audio, _world_melee_audio]:
		if is_instance_valid(voice):
			voice.occlusion_enabled = enabled
	for slot in _impacts:
		slot.audio.occlusion_enabled = enabled
	for voice in _direct_shot_voices:
		if voice is LabOcclusionVoice:
			voice.occlusion_enabled = enabled


func _shot_origin() -> Vector3:
	if is_instance_valid(_world_audio):
		return _world_audio.global_position
	var camera := get_viewport().get_camera_3d()
	return camera.global_position - camera.global_basis.z * 0.35 if camera != null else global_position


func _pick_shot(bank: AudioStreamRandomizer, pitch: float) -> Dictionary:
	# The same actual sample and variation must reach direct and reflected paths.
	var count := bank.streams_count
	if count <= 0:
		return {}
	var previous := int(_last_shot_index.get(bank.get_instance_id(), -1))
	var choice := randi_range(0, count - 1)
	if count > 1 and choice == previous:
		choice = (choice + randi_range(1, count - 1)) % count
	_last_shot_index[bank.get_instance_id()] = choice
	var spread := maxf(bank.random_pitch, 1.0)
	return {"clip": bank.get_stream(choice),
		"pitch": pitch * randf_range(1.0 / spread, spread),
		"offset_db": randf_range(-bank.random_volume_offset_db, bank.random_volume_offset_db)}


func _play_reflective_shot(bank: AudioStreamRandomizer, gain: float, pitch: float,
		origin: Vector3) -> void:
	var sample := _pick_shot(bank, pitch)
	if sample.is_empty() or gain <= 0.0:
		return
	var voice := _acquire_direct_shot_voice()
	var gain_db := LabAudioMix.event_gain_db(&"Gunshots", &"", gain) + float(sample.offset_db)
	voice.stream = sample.clip
	voice.pitch_scale = sample.pitch
	if voice is LabOcclusionVoice:
		voice.set_nominal_gain(gain_db)
	else:
		voice.global_position = origin
		voice.volume_db = gain_db + CENTERED_SHOT_COMPENSATION_DB
		voice.max_db = voice.volume_db
	if LabEarlyReflections.any_enabled(self):
		if LabEarlyReflections.acquire(self).submit(self, origin, sample.clip, gain_db, sample.pitch, voice):
			return
	_start_voice(voice)


func _acquire_direct_shot_voice() -> Node:
	if _direct_shot_voices.is_empty():
		_direct_shot_voices.append(_world_audio if _world_audio != null else _new_centered_shot_voice())
	for voice in _direct_shot_voices:
		var busy: bool = voice.is_busy() if voice is LabOcclusionVoice else voice.playing
		if not busy and not LabEarlyReflections.reserved(voice):
			return voice
	if _direct_shot_voices.size() < SHOT_POLYPHONY:
		var voice: Node
		if _world_audio != null:
			voice = _new_spatial_voice(_world_audio.get_parent(), &"Gunshots")
		else:
			voice = _new_centered_shot_voice()
		_direct_shot_voices.append(voice)
		return voice
	var voice := _direct_shot_voices[_next_shot_voice]
	_next_shot_voice = (_next_shot_voice + 1) % SHOT_POLYPHONY
	LabEarlyReflections.release(voice)
	if voice is LabOcclusionVoice:
		voice.cancel_cue()
	else:
		voice.stop()
	return voice


func _new_centered_shot_voice() -> AudioStreamPlayer3D:
	# Acoustically non-positional dry sound, but shares the same native
	# 3D playback scheduling as reflected voices.
	var voice := AudioStreamPlayer3D.new()
	voice.bus = &"Gunshots"
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	voice.attenuation_filter_db = 0.0
	voice.panning_strength = 0.0
	voice.max_distance = 0.0
	voice.area_mask = 0
	add_child(voice)
	return voice


func _cancel_shot_voices() -> void:
	for voice in _direct_shot_voices:
		if not is_instance_valid(voice):
			continue
		LabEarlyReflections.release(voice)
		if voice is LabOcclusionVoice:
			voice.cancel_cue()
		else:
			voice.stop()
	if is_inside_tree():
		var renderer := LabEarlyReflections.existing(self)
		if is_instance_valid(renderer):
			renderer.cancel_source(self)
