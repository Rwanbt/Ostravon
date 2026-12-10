class_name LabOcclusionVoice
extends AudioStreamPlayer3D
## Direct-path presentation approximation. Bounded rays per sample,
## no propagation solver or changes to the authoritative collision state.

const SAMPLE_INTERVAL := 0.1
const TRANSITION_SECONDS := 0.12
const ENDPOINT_MARGIN := 0.04
const WORLD_MASK := 1
const MAX_CHARACTER_SKIPS := 2
const CLEAR_CUTOFF := 5000.0
const CLEAR_FILTER_DB := -24.0
# Authored calibration values, not measured transmission coefficients.
const MATERIALS := {
	&"concrete": Vector2(-16.0, 1200.0),
	&"stone": Vector2(-16.0, 1200.0),
	&"metal": Vector2(-16.0, 1000.0),
	&"brick": Vector2(-14.0, 1400.0),
	&"wood": Vector2(-8.0, 2000.0),
	&"glass": Vector2(-5.0, 3000.0),
}
const GENERIC := Vector2(-12.0, 1600.0)
const CLEAR := Vector2(0.0, CLEAR_CUTOFF)

var occlusion_enabled := true
var occlusion_surface: StringName = &""
var occlusion_loss_db := 0.0
var ray_count := 0
var ray_time_usec := 0
var _nominal_db := 0.0
var _target := CLEAR
var _cutoff := CLEAR_CUTOFF
var _remaining := 0.0
var _pending := false
var _sample_deferred := false
var _query := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	set_physics_process(false)


func set_nominal_gain(gain_db: float) -> void:
	_nominal_db = gain_db
	_apply_acoustics()


## Schedule the query on the physics thread before the initial transient.
## Repeated events on an active voice share its cached obstruction state.
func queue_cue() -> void:
	_pending = true
	set_physics_process(true)


func cancel_cue() -> void:
	_pending = false
	stop()
	_reset_acoustics()
	set_physics_process(false)


func is_busy() -> bool:
	return _pending or playing


func _physics_process(delta: float) -> void:
	if not is_busy():
		_reset_acoustics()
		set_physics_process(false)
		return
	var initial := _pending and not playing
	_remaining -= delta
	if initial or _remaining <= 0.0:
		if initial:
			_target = CLEAR
			occlusion_surface = &""
		_target = _sample_direct_path()
		_remaining = 0.0 if _sample_deferred else SAMPLE_INTERVAL
	if initial:
		occlusion_loss_db = _target.x
		_cutoff = _target.y
	else:
		var blend := 1.0 - exp(-delta / TRANSITION_SECONDS)
		occlusion_loss_db = lerpf(occlusion_loss_db, _target.x, blend)
		_cutoff = lerpf(_cutoff, _target.y, blend)
	_apply_acoustics()
	if _pending:
		_pending = false
		play()



func _sample_direct_path() -> Vector2:
	_sample_deferred = false
	var camera := get_viewport().get_camera_3d()
	if not occlusion_enabled or camera == null:
		occlusion_surface = &""
		return CLEAR
	var start := camera.global_position
	var finish := global_position
	var distance := start.distance_to(finish)
	if distance <= ENDPOINT_MARGIN * 2.0 or (max_distance > 0.0 and distance >= max_distance):
		occlusion_surface = &""
		return CLEAR
	var budget := LabAcousticDirectBudget.acquire(get_viewport())
	var reserved := MAX_CHARACTER_SKIPS + 1
	if not budget.reserve(reserved):
		_sample_deferred = true
		return _target
	occlusion_surface = &""
	var direction := start.direction_to(finish)
	_query.from = start + direction * ENDPOINT_MARGIN
	_query.to = finish - direction * ENDPOINT_MARGIN
	_query.collision_mask = WORLD_MASK
	_query.collide_with_areas = false
	_query.collide_with_bodies = true
	_query.hit_from_inside = true
	var excluded: Array[RID] = []
	_exclude_ancestors(camera, excluded)
	_exclude_ancestors(self, excluded)
	_query.exclude = excluded
	var space := get_world_3d().direct_space_state
	for attempt in range(MAX_CHARACTER_SKIPS + 1):
		var started := Time.get_ticks_usec()
		var result := space.intersect_ray(_query)
		ray_count += 1
		ray_time_usec += Time.get_ticks_usec() - started
		if result.is_empty():
			budget.finish(reserved, attempt + 1)
			return CLEAR
		if not result.collider is CharacterBody3D:
			occlusion_surface = CombatSurface.identify(result.collider)
			budget.finish(reserved, attempt + 1)
			return MATERIALS.get(occlusion_surface, GENERIC)
		excluded.append(result.rid)
		_query.exclude = excluded
	budget.finish(reserved, reserved)
	return CLEAR


func _exclude_ancestors(node: Node, excluded: Array[RID]) -> void:
	var ancestor := node
	while ancestor != null:
		if ancestor is CollisionObject3D:
			excluded.append(ancestor.get_rid())
		ancestor = ancestor.get_parent()


func _apply_acoustics() -> void:
	LabSpatialAudio.apply_event_gain(self, _nominal_db + occlusion_loss_db)
	attenuation_filter_cutoff_hz = _cutoff
	# Godot's native attenuation-dependent filter is not an independent
	# low-pass; lowering its cutoff changes the color without adding a bus.
	attenuation_filter_db = CLEAR_FILTER_DB


func _reset_acoustics() -> void:
	occlusion_surface = &""
	occlusion_loss_db = 0.0
	_target = CLEAR
	_cutoff = CLEAR_CUTOFF
	_remaining = 0.0
	_sample_deferred = false
	_apply_acoustics()


## Called by the shot renderer inside its physics update so direct and
## reflected play commands share the same mixer scheduling opportunity.
func start_cue_now() -> void:
	_pending = false
	_target = CLEAR
	occlusion_surface = &""
	_target = _sample_direct_path()
	occlusion_loss_db = _target.x
	_cutoff = _target.y
	_remaining = 0.0 if _sample_deferred else SAMPLE_INTERVAL
	_apply_acoustics()
	play()
	set_physics_process(true)
