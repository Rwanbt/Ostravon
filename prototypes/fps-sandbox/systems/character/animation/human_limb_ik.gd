extends RefCounted
## Deterministic analytic two-link IK for one anatomical chain
## (root joint -> middle joint -> end joint) inside a Skeleton3D.
##
## The solver rotates root and middle exactly as much as the triangle
## requires; it never translates a bone. Local pose positions are kept equal
## to their local rest offsets, and the end bone keeps its global orientation
## by compensating the middle rotation in its local rotation. Targets and the
## pole direction are expressed in skeleton space (metres, same space as
## Skeleton3D.get_bone_global_pose).
##
## Joint geometry only: no animation clip, contact window, collision or
## gameplay assumption is involved.

const MIN_LINK_LENGTH := 0.0001
const MIN_TARGET_DISTANCE := 0.0001
const PLANE_EPSILON := 0.000001
const FOLD_EPSILON := 0.000001

var last_clamped := false
var last_reached_position := Vector3.ZERO
var last_target := Vector3.ZERO

var _skeleton: Skeleton3D
var _root := -1
var _middle := -1
var _end := -1
var _link1 := 0.0
var _link2 := 0.0
var _middle_local_rest := Vector3.ZERO
var _end_local_rest := Vector3.ZERO
var _bound := false


## Resolves and validates a direct root -> middle -> end chain. Returns false
## for a null skeleton, missing/duplicated bones, a non-direct hierarchy or a
## zero-length link. A failed bind leaves no usable solver state.
func bind(skeleton: Skeleton3D, root_bone: StringName, middle_bone: StringName, end_bone: StringName) -> bool:
	_reset_state()
	if skeleton == null or not is_instance_valid(skeleton):
		return false
	_root = skeleton.find_bone(root_bone)
	_middle = skeleton.find_bone(middle_bone)
	_end = skeleton.find_bone(end_bone)
	if _root < 0 or _middle < 0 or _end < 0:
		return false
	if _root == _middle or _middle == _end or _root == _end:
		return false
	if skeleton.get_bone_parent(_middle) != _root or skeleton.get_bone_parent(_end) != _middle:
		return false
	_middle_local_rest = skeleton.get_bone_rest(_middle).origin
	_end_local_rest = skeleton.get_bone_rest(_end).origin
	if not _middle_local_rest.is_finite() or not _end_local_rest.is_finite():
		return false
	_link1 = _middle_local_rest.length()
	_link2 = _end_local_rest.length()
	if _link1 < MIN_LINK_LENGTH or _link2 < MIN_LINK_LENGTH:
		return false
	_skeleton = skeleton
	_bound = true
	return true


func is_bound() -> bool:
	return _bound


func root_bone() -> int:
	return _root


func middle_bone() -> int:
	return _middle


func end_bone() -> int:
	return _end


func link_lengths() -> Vector2:
	return Vector2(_link1, _link2)


