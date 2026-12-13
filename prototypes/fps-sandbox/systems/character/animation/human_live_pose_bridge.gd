extends RefCounted
## Live equivalent of HumanRetarget.sample(): consume an already evaluated
## mannequin skeleton, retaining fitted joint offsets and pelvis height ratio.
## Node-level facing, roll pivots, and world transforms belong to the caller.
var _source: Skeleton3D
var _target: Skeleton3D
var _mapping: Array[int] = []
var _parents: Array[int] = []
var _names: Array[String] = []
var _source_rest: Array[Transform3D] = []
var _pelvis: int = -1
var _source_count: int = 0

func bind(source: Skeleton3D,target: Skeleton3D) -> bool:
	if not is_instance_valid(source) or not is_instance_valid(target) or source==target or target.get_bone_count()==0:
		return false
	var mapping: Array[int] = []
	var parents: Array[int] = []
	var names: Array[String] = []
	var rests: Array[Transform3D] = []
	var used: Dictionary = {}
	var pelvis: int = target.find_bone("pelvis")
	if pelvis<0:
		return false
	for i: int in target.get_bone_count():
		var name: String = target.get_bone_name(i)
		var donor: int = source.find_bone(_source_name(name))
		var parent: int = target.get_bone_parent(i)
		if donor<0 or used.has(donor) or parent>=i or parent< -1:
			return false
		var expected_parent: int = -1 if parent<0 else mapping[parent]
		if source.get_bone_parent(donor)!=expected_parent:
			return false
		var rest: Transform3D = source.get_bone_global_rest(donor)
		if not _valid_transform(rest) or not _valid_transform(target.get_bone_global_rest(i)) or not _valid_transform(target.get_bone_rest(i)):
			return false
		used[donor] = true
		mapping.append(donor)
		parents.append(parent)
		names.append(name)
		rests.append(rest)
	_source = source
	_target = target
	_mapping = mapping
	_parents = parents
	_names = names
	_source_rest = rests
	_pelvis = pelvis
	_source_count = source.get_bone_count()
	return true

## Stage all output before touching the target. Re-read target rests so a
## morphology refit does not require re-binding; donor rest edits require bind.
func apply() -> bool:
	if not is_instance_valid(_source) or not is_instance_valid(_target) or _mapping.is_empty() or _source.get_bone_count()!=_source_count or _target.get_bone_count()!=_mapping.size():
		return false
	_source.force_update_all_bone_transforms()
	var height_ratio: float = _target.get_bone_global_rest(_pelvis).origin.y/maxf(_source_rest[_pelvis].origin.y,0.01)
	if not is_finite(height_ratio) or height_ratio<=0.0:
		return false
	var target_global: Array[Transform3D] = []
	var locals: Array[Transform3D] = []
	for i: int in _mapping.size():
		var parent: int = _parents[i]
		var donor: int = _mapping[i]
		if _target.get_bone_name(i)!=_names[i] or _target.get_bone_parent(i)!=parent or _source.get_bone_name(donor)!=_source_name(_names[i]) or _source.get_bone_parent(donor)!=(-1 if parent<0 else _mapping[parent]):
			return false
		var rest: Transform3D = _target.get_bone_global_rest(i)
		var local_rest: Transform3D = _target.get_bone_rest(i)
		var donor_rest: Transform3D = _source_rest[i]
		var donor_pose: Transform3D = _source.get_bone_global_pose(donor)
		if not _valid_transform(rest) or not _valid_transform(local_rest) or not _valid_transform(donor_pose) or not _source.get_bone_global_rest(donor).is_equal_approx(donor_rest):
			return false
		var alignment := Basis(Quaternion(rest.basis.y.normalized(),donor_rest.basis.y.normalized()))
		var motion: Basis = donor_pose.basis.orthonormalized()*donor_rest.basis.orthonormalized().inverse()
		var desired: Basis = (motion*alignment*rest.basis).orthonormalized()
		if parent<0:
			desired = rest.basis
		var parent_pose: Transform3D = Transform3D.IDENTITY if parent<0 else target_global[parent]
		var origin: Vector3 = local_rest.origin
		if i==_pelvis:
			origin += parent_pose.basis.inverse()*((donor_pose.origin-donor_rest.origin)*height_ratio)
		var local := Transform3D(parent_pose.basis.inverse()*desired,origin)
		var global_pose: Transform3D = parent_pose*local
		if not _valid_transform(local) or not _valid_transform(global_pose):
			return false
		locals.append(local)
		target_global.append(global_pose)
	for i: int in locals.size():
		var local: Transform3D = locals[i]
		_target.set_bone_pose_position(i,local.origin)
		_target.set_bone_pose_rotation(i,local.basis.get_rotation_quaternion())
		_target.set_bone_pose_scale(i,Vector3.ONE)
	_target.force_update_all_bone_transforms()
	return true

static func _source_name(name: String) -> String:
	return "root" if name=="Root" else "Head" if name=="head" else name

static func _valid_transform(value: Transform3D) -> bool:
	return value.is_finite() and is_finite(value.basis.determinant()) and value.basis.determinant()>0.000001
