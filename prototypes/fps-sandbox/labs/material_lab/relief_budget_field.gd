extends Node3D
## Bounded regular grid, same phase/revision/profile. Counts all submitted
## tiles conservatively (no frustum subtraction). No gameplay/streaming.
const CACHE := preload("res://labs/material_lab/relief_mesh_cache.gd")
const MAX_SIDE := 8
const MAX_BUDGET := 2000000
var cache := CACHE.new()
var patches: Array[HybridReliefPatch] = []
var review: GeneratedPlasterPreview
var profile := 0
var budget := 300000
var mesh_triangles := 0
var active_mesh: ArrayMesh
var lease_key := ""
var far_radius := 0.0
var active_count := 0
var submitted_triangles := 0
var _last_camera := Vector3.ZERO
var _has_camera := false


func configure(source: GeneratedPlasterPreview,side: int,count: int = 0,triangle_budget: int = 300000) -> bool:
	if source == null or not source.is_relief_study or side < 1 or side > MAX_SIDE \
			or count not in [0,256] or triangle_budget < side*side*2 or triangle_budget > MAX_BUDGET:
		return false
	clear_field()
	review = source
	profile = count
	budget = triangle_budget
	# Precompute once during setup, release the lease while no detail is needed.
	var mesh := cache.acquire(source,count)
	if mesh == null:
		return false
	mesh_triangles = mesh.surface_get_array_index_len(0)/3
	cache.release(cache.key_for(source,count))
	for y in side:
		for x in side:
			var patch := HybridReliefPatch.build(source,count,true)
			if patch == null:
				clear_field()
				return false
			patch.position = Vector3((x-(side-1)*0.5)*HybridReliefPatch.TILE_M,0,(y-(side-1)*0.5)*HybridReliefPatch.TILE_M)
			add_child(patch)
			if not patches.is_empty():
				var first := patches[0]
				patch.native_material = first.native_material
				patch.parallax_material = first.parallax_material
				patch.progressive_material = first.progressive_material
				patch.flat_node.mesh = first.flat_node.mesh
				patch.set_detail(HybridReliefPatch.Detail.PARALLAX)
			patches.append(patch)
	submitted_triangles = patches.size()*2
	return true


func set_budget(value: int) -> bool:
	if value < patches.size()*2 or value > MAX_BUDGET:
		return false
	budget = value
	if _has_camera:
		update_camera(_last_camera,0.0)
	return true


static func budget_radius(distances: Array[float], triangles: int, cap: int) -> float:
	if distances.is_empty() or triangles <= 2 or cap < distances.size()*2:
		return 0.0
	for d in distances:
		if not is_finite(d) or d < 0.0:
			return 0.0
	var slots := clampi((cap-distances.size()*2)/maxi(1,triangles-2),0,distances.size())
	if slots == 0:
		return 0.0
	var sorted := distances.duplicate()
	sorted.sort()
	# Strict < cutoff handles ties as a coherent field, not arbitrary IDs.
	return minf(HybridReliefPatch.MORPH_FAR,sorted[slots]) if slots < sorted.size() else HybridReliefPatch.MORPH_FAR


func update_camera(camera: Vector3,delta: float = 0.016) -> void:
	if not camera.is_finite() or not is_finite(delta) or delta < 0.0 or patches.is_empty():
		return
	_last_camera = camera
	_has_camera = true
	var distances: Array[float] = []
	for patch in patches:
		distances.append(patch.minimum_top_distance(camera))
	var target := budget_radius(distances,mesh_triangles,budget)
	# Shrink immediately for the hard cap. Grow gradually to avoid abrupt
	# admission; teleport/cap changes are not temporally qualified.
	far_radius = minf(target,far_radius+minf(delta,0.25)*4.0)
	var enabled: bool = far_radius > 0.0001 and float(distances.min()) < far_radius
	if enabled and active_mesh == null:
		active_mesh = cache.acquire(review,profile)
		if active_mesh != null:
			lease_key = cache.key_for(review,profile)
		else:
			enabled = false
			far_radius = 0.0
	var far := maxf(far_radius,0.0001)
	var near := far*HybridReliefPatch.MORPH_NEAR/HybridReliefPatch.MORPH_FAR
	active_count = 0
	submitted_triangles = 0
	patches[0].configure_progressive_shader(camera,near,far,enabled)
	for i in patches.size():
		var patch := patches[i]
		var admitted: bool = enabled and distances[i] < far_radius
		var desired_mesh: ArrayMesh = active_mesh if admitted else null
		if patch.geometry_node.mesh != desired_mesh:
			patch.geometry_node.mesh = desired_mesh
		patch.apply_progressive_state(distances[i],far,enabled)
		active_count += int(admitted)
		submitted_triangles += patch.triangle_count()
	if active_count == 0:
		_release_mesh()


func _release_mesh() -> void:
	if not lease_key.is_empty():
		cache.release(lease_key)
		lease_key = ""
	active_mesh = null


func clear_field() -> void:
	for patch in patches:
		patch.geometry_node.mesh = null
		remove_child(patch)
		patch.free()
	patches.clear()
	_release_mesh()
	review = null
	far_radius = 0.0
	active_count = 0
	submitted_triangles = 0
	mesh_triangles = 0
	_has_camera = false


func _exit_tree() -> void:
	for patch in patches:
		patch.geometry_node.mesh = null
	_release_mesh()