## Solves the chain so the end joint origin reaches `target`, bending the
## middle joint toward `pole` (a direction, not a point). Unreachable targets
## are clamped on the root-to-target line; the end joint then reaches the
## nearest valid point and `last_clamped` is true. A target within
## MIN_TARGET_DISTANCE of the root uses the current limb direction and a
## minimum reach instead of producing a NaN. Returns false without touching
## the skeleton for an unbound solver, a stale rest chain or non-finite input.
func solve(target: Vector3, pole: Vector3) -> bool:
	last_clamped = false
	last_target = target
	last_reached_position = Vector3.ZERO
	if not _bound or not is_instance_valid(_skeleton):
		return false
	if not target.is_finite() or not pole.is_finite():
		return false
	if not _rest_chain_is_current():
		return false
	_enforce_rest_offsets()
	var root_pose := _skeleton.get_bone_global_pose(_root)
	var middle_pose := _skeleton.get_bone_global_pose(_middle)
	var end_pose := _skeleton.get_bone_global_pose(_end)
	var anchor := root_pose.origin
	if target.distance_to(end_pose.origin) <= MIN_TARGET_DISTANCE:
		last_reached_position = end_pose.origin
		return true
	var previous_end_basis := end_pose.basis
	var to_target := target - anchor
	var distance := to_target.length()
	var direction := Vector3.DOWN
	if distance >= MIN_TARGET_DISTANCE:
		direction = to_target / distance
	else:
		var current := end_pose.origin - anchor
		if current.length() >= MIN_TARGET_DISTANCE:
			direction = current.normalized()
		last_clamped = true
	var max_reach := _link1 + _link2
	var min_reach := absf(_link1 - _link2)
	var reach := distance
	if distance < MIN_TARGET_DISTANCE:
		reach = maxf(min_reach + FOLD_EPSILON, MIN_TARGET_DISTANCE)
	elif reach > max_reach:
		reach = max_reach
		last_clamped = true
	elif reach < min_reach + FOLD_EPSILON:
		reach = min_reach + FOLD_EPSILON
		last_clamped = true
	var target_point := anchor + direction * reach
	var root_offset := root_pose.basis * _middle_local_rest
	var axis := _bend_axis(direction, pole, middle_pose.origin - anchor)
	var cosine := clampf((_link1 * _link1 + reach * reach - _link2 * _link2) / (2.0 * _link1 * reach), -1.0, 1.0)
	var angle := acos(cosine)
	var middle_direction := direction.rotated(axis, angle)
	var middle_offset := middle_direction * _link1
	var root_alignment := Quaternion(root_offset.normalized(), middle_offset.normalized())
	var new_root_basis := Basis(root_alignment) * root_pose.basis
	var middle_local_basis := _skeleton.get_bone_pose(_middle).basis
	var middle_unrotated_basis := new_root_basis * middle_local_basis
	var knee := anchor + new_root_basis * _middle_local_rest
	var end_offset := middle_unrotated_basis * _end_local_rest
	var end_alignment := Quaternion(end_offset.normalized(), (target_point - knee).normalized())
	var new_middle_basis := Basis(end_alignment) * middle_unrotated_basis
	var root_local_basis := _parent_basis(_root).inverse() * new_root_basis
	var middle_new_local_basis := new_root_basis.inverse() * new_middle_basis
	var end_new_local_basis := new_middle_basis.inverse() * previous_end_basis
	_skeleton.set_bone_pose_rotation(_root, root_local_basis.get_rotation_quaternion())
	_skeleton.set_bone_pose_rotation(_middle, middle_new_local_basis.get_rotation_quaternion())
	_skeleton.set_bone_pose_rotation(_end, end_new_local_basis.get_rotation_quaternion())
	_skeleton.force_update_all_bone_transforms()
	last_reached_position = _skeleton.get_bone_global_pose(_end).origin
	return true


func _reset_state() -> void:
	_skeleton = null
	_root = -1
	_middle = -1
	_end = -1
	_link1 = 0.0
	_link2 = 0.0
	_middle_local_rest = Vector3.ZERO
	_end_local_rest = Vector3.ZERO
	_bound = false
	last_clamped = false
	last_reached_position = Vector3.ZERO
	last_target = Vector3.ZERO


func _rest_chain_is_current() -> bool:
	if _skeleton.get_bone_parent(_middle) != _root or _skeleton.get_bone_parent(_end) != _middle:
		return false
	if not _skeleton.get_bone_rest(_middle).origin.is_equal_approx(_middle_local_rest):
		return false
	if not _skeleton.get_bone_rest(_end).origin.is_equal_approx(_end_local_rest):
		return false
	return true


## Rest offsets are part of the anatomical contract: every solved bone keeps
## its local rest translation, only rotations may change.
func _enforce_rest_offsets() -> void:
	for bone: int in [_root, _middle, _end]:
		var rest_origin := _skeleton.get_bone_rest(bone).origin
		if _skeleton.get_bone_pose_position(bone).is_equal_approx(rest_origin):
			continue
		_skeleton.set_bone_pose_position(bone, rest_origin)
	_skeleton.force_update_all_bone_transforms()


func _parent_basis(bone: int) -> Basis:
	var parent := _skeleton.get_bone_parent(bone)
	if parent < 0:
		return Basis.IDENTITY
	return _skeleton.get_bone_global_pose(parent).basis


## Picks a deterministic bend plane. The preferred axis is
## direction x pole, so a positive rotation moves the middle joint toward the
## pole. When the pole is absent or parallel to the target direction, the
## current bend side is kept; when the limb is also straight, a stable
## perpendicular is used.
func _bend_axis(direction: Vector3, pole: Vector3, current_bend: Vector3) -> Vector3:
	var pole_length := pole.length()
	if pole_length > PLANE_EPSILON:
		var pole_axis := direction.cross(pole / pole_length)
		if pole_axis.length() > PLANE_EPSILON:
			return pole_axis.normalized()
	var bend := current_bend - direction * current_bend.dot(direction)
	if bend.length() > PLANE_EPSILON:
		return direction.cross(bend.normalized()).normalized()
	var fallback := Vector3.UP
	if absf(direction.dot(fallback)) > 0.999:
		fallback = Vector3.RIGHT
	return direction.cross(fallback).normalized()
