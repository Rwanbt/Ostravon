class_name LabEarlyReflections
extends Node3D
## Bounded scene-local renderer for reflections and approximate detours. The PCM pre-delay encodes
## relative path length; direct and wet voices are launched in one physics update.

const NODE_NAME := "LabEarlyReflections"
const ENABLE_META := &"lab_early_reflections_enabled"
const DETOUR_META := &"lab_indirect_paths_enabled"
const MAX_DETOUR_RAYS_PER_TICK := 34
const MATERIAL_META := &"lab_acoustic_materials_enabled"
const TICKET_META := &"lab_shot_ticket"
const SEARCH_RADIUS := 30.0
const MAX_EVENTS_PER_TICK := 2
const MAX_PENDING_EVENTS := 16
const MAX_PATHS_PER_EVENT := 2
const MAX_VOICES := 24
const MAX_AMPLITUDE_SUM := 0.5
const MIN_AMPLITUDE := 0.005
const MAX_DELAY_S := 0.25
const MAX_PCM_BYTES := 262144
# Provisional pressure-amplitude factors, not measured material data.
const REFLECTIVITY := {
	&"concrete": 0.45, &"stone": 0.45, &"metal": 0.55,
	&"brick": 0.40, &"wood": 0.28, &"glass": 0.40,
	&"fabric": 0.10, &"grass": 0.12, &"soil": 0.15,
}

class ReflectionSlot:
	var voice: AudioStreamPlayer3D
	var source_id := 0
	var original: AudioStream
	var kind: StringName = &""

var _events: Array[Dictionary] = []
var _slots: Array[ReflectionSlot] = []
var _ticket := 0
var max_detour_rays_per_tick := 0
var rays_total := 0
var max_rays_per_tick := 0
var dropped_events := 0
var rendered_paths := 0
var dropped_paths := 0
var last_paths: Array[Dictionary] = []


static func scope(context: Node) -> Node:
	var scene := context.get_tree().current_scene
	if scene != null and scene.get_viewport() == context.get_viewport():
		return scene
	return context.get_viewport()


static func enabled(context: Node) -> bool:
	return bool(scope(context).get_meta(ENABLE_META, true))


static func detours_enabled(context: Node) -> bool:
	return bool(scope(context).get_meta(DETOUR_META, true))


static func materials_enabled(context: Node) -> bool:
	return bool(scope(context).get_meta(MATERIAL_META, true))


static func set_materials_enabled(context: Node, value: bool) -> void:
	scope(context).set_meta(MATERIAL_META, value)
	var renderer := existing(context)
	if renderer != null:
		renderer.cancel_kind(&"reflection")


static func any_enabled(context: Node) -> bool:
	return enabled(context) or detours_enabled(context)


static func set_detours_enabled(context: Node, value: bool) -> void:
	scope(context).set_meta(DETOUR_META, value)
	var renderer := existing(context)
	if not value and renderer != null:
		renderer.cancel_kind(&"detour")


static func existing(context: Node) -> LabEarlyReflections:
	return scope(context).get_node_or_null(NODE_NAME) as LabEarlyReflections


static func acquire(context: Node) -> LabEarlyReflections:
	var renderer := existing(context)
	if renderer == null:
		renderer = LabEarlyReflections.new()
		renderer.name = NODE_NAME
		scope(context).add_child(renderer)
	return renderer


static func set_enabled(context: Node, value: bool) -> void:
	scope(context).set_meta(ENABLE_META, value)
	var renderer := existing(context)
	if not value and renderer != null:
		renderer.cancel_kind(&"reflection")


static func reserved(voice: Node) -> bool:
	return voice.has_meta(TICKET_META)


static func release(voice: Node) -> void:
	if voice.has_meta(TICKET_META):
		voice.remove_meta(TICKET_META)


func _ready() -> void:
	top_level = true
	# Start the paired native 3D voices before ordinary physics callbacks.
	process_physics_priority = -100
	# Pre-create silent slots before the first physics render; newly added
	# native 3D players may otherwise miss that tick's internal notification.
	for index in MAX_VOICES:
		_create_slot()
	set_physics_process(false)


