extends RefCounted
## Neutral accessory socket attached to one named bone of a final
## HumanPoseFrame. The neutral local transform is expressed in the bone's
## rest/bind space, so:
##   body-local socket = frame.skin_transform(bone) * neutral_local
##   world socket      = frame.body_world_transform * body-local socket
##
## No weapon, gear, socket dimensions or node references are involved. One
## instance holds one frame/bone binding; instances share no mutable state.

var _frame: RefCounted = null
var _bone: StringName = &""
var _neutral_local := Transform3D.IDENTITY
var _bound := false
var _error := ""


func bind(frame: RefCounted, bone: StringName, neutral_local: Transform3D) -> bool:
	_clear()
	if frame == null:
		_error = "missing pose frame"
		return false
	if bone == &"":
		_error = "empty bone name"
		return false
	if not frame.rest.has(bone) or not frame.pose.has(bone):
		_error = "missing bone: %s" % bone
		return false
	if not _transform_is_finite(neutral_local):
		_error = "non-finite neutral local transform"
		return false
	_frame = frame
	_bone = bone
	_neutral_local = neutral_local
	_bound = true
	return true


func is_bound() -> bool:
	return _bound


func error() -> String:
	return _error


func bone() -> StringName:
	return _bone


func neutral_local() -> Transform3D:
	return _neutral_local


func body_transform() -> Transform3D:
	if not _bound:
		return Transform3D.IDENTITY
	return _frame.skin_transform(_bone) * _neutral_local


func world_transform() -> Transform3D:
	if not _bound:
		return Transform3D.IDENTITY
	return _frame.body_world_transform * body_transform()


func body_to_world(body_local: Transform3D) -> Transform3D:
	if not _bound:
		return Transform3D.IDENTITY
	return _frame.body_world_transform * body_local


func world_to_body(world: Transform3D) -> Transform3D:
	if not _bound:
		return Transform3D.IDENTITY
	return _frame.body_world_transform.affine_inverse() * world


func _clear() -> void:
	_frame = null
	_bone = &""
	_neutral_local = Transform3D.IDENTITY
	_bound = false
	_error = ""


func _transform_is_finite(value: Transform3D) -> bool:
	return _vector_is_finite(value.origin) and _vector_is_finite(value.basis.x) \
		and _vector_is_finite(value.basis.y) and _vector_is_finite(value.basis.z)


func _vector_is_finite(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)
