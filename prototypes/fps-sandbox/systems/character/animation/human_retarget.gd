extends RefCounted
## Transfer the existing mannequin library to a fitted human. Source tracks
## never overwrite target joint offsets; only orientation and pelvis motion.

const SOURCE: PackedScene = preload("res://assets/characters/quaternius/mannequin-preview.glb")
var _donor: Node3D
var _source: Skeleton3D
var _player: AnimationPlayer
var _target: Skeleton3D
var _mapping: Array[int] = []
var _source_rest: Array[Transform3D] = []
var _clip: StringName = &""
var _time: float = 0.0
var _length: float = 0.0


func bind(owner: Node, target: Skeleton3D) -> bool:
	_target = target
	_donor = SOURCE.instantiate()
	_donor.visible = false
	owner.add_child(_donor)
	_source = _donor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_player = _donor.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for i: int in _source.get_bone_count():
		_source_rest.append(_source.get_bone_global_rest(i))
	for i: int in target.get_bone_count():
		var name: String = target.get_bone_name(i)
		var source_index: int = _source.find_bone("root" if name == "Root" else "Head" if name == "head" else name)
		if source_index < 0:
			return false
		_mapping.append(source_index)
		var parent: int = target.get_bone_parent(i)
		if parent >= 0 and _source.get_bone_parent(source_index) != _mapping[parent]:
			return false
	return true


func clips() -> PackedStringArray:
	return _player.get_animation_list() if is_instance_valid(_player) else PackedStringArray()


## Whether the named donor clip is authored as a loop. The lab uses this to
## keep non-loop blend endpoints at the last pose instead of wrapping them.
func clip_loops(clip: StringName) -> bool:
	if not is_instance_valid(_player) or not _player.has_animation(clip):
		return false
	return _player.get_animation(clip).loop_mode != Animation.LOOP_NONE


func select_clip(clip: StringName) -> bool:
	if not is_instance_valid(_player) or not _player.has_animation(clip):
		return false
	_clip = clip
	_time = 0.0
	_length = _player.get_animation(clip).length
	_source.reset_bone_poses()
	_player.play(clip)
	_player.pause()
	return sample(0.0)


func sample(time: float) -> bool:
	if _clip.is_empty() or not is_finite(time):
		return false
	_time = clampf(time, 0.0, _length)
	_player.seek(_time, true)
	_source.force_update_all_bone_transforms()
	var target_global: Array[Transform3D] = []
	var pelvis: int = _target.find_bone("pelvis")
	var source_pelvis: int = _mapping[pelvis]
	var height_ratio: float = _target.get_bone_global_rest(pelvis).origin.y / maxf(_source_rest[source_pelvis].origin.y, 0.01)
	for i: int in _target.get_bone_count():
		var parent: int = _target.get_bone_parent(i)
		var rest: Transform3D = _target.get_bone_global_rest(i)
		var local_rest: Transform3D = _target.get_bone_rest(i)
		var donor_index: int = _mapping[i]
		var donor_rest: Transform3D = _source_rest[donor_index]
		var donor_pose: Transform3D = _source.get_bone_global_pose(donor_index)
		# MPFB is A-pose; the donor is T-pose. Align the anatomical bone
		# direction first, preserving target roll, then apply donor motion.
		var alignment := Basis(Quaternion(rest.basis.y.normalized(), donor_rest.basis.y.normalized()))
		var motion: Basis = donor_pose.basis.orthonormalized() * donor_rest.basis.orthonormalized().inverse()
		var desired: Basis = (motion * alignment * rest.basis).orthonormalized()
		if parent < 0:
			desired = rest.basis
		var parent_pose: Transform3D = Transform3D.IDENTITY if parent < 0 else target_global[parent]
		var origin: Vector3 = local_rest.origin
		if i == pelvis:
			var offset: Vector3 = (donor_pose.origin - donor_rest.origin) * height_ratio
			origin += parent_pose.basis.inverse() * offset
		var local := Transform3D(parent_pose.basis.inverse() * desired, origin)
		_target.set_bone_pose_position(i, local.origin)
		_target.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())
		_target.set_bone_pose_scale(i, Vector3.ONE)
		target_global.append(parent_pose * local)
	_target.force_update_all_bone_transforms()
	return true


func advance(delta: float) -> bool:
	if _length <= 0.0 or _clip.is_empty():
		return false
	return sample(fposmod(_time + delta, _length))


func rest() -> void:
	_clip = &""
	if is_instance_valid(_target):
		_target.reset_bone_poses()
		_target.force_update_all_bone_transforms()


func resample() -> void:
	if not _clip.is_empty():
		sample(_time)


func time_seconds() -> float:
	return _time


func duration_seconds() -> float:
	return _length


func selected_clip() -> StringName:
	return _clip