## A reserved dry voice is never discarded for acoustic budget reasons.
## If the queue is full, the caller falls back to the original dry path.
func submit(source: Node3D, at: Vector3, clip: AudioStream,
		gain_db: float, pitch: float, direct: Node = null) -> bool:
	if not any_enabled(self) or clip == null or not is_instance_valid(source):
		return false
	if _events.size() >= MAX_PENDING_EVENTS:
		dropped_events += 1
		return false
	_ticket += 1
	if direct != null:
		direct.set_meta(TICKET_META, _ticket)
	_events.append({"source": weakref(source), "source_id": source.get_instance_id(),
		"position": at, "clip": clip, "gain_db": gain_db, "pitch": pitch,
		"direct": weakref(direct) if direct != null else null, "ticket": _ticket})
	set_physics_process(true)
	return true


func _physics_process(_delta: float) -> void:
	var tick_rays := 0
	var detour_rays := 0
	var sampled := 0
	var events := _events
	_events = []
	for event in events:
		var source := event.source.get_ref() as Node3D
		var direct: Node = null
		if event.direct != null:
			direct = event.direct.get_ref() as Node
			if not is_instance_valid(direct) or int(direct.get_meta(TICKET_META, -1)) != event.ticket:
				continue
			release(direct)
		if not is_instance_valid(source):
			continue
		var camera := get_viewport().get_camera_3d()
		if any_enabled(self) and camera != null and sampled < MAX_EVENTS_PER_TICK:
			var position: Vector3 = event.position
			var listener := camera.global_position
			var profile: Dictionary = LabSpatialAudio.PROFILES[&"Gunshots"]
			if position.distance_to(listener) < float(profile.max_distance):
				sampled += 1
				var exclusions: Array[RID] = []
				_exclude_ancestors(source, exclusions)
				_exclude_ancestors(camera, exclusions)
				var space := get_world_3d().direct_space_state
				var paths: Array = []
				if enabled(self):
					var result := LabReflectionGeometry.find_paths(space,
						position, listener, SEARCH_RADIUS, exclusions, materials_enabled(self))
					tick_rays += int(result.queries)
					paths.append_array(result.paths)
				if detours_enabled(self) and detour_rays < MAX_DETOUR_RAYS_PER_TICK:
					var indirect := LabIndirectGeometry.find_path(space, position, listener,
						exclusions, MAX_DETOUR_RAYS_PER_TICK - detour_rays)
					detour_rays += int(indirect.queries)
					paths.append_array(indirect.paths)
				last_paths = _rank_paths(paths, profile)
				for path in last_paths:
					_render_path(event, path)
		elif any_enabled(self):
			dropped_events += 1
		if direct is LabOcclusionVoice:
			direct.start_cue_now()
		elif direct is AudioStreamPlayer3D or direct is AudioStreamPlayer:
			direct.play()
	max_detour_rays_per_tick = maxi(max_detour_rays_per_tick, detour_rays)
	rays_total += tick_rays + detour_rays
	max_rays_per_tick = maxi(max_rays_per_tick, tick_rays + detour_rays)
	if _events.is_empty():
		set_physics_process(false)


func _render_path(event: Dictionary, path: Dictionary) -> void:
	var slot := _acquire_slot()
	if slot == null:
		dropped_paths += 1
		return
	var kind: StringName = path.get("kind", &"reflection")
	var bus := LabAcousticMaterial.filter_bus(int(path.get("cutoff_hz", 0)))
	# Never fall through to Master if the filter route is absent.
	if bus.is_empty() or AudioServer.get_bus_index(bus) < 0:
		dropped_paths += 1
		return
	var padded := delayed_pcm(event.clip, path.extra_delay_s, event.pitch)
	if padded == null:
		dropped_paths += 1
		return
	var voice := slot.voice
	voice.bus = bus
	voice.global_position = path.point
	voice.stream = padded
	voice.pitch_scale = event.pitch
	voice.volume_db = float(event.gain_db) + linear_to_db(path.amplitude)
	voice.max_db = voice.volume_db
	slot.source_id = event.source_id
	slot.original = event.clip
	slot.kind = kind
	voice.play()
	rendered_paths += 1


