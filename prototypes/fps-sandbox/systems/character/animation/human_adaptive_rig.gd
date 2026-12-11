extends RefCounted
## Refit the rest skeleton and inverse binds together. The morph geometry is
## already in the new bind space; changing only the pose would double-deform it.

const DATA_PATH = "res://assets/characters/human/rig_fit.json"
const FOUNDATION_PATH = "res://assets/characters/human/human_foundation.json"
static var _data: Dictionary = {}

var skeleton: Skeleton3D
var _model: Node3D
var _meshes: Array[MeshInstance3D] = []
var _neutral: Array[Transform3D] = []
var _indices: Array[int] = []
var _last: Dictionary = {}
var _model_origin: Vector3
var ground_offset: float = 0.0
var last_fit_usec: int = 0


func bind(model: Node3D) -> bool:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(FOUNDATION_PATH))
		if not parsed is Dictionary or not manifest is Dictionary:
			return false
		if parsed.get("foundation_sha256") != manifest.get("glb_sha256") or parsed.get("schema") != 1:
			return false
		if parsed["bones"].size() != 53 or parsed["morphs"].size() != 294:
			return false
		_data = parsed
	_model = model
	_model_origin = model.position
	_last.clear()
	_neutral.clear()
	_indices.clear()
	_meshes.clear()
	var rigs: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1:
		return false
	skeleton = rigs[0] as Skeleton3D
	if skeleton.get_bone_count() != _data["bones"].size():
		return false
	for i: int in skeleton.get_bone_count():
		var rest: Transform3D = skeleton.get_bone_global_rest(i)
		var index: int = _data["bones"].find(String(skeleton.get_bone_name(i)))
		if index < 0 or rest.origin.distance_to(_vec(_data["base"][index][0])) > 0.0001:
			return false
		_neutral.append(rest)
		_indices.append(index)
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.skin == null:
			continue
		if mesh.get_node_or_null(mesh.skeleton) != skeleton:
			return false
		# Imported Skin resources are shared by all instantiated characters.
		mesh.skin = mesh.skin.duplicate() as Skin
		for i: int in mesh.skin.get_bind_count():
			var bone: int = _bind_bone(mesh.skin, i)
			if bone < 0 or bone >= _neutral.size():
				return false
			if not (_neutral[bone] * mesh.skin.get_bind_pose(i)).is_equal_approx(Transform3D.IDENTITY):
				return false
		_meshes.append(mesh)
	return _meshes.size() == 5


func _bind_bone(skin: Skin, index: int) -> int:
	var name: StringName = skin.get_bind_name(index)
	return skeleton.find_bone(name) if not name.is_empty() else skin.get_bind_bone(index)


static func _vec(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


func fit(morphs: Dictionary) -> bool:
	if not is_instance_valid(skeleton):
		return false
	if _last == morphs:
		return true
	var started: int = Time.get_ticks_usec()
	var heads := PackedVector3Array()
	var tails := PackedVector3Array()
	for pair: Array in _data["base"]:
		heads.append(_vec(pair[0]))
		tails.append(_vec(pair[1]))
	var feet := PackedFloat32Array(_data["ground_base"])
	for key: String in morphs:
		var value: float = morphs[key]
		if is_zero_approx(value):
			continue
		var target: String = key + ("_min" if value < 0.0 else "_max")
		if not _data["morphs"].has(target):
			return false
		var weight: float = absf(value)
		var deltas: Array = _data["morphs"][target]
		for i: int in heads.size():
			heads[i] += _vec(deltas[i][0]) * weight
			tails[i] += _vec(deltas[i][1]) * weight
		if _data["ground_morphs"].has(target):
			var foot_delta: Array = _data["ground_morphs"][target]
			for i: int in feet.size():
				feet[i] += float(foot_delta[i]) * weight
	var fitted: Array[Transform3D] = []
	for i: int in skeleton.get_bone_count():
		var index: int = _indices[i]
		var original: Vector3 = _vec(_data["base"][index][1]) - _vec(_data["base"][index][0])
		var direction: Vector3 = tails[index] - heads[index]
		if not direction.is_finite() or direction.length() < 0.0001:
			return false
		# Preserve the original roll with the shortest-arc direction adjustment.
		var rotation := Quaternion(original.normalized(), direction.normalized())
		var basis: Basis = Basis(rotation) * _neutral[i].basis
		fitted.append(Transform3D(basis.orthonormalized(), heads[index]))
	for i: int in skeleton.get_bone_count():
		var parent: int = skeleton.get_bone_parent(i)
		var rest: Transform3D = fitted[i] if parent < 0 else fitted[parent].affine_inverse() * fitted[i]
		skeleton.set_bone_rest(i, rest)
	for mesh: MeshInstance3D in _meshes:
		for i: int in mesh.skin.get_bind_count():
			mesh.skin.set_bind_pose(i, fitted[_bind_bone(mesh.skin, i)].affine_inverse())
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	ground_offset = -feet[0]
	for y: float in feet:
		ground_offset = maxf(ground_offset, -y)
	_model.position = _model_origin + Vector3.UP * ground_offset
	_last = morphs.duplicate()
	last_fit_usec = Time.get_ticks_usec() - started
	return true


func head_skin_transform() -> Transform3D:
	var head: int = skeleton.find_bone("head")
	return skeleton.get_bone_global_pose(head) * skeleton.get_bone_global_rest(head).affine_inverse()
