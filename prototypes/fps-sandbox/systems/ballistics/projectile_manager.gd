class_name LabProjectileManager
extends Node3D
## Scene-owned, local-only simulator. A single mesh renders bounded debug trails.

signal resolved(result: Dictionary)

const MAX_ACTIVE := 128
const MAX_HISTORY := 24
const HISTORY_SECONDS := 2.5
const REPLAY_SECONDS := 3.0
const METRIC_SAMPLES := 180
var enabled := false
var debug_trajectories := true
var render_enabled := true
var last_event: Dictionary = {}
var active: Array[LabProjectileState] = []
var _history: Array[Dictionary] = []
var _next_id := 0
var last_tick_queries := 0
var total_queries := 0
var peak_active := 0
var terminal_count := 0
var simulation_p95_usec := 0
var simulation_p99_usec := 0
var render_usec := 0
var _pending_queries := 0
var _samples: Array[int] = []
var _metric_tick := 0
var _last_points := PackedVector3Array()
var _last_times := PackedFloat32Array()
var _replay_points := PackedVector3Array()
var _replay_times := PackedFloat32Array()
var replay_elapsed := REPLAY_SECONDS
var _mesh := ImmediateMesh.new()
var _view: MeshInstance3D
var _material := StandardMaterial3D.new()


func _ready() -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_material.no_depth_test = false
	_view = MeshInstance3D.new()
	_view.mesh = _mesh
	_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_view)
	_view.top_level = true
	_view.global_transform = Transform3D.IDENTITY


func has_capacity() -> bool:
	return active.size() < MAX_ACTIVE


func launch(eye: Vector3, muzzle: Vector3, direction: Vector3, config: GunplayConfig,
		exclusions: Array[RID], damage_policy: Callable = Callable()) -> Dictionary:
	_next_id += 1
	var id := _next_id
	if active.size() >= MAX_ACTIVE:
		last_event = {"projectile_id": id, "kind": &"capacity", "position": muzzle}
		return last_event.duplicate()
	var space := get_world_3d().direct_space_state
	var end := eye + direction * clampf(config.projectile_profile.maximum_distance, 1.0, ProjectileProfile.MAX_DISTANCE)
	var aim := LabProjectileSimulator.cast(space, eye, end, exclusions)
	var target: Vector3 = aim.get("position", end)
	var bearing := muzzle.direction_to(target)
	if bearing.dot(direction) <= 0.0:
		bearing = direction
	var state := LabProjectileState.new()
	state.setup(id, muzzle, bearing, config, exclusions, damage_policy)
	_update_gravity(state, get_tree().get_nodes_in_group(LabGravityVolume.GROUP))
	state.pending_obstruction = LabProjectileSimulator.cast(space, eye, muzzle, exclusions)
	active.append(state)
	peak_active = maxi(peak_active, active.size())
	_pending_queries += int(not eye.is_equal_approx(end)) + int(not eye.is_equal_approx(muzzle))
	return {"projectile_id": id, "kind": &"launched", "position": muzzle,
		"visual_velocity": state.velocity, "visual_acceleration": state.acceleration,
		"visual_damping": state.drag, "visual_lifetime": state.maximum_age,
		"visual_range": state.maximum_distance}


func _physics_process(delta: float) -> void:
	var started := Time.get_ticks_usec()
	last_tick_queries = _pending_queries
	_pending_queries = 0
	var space := get_world_3d().direct_space_state
	var regions: Array[Node] = []
	if not active.is_empty():
		regions = get_tree().get_nodes_in_group(LabGravityVolume.GROUP)
	# Existing in-flight projectiles finish even if the mode is turned off.
	# Resolve oldest first for a stable order within each simulation tick.
	var index := 0
	while index < active.size():
		var state := active[index]
		_update_gravity(state, regions)
		var before := state.collision_queries
		var result := LabProjectileSimulator.step(state, delta, space)
		last_tick_queries += state.collision_queries - before
		if result.is_empty():
			index += 1
			continue
		active.remove_at(index)
		last_event = result
		terminal_count += 1
		_last_points = state.history
		_last_times = state.history_times
		if _history.size() >= MAX_HISTORY:
			_history.pop_front()
		_history.append({"points": state.history, "remaining": HISTORY_SECONDS,
			"color": Color(0.4, 1.0, 0.6) if result.has("normal") else Color(0.6, 0.65, 0.8)})
		resolved.emit(result)
	for history_index in range(_history.size() - 1, -1, -1):
		_history[history_index]["remaining"] = float(_history[history_index]["remaining"]) - delta
		if float(_history[history_index]["remaining"]) <= 0.0:
			_history.remove_at(history_index)
	total_queries += last_tick_queries
	var elapsed := Time.get_ticks_usec() - started
	if _samples.size() >= METRIC_SAMPLES:
		_samples.pop_front()
	_samples.append(elapsed)
	_metric_tick += 1
	if _metric_tick % 30 == 0:
		var sorted := _samples.duplicate()
		sorted.sort()
		simulation_p95_usec = sorted[clampi(ceili(sorted.size() * 0.95) - 1, 0, sorted.size() - 1)]
		simulation_p99_usec = sorted[clampi(ceili(sorted.size() * 0.99) - 1, 0, sorted.size() - 1)]
	if is_replaying():
		replay_elapsed = minf(REPLAY_SECONDS, replay_elapsed + delta)
	var render_started := Time.get_ticks_usec()
	if render_enabled:
		_redraw()
	render_usec = Time.get_ticks_usec() - render_started