## Encode the delay in PCM, including pitch-rate compensation. No external
## decoder or copied recording variant. Gunshot imports are small PCM WAVs.
## Unsupported/looped sources fall back to dry rather than a false echo.
static func delayed_pcm(clip: AudioStream, seconds: float, pitch: float) -> AudioStreamWAV:
	if not clip is AudioStreamWAV or clip.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		return null
	if clip.format != AudioStreamWAV.FORMAT_16_BITS:
		return null
	if not is_finite(seconds) or not is_finite(pitch) or seconds < 0.0 or seconds > MAX_DELAY_S or pitch <= 0.0 or pitch > 4.0:
		return null
	var frame_bytes := 4 if clip.stereo else 2
	var frames := roundi(seconds * clip.mix_rate * pitch)
	var original: PackedByteArray = clip.data
	var prefix_bytes := frames * frame_bytes
	if original.is_empty() or original.size() + prefix_bytes > MAX_PCM_BYTES:
		return null
	var pcm := PackedByteArray()
	pcm.resize(prefix_bytes)
	pcm.fill(0)
	pcm.append_array(original)
	var delayed := AudioStreamWAV.new()
	delayed.format = clip.format
	delayed.mix_rate = clip.mix_rate
	delayed.stereo = clip.stereo
	delayed.data = pcm
	return delayed


func _rank_paths(paths: Array, profile: Dictionary) -> Array[Dictionary]:
	var selected: Array[Dictionary] = []
	for original: Dictionary in paths:
		var path := original.duplicate()
		var length: float = path.length_m
		var range_m: float = profile.max_distance
		var amplitude := minf(1.0, float(profile.unit_size) / maxf(length, 0.01))
		amplitude *= clampf(1.0 - length / range_m, 0.0, 1.0)
		amplitude *= float(path.get("factor", REFLECTIVITY.get(path.surface, 0.25)))
		if amplitude < MIN_AMPLITUDE:
			continue
		path["amplitude"] = amplitude
		selected.append(path)
	selected.sort_custom(func(a: Dictionary, b: Dictionary): return a.amplitude > b.amplitude)
	if selected.size() > MAX_PATHS_PER_EVENT:
		selected.resize(MAX_PATHS_PER_EVENT)
	var total := 0.0
	for path in selected:
		total += float(path.amplitude)
	if total > MAX_AMPLITUDE_SUM:
		for path in selected:
			path.amplitude *= MAX_AMPLITUDE_SUM / total
	return selected


func _acquire_slot() -> ReflectionSlot:
	for slot in _slots:
		if not slot.voice.playing:
			return slot
	return null


func _create_slot() -> void:
	var slot := ReflectionSlot.new()
	slot.voice = AudioStreamPlayer3D.new()
	slot.voice.bus = &"Gunshots"
	# Attenuate once using full path length, but pan from the last reflection.
	slot.voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	slot.voice.max_distance = 0.0
	slot.voice.attenuation_filter_db = 0.0
	slot.voice.area_mask = 0
	add_child(slot.voice)
	_slots.append(slot)


func cancel_source(source: Node) -> void:
	var id := source.get_instance_id()
	for event in _events:
		if event.source_id == id:
			_release_event(event)
	_events = _events.filter(func(event: Dictionary): return event.source_id != id)
	for slot in _slots:
		if slot.source_id == id:
			_stop_slot(slot)


func cancel_kind(kind: StringName) -> void:
	# Disabling one contribution must not suppress the other or the dry shot.
	if not any_enabled(self):
		_events = _events.filter(func(event: Dictionary): return event.direct != null)
	for slot in _slots:
		if slot.kind == kind:
			_stop_slot(slot)
	last_paths = last_paths.filter(func(path: Dictionary): return path.get("kind", &"reflection") != kind)
	if _events.is_empty():
		set_physics_process(false)


func _release_event(event: Dictionary) -> void:
	if event.direct != null:
		var direct: Node = event.direct.get_ref() as Node
		if is_instance_valid(direct) and int(direct.get_meta(TICKET_META, -1)) == event.ticket:
			release(direct)


func _stop_slot(slot: ReflectionSlot) -> void:
	slot.voice.stop()
	slot.voice.stream = null
	slot.source_id = 0
	slot.original = null
	slot.kind = &""


func _exclude_ancestors(node: Node, excluded: Array[RID]) -> void:
	var ancestor := node
	while ancestor != null:
		if ancestor is CollisionObject3D:
			excluded.append(ancestor.get_rid())
		ancestor = ancestor.get_parent()
