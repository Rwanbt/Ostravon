extends RefCounted
## Experimental visibility-only LOD controller. The caller owns both prebuilt
## nodes, verifies the atlas/source identity, and updates their rigid transforms.
## Bounds are in full-renderer local space, including any motion margin.
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
const FULL: int = 0
const IMPOSTOR: int = 1
const ENTER_PX: float = 65.0
const EXIT_PX: float = 90.0

var _full: Node3D
var _playback: Node3D
var _bounds: AABB
var _level: int = FULL
var _px: float = INF
var _switches: int = 0
var _reason: String = "unconfigured"

static func choose_level(px: float, previous: int = FULL) -> int:
	if not is_finite(px) or px<=0.0:
		return FULL
	if previous==IMPOSTOR:
		return FULL if px>=EXIT_PX else IMPOSTOR
	return IMPOSTOR if px<=ENTER_PX else FULL

func configure(full: Node3D, playback: Node3D, bounds: AABB) -> bool:
	reset()
	_full = null
	_playback = null
	_bounds = AABB()
	if not is_instance_valid(full) or not is_instance_valid(playback) or full==playback or full.is_ancestor_of(playback) or playback.is_ancestor_of(full):
		_reason = "invalid_nodes"
		return false
	_full = full
	_playback = playback
	_show_full()
	if not _valid_bounds(bounds) or not playback.has_method("update_view"):
		_reason = "invalid_bounds_or_playback"
		return false
	_bounds = bounds
	_switches = 0
	_reason = "ready"
	return true

func update(camera: Camera3D) -> int:
	_px = INF
	if not _valid_bounds(_bounds) or not is_instance_valid(_full) or not is_instance_valid(_playback) or not _full.is_inside_tree() or not _playback.is_inside_tree() or not _playback.has_method("update_view"):
		return _fallback("invalid_nodes_or_bounds")
	if not is_instance_valid(camera) or not camera.is_inside_tree() or camera.get_viewport()!=_full.get_viewport() or camera.get_viewport()!=_playback.get_viewport():
		return _fallback("invalid_camera")
	var full_transform: Transform3D = _full.global_transform
	var playback_transform: Transform3D = _playback.global_transform
	if not full_transform.is_finite() or not playback_transform.is_finite() or absf(full_transform.basis.determinant())<0.000001 or not full_transform.is_equal_approx(playback_transform):
		return _fallback("transform_mismatch")
	_px = Lod.projected_diameter_px(_bounds,full_transform,camera)
	var wanted: int = choose_level(_px,_level)
	if wanted==FULL:
		return _fallback("projected_size")
	# Respect ancestors' visibility: do not hide the full renderer if the
	# impostor cannot actually appear. An orthographic ray has constant direction.
	var parent: Node = _playback.get_parent()
	if parent is Node3D and not parent.is_visible_in_tree():
		return _fallback("hidden_playback_parent")
	var inverse: Transform3D = playback_transform.affine_inverse()
	var direction: Vector3
	if camera.projection==Camera3D.PROJECTION_ORTHOGONAL:
		direction = inverse.basis*camera.get_camera_transform().basis.z
	else:
		direction = inverse*camera.get_camera_transform().origin-_bounds.get_center()
	if not direction.is_finite() or direction.length_squared()<0.000001:
		return _fallback("invalid_direction")
	if _playback.has_method("supports_view") and not _playback.call("supports_view",direction):
		return _fallback("unsupported_view")
	var view: Variant = _playback.call("update_view",direction)
	if not view is int or view<0:
		return _fallback("view_failed")
	_playback.show()
	if not _playback.is_visible_in_tree():
		return _fallback("playback_not_visible")
	_full.hide()
	_set_level(IMPOSTOR)
	_reason = "impostor"
	return _level

func reset() -> void:
	_show_full()
	_level = FULL
	_px = INF
	_reason = "reset"

func metrics() -> Dictionary:
	return {"level":_level,"projected_diameter_px":_px,"switches":_switches,
		"reason":_reason,"enter_px":ENTER_PX,"exit_px":EXIT_PX}

func _fallback(reason: String) -> int:
	_show_full()
	_set_level(FULL)
	_reason = reason
	return _level

func _show_full() -> void:
	if is_instance_valid(_full):
		_full.show()
	if is_instance_valid(_playback):
		_playback.hide()

func _set_level(value: int) -> void:
	if value!=_level:
		_switches += 1
	_level = value

static func _valid_bounds(bounds: AABB) -> bool:
	return bounds.position.is_finite() and bounds.size.is_finite() and bounds.size.x>=0.0 and bounds.size.y>=0.0 and bounds.size.z>=0.0 and bounds.size.length_squared()>0.0
