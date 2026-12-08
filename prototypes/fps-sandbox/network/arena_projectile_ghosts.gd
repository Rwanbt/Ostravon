class_name ArenaProjectileGhosts
extends Node3D
## Client presentation only. Confirmed departure is extrapolated visually,
## never queried against colliders or allowed to apply damage. The server
## terminal event reconciles it. A life ID prevents stale hit feedback.

const MAX_PENDING := 256
var pending: Dictionary[int, int] = {}
var active: Dictionary[int, LabProjectileState] = {}
var confirmed_terminals := 0
var _mesh := ImmediateMesh.new()
var _material := StandardMaterial3D.new()


func _ready() -> void:
	var view := MeshInstance3D.new()
	view.mesh = _mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = Color(1.0, 0.8, 0.3)
	add_child(view)
	view.top_level = true
	view.global_transform = Transform3D.IDENTITY


func begin(life: int, result: Dictionary) -> void:
	var id := int(result.get("projectile_id", 0))
	if id <= 0 or pending.has(id):
		return
	if pending.size() >= MAX_PENDING:
		var oldest: int = pending.keys()[0]
		pending.erase(oldest)
		active.erase(oldest)
	pending[id] = life
	var state := LabProjectileState.new()
	state.id = id
	state.config = GunplayConfig.new()
	state.position = result["position"]
	state.velocity = result["visual_velocity"]
	state.acceleration = result["visual_acceleration"]
	state.drag = clampf(float(result["visual_damping"]), 0.0, 2.0)
	state.maximum_age = clampf(float(result["visual_lifetime"]), 0.1, ProjectileProfile.MAX_LIFETIME)
	state.maximum_distance = clampf(float(result["visual_range"]), 1.0, ProjectileProfile.MAX_DISTANCE)
	state.history.append(state.position)
	state.history_times.append(0.0)
	active[id] = state


func finish(life: int, result: Dictionary) -> bool:
	var id := int(result.get("projectile_id", 0))
	if pending.get(id, -1) != life:
		return false
	pending.erase(id)
	active.erase(id)
	confirmed_terminals += 1
	return true


func discard_before(life: int) -> void:
	for id in pending.keys():
		if pending[id] < life:
			pending.erase(id)
			active.erase(id)


func _physics_process(delta: float) -> void:
	for id in active.keys():
		if not LabProjectileSimulator.step(active[id], delta, null).is_empty():
			active.erase(id)
	if _mesh.get_surface_count() > 0:
		_mesh.clear_surfaces()
	if active.is_empty() or DisplayServer.get_name() == "headless":
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _material)
	for state in active.values():
		var points: PackedVector3Array = state.history
		for index in range(maxi(0, points.size() - 3), points.size() - 1):
			_mesh.surface_add_vertex(points[index])
			_mesh.surface_add_vertex(points[index + 1])
		# A visible head even if a projectile has only one sampled point.
		_mesh.surface_add_vertex(state.position - Vector3.UP * 0.06)
		_mesh.surface_add_vertex(state.position + Vector3.UP * 0.06)
	_mesh.surface_end()
