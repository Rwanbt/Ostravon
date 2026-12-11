extends RefCounted
## Lab-only fitted visibility bounds.
##
## Builds per-joint bind AABBs once from the current morphology, then applies
## their transformed union to each skinned mesh as a transient custom_aabb.
## The raw lab default remains untouched until enable() is called. Morphology
## changes must call rebuild(); pose changes only call apply_current_pose().
## No runtime system or canonical asset is modified.

const JointEnvelope := preload("res://systems/character/animation/human_joint_envelope.gd")
const SUPPORTED_MESH_COUNT := 5
const SUPPORTED_BONE_COUNT := 53

var _meshes: Array[MeshInstance3D] = []
var _skeleton: Skeleton3D
var _envelopes: Dictionary = {}
var _saved_bounds: Dictionary = {}
var _enabled := false
var _built := false
var _build_count := 0
var _last_error := ""


func fit_model(model: Node3D, skeleton: Skeleton3D) -> bool:
	_meshes.clear()
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.skin != null and mesh.mesh != null:
			_meshes.append(mesh)
	_meshes.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool:
		return String(a.name) < String(b.name))
	_skeleton = skeleton
	_last_error = _validate_layout()
	if not _last_error.is_empty():
		_built = false
		return false
	_envelopes.clear()
	for mesh: MeshInstance3D in _meshes:
		if not _saved_bounds.has(mesh):
			_saved_bounds[mesh] = mesh.custom_aabb
		var envelope := JointEnvelope.new()
		envelope.fit_mesh(mesh)
		_envelopes[mesh] = envelope
	_built = true
	_build_count += 1
	return true


func enable(model: Node3D, skeleton: Skeleton3D) -> bool:
	if not fit_model(model, skeleton):
		_enabled = false
		restore()
		return false
	_enabled = true
	apply_current_pose()
	return true


func rebuild() -> bool:
	if not _built or _skeleton == null:
		_last_error = "bounds not built"
		return false
	if not _validate_layout().is_empty():
		_last_error = _validate_layout()
		disable()
		return false
	for mesh: MeshInstance3D in _meshes:
		var envelope := JointEnvelope.new()
		envelope.fit_mesh(mesh)
		_envelopes[mesh] = envelope
	_build_count += 1
	if _enabled:
		apply_current_pose()
	return true


func disable() -> void:
	_enabled = false
	restore()


func set_enabled(value: bool) -> void:
	_enabled = value
	if _enabled:
		apply_current_pose()
	else:
		restore()


func apply_current_pose() -> void:
	if not _enabled or not _built:
		return
	for mesh: MeshInstance3D in _meshes:
		var envelope: RefCounted = _envelopes.get(mesh)
		if envelope == null:
			continue
		mesh.custom_aabb = envelope.build_union(mesh.skin, _skeleton)


func restore() -> void:
	for mesh: MeshInstance3D in _meshes:
		mesh.custom_aabb = _saved_bounds.get(mesh, AABB())
	_enabled = false


func enabled() -> bool:
	return _enabled


func built() -> bool:
	return _built


func build_count() -> int:
	return _build_count


func error() -> String:
	return _last_error


func mesh_count() -> int:
	return _meshes.size()


func _validate_layout() -> String:
	if _skeleton == null:
		return "no skeleton"
	if _meshes.size() != SUPPORTED_MESH_COUNT:
		return "expected %d skinned meshes, got %d" % [SUPPORTED_MESH_COUNT, _meshes.size()]
	if _skeleton.get_bone_count() != SUPPORTED_BONE_COUNT:
		return "expected %d bones, got %d" % [SUPPORTED_BONE_COUNT, _skeleton.get_bone_count()]
	for mesh: MeshInstance3D in _meshes:
		if mesh.skin == null:
			return "mesh without skin: " + String(mesh.name)
		if mesh.get_parent() != _skeleton:
			return "mesh is not a direct child of the skeleton: " + String(mesh.name)
		if not mesh.global_transform.is_equal_approx(_skeleton.global_transform):
			return "unsupported mesh/skeleton transform: " + String(mesh.name)
		if mesh.mesh.get_surface_count() == 0:
			return "mesh without surfaces: " + String(mesh.name)
	return ""