func _update_gravity(state: LabProjectileState, regions: Array) -> void:
	var fallback := Vector3.DOWN * state.profile.gravity
	var selected: LabGravityVolume
	for region: LabGravityVolume in regions:
		if region.contains_point(state.position) and (selected == null or region.priority > selected.priority):
			selected = region
	state.acceleration = selected.acceleration_at(state.position, fallback) if selected != null else fallback


func replay_last() -> bool:
	if _last_points.size() < 2:
		return false
	_replay_points = _last_points.duplicate()
	_replay_times = _last_times.duplicate()
	replay_elapsed = 0.0
	return true


func is_replaying() -> bool:
	return replay_elapsed < REPLAY_SECONDS and _replay_points.size() >= 2


func clear() -> void:
	active.clear()
	_history.clear()
	last_event = {}
	_last_points.clear()
	_last_times.clear()
	_replay_points.clear()
	_replay_times.clear()
	replay_elapsed = REPLAY_SECONDS
	last_tick_queries = 0
	total_queries = 0
	_pending_queries = 0
	peak_active = 0
	terminal_count = 0
	_samples.clear()
	_metric_tick = 0
	simulation_p95_usec = 0
	simulation_p99_usec = 0
	render_usec = 0
	_mesh.clear_surfaces()


func _redraw() -> void:
	# Avoid rebuilding an empty mesh on every idle tick.
	var has_lines := false
	for state in active:
		if debug_trajectories or state.config.effects_intensity > 0.0:
			has_lines = true
			break
	if is_replaying():
		has_lines = true
	if debug_trajectories and not _history.is_empty():
		has_lines = true
	if _mesh.get_surface_count() > 0:
		_mesh.clear_surfaces()
	if not has_lines:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _material)
	for state in active:
		if not debug_trajectories and state.config.effects_intensity <= 0.0:
			continue
		var color := Color(1.0, 0.76, 0.23)
		_draw(state.history, color, 0 if debug_trajectories else maxi(0, state.history.size() - 3))
		# A small world-space cross remains visible when looking down the trail.
		for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			_mesh.surface_set_color(color)
			_mesh.surface_add_vertex(state.position - axis * 0.035)
			_mesh.surface_set_color(color)
			_mesh.surface_add_vertex(state.position + axis * 0.035)
	if debug_trajectories:
		for trace in _history:
			_draw(trace["points"], trace["color"], 0)
	if is_replaying():
		_draw_replay()
	_mesh.surface_end()


func _draw_replay() -> void:
	var color := Color(0.65, 0.45, 1.0)
	var end_time := lerpf(_replay_times[0], _replay_times[-1], replay_elapsed / REPLAY_SECONDS)
	var head := _replay_points[0]
	for index in range(1, _replay_points.size()):
		var from_time := _replay_times[index - 1]
		var to_time := _replay_times[index]
		if from_time > end_time:
			break
		var weight := clampf((end_time - from_time) / maxf(to_time - from_time, 0.000001), 0.0, 1.0)
		head = _replay_points[index - 1].lerp(_replay_points[index], weight)
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(_replay_points[index - 1])
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(head)
		if weight < 1.0:
			break
	for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(head - axis * 0.15)
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(head + axis * 0.15)


func _draw(points: PackedVector3Array, color: Color, start: int) -> void:
	for index in range(start, points.size() - 1):
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(points[index])
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(points[index + 1])
