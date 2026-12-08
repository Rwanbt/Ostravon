class_name LabProjectileManager
extends Node3D
## Scene-owned, local-only simulator. A single mesh renders bounded debug trails.

signal resolved(result: Dictionary)

const MAX_ACTIVE := 128
const MAX_HISTORY := 24
const HISTORY_SECONDS := 2.5
var enabled := false
var debug_trajectories := true
var last_event: Dictionary = {}
var active: Array[LabProjectileState] = []
var _history: Array[Dictionary] = []
var _next_id := 0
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
		exclusions: Array[RID]) -> Dictionary:
	_next_id += 1
	var id := _next_id
	if active.size() >= MAX_ACTIVE:
		last_event = {"projectile_id": id, "kind": &"capacity", "position": muzzle}
		return last_event.duplicate()
	var space := get_world_3d().direct_space_state
	var end := eye + direction * clampf(config.lab_projectile_range, 1.0, 250.0)
	var aim := LabProjectileSimulator.cast(space, eye, end, exclusions)
	var target: Vector3 = aim.get("position", end)
	var bearing := muzzle.direction_to(target)
	if bearing.dot(direction) <= 0.0:
		bearing = direction
	var state := LabProjectileState.new()
	state.setup(id, muzzle, bearing, config, exclusions)
	state.pending_obstruction = LabProjectileSimulator.cast(space, eye, muzzle, exclusions)
	active.append(state)
	return {"projectile_id": id, "kind": &"launched", "position": muzzle}


func _physics_process(delta: float) -> void:
	# Existing in-flight projectiles finish even if the mode is turned off.
	# Resolve oldest first for a stable order within each simulation tick.
	var index := 0
	while index < active.size():
		var state := active[index]
		var result := LabProjectileSimulator.step(state, delta, get_world_3d().direct_space_state)
		if result.is_empty():
			index += 1
			continue
		active.remove_at(index)
		last_event = result
		if _history.size() >= MAX_HISTORY:
			_history.pop_front()
		_history.append({"points": state.history, "remaining": HISTORY_SECONDS,
			"color": Color(0.4, 1.0, 0.6) if result.has("normal") else Color(0.6, 0.65, 0.8)})
		resolved.emit(result)
	for history_index in range(_history.size() - 1, -1, -1):
		_history[history_index]["remaining"] = float(_history[history_index]["remaining"]) - delta
		if float(_history[history_index]["remaining"]) <= 0.0:
			_history.remove_at(history_index)
	_redraw()


func clear() -> void:
	active.clear()
	_history.clear()
	last_event = {}
	_mesh.clear_surfaces()


func _redraw() -> void:
	# Avoid rebuilding an empty mesh on every idle tick.
	var has_lines := false
	for state in active:
		if debug_trajectories or state.config.effects_intensity > 0.0:
			has_lines = true
			break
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
	_mesh.surface_end()


func _draw(points: PackedVector3Array, color: Color, start: int) -> void:
	for index in range(start, points.size() - 1):
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(points[index])
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(points[index + 1])
