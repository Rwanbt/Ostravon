extends RefCounted
## Pure transform calibration for virtual props. Every socket and asset pose
## is expressed in the SAME body or world coordinate space. Anchors are
## authored asset-local rigid transforms; the primary fixes all six DOFs.
## The secondary is a target for a future solver, not a simultaneous fit.
const RIGID_TOLERANCE: float = 0.0001
const POSITION_TOLERANCE_M: float = 0.0001
const ANGLE_TOLERANCE_RAD: float = 0.001

static func fit(primary_socket: Variant, primary_anchor: Variant, secondary_anchor: Variant = null, secondary_socket: Variant = null) -> Dictionary:
	if not is_rigid(primary_socket) or not is_rigid(primary_anchor):
		return {}
	if secondary_anchor==null and secondary_socket!=null:
		return {}
	if secondary_anchor!=null and not is_rigid(secondary_anchor):
		return {}
	if secondary_socket!=null and not is_rigid(secondary_socket):
		return {}
	var asset: Transform3D = primary_socket*primary_anchor.affine_inverse()
	var fitted_primary: Transform3D = asset*primary_anchor
	if not is_rigid(asset) or not is_rigid(fitted_primary):
		return {}
	var result: Dictionary = {"asset_transform":asset,"primary_target":fitted_primary,
		"primary_position_error_m":fitted_primary.origin.distance_to(primary_socket.origin),
		"primary_angle_error_rad":_angle(fitted_primary,primary_socket),
		"has_secondary":secondary_anchor!=null,"secondary_compared":secondary_socket!=null}
	if secondary_anchor!=null:
		var target: Transform3D = asset*secondary_anchor
		if not is_rigid(target):
			return {}
		result.secondary_target = target
		if secondary_socket!=null:
			result.secondary_position_error_m = target.origin.distance_to(secondary_socket.origin)
			result.secondary_angle_error_rad = _angle(target,secondary_socket)
			result.secondary_matches = result.secondary_position_error_m<=POSITION_TOLERANCE_M and result.secondary_angle_error_rad<=ANGLE_TOLERANCE_RAD
	return result

## Recover an authored bone-local socket offset from a known placement.
## No assumption about joint axes, mesh geometry, or missing markers.
static func derive_socket_offset(bone_pose: Variant, asset_transform: Variant, anchor: Variant) -> Variant:
	if not is_rigid(bone_pose) or not is_rigid(asset_transform) or not is_rigid(anchor):
		return null
	var offset: Transform3D = bone_pose.affine_inverse()*asset_transform*anchor
	return offset if is_rigid(offset) else null

## Read an actual authored descendant marker (including nested transforms).
## Only scene nodes supplied by the caller; never loads assets or owns nodes.
static func anchor_from_marker(asset: Node3D, marker: Marker3D) -> Variant:
	if not is_instance_valid(asset) or not is_instance_valid(marker) or not asset.is_inside_tree() or not marker.is_inside_tree() or not asset.is_ancestor_of(marker):
		return null
	if not is_rigid(asset.global_transform) or not is_rigid(marker.global_transform):
		return null
	var anchor: Transform3D = asset.global_transform.affine_inverse()*marker.global_transform
	return anchor if is_rigid(anchor) else null

static func is_rigid(value: Variant) -> bool:
	if not value is Transform3D or not value.is_finite():
		return false
	var b: Basis = value.basis
	return absf(b.determinant()-1.0)<=RIGID_TOLERANCE and absf(b.x.length_squared()-1.0)<=RIGID_TOLERANCE and absf(b.y.length_squared()-1.0)<=RIGID_TOLERANCE and absf(b.z.length_squared()-1.0)<=RIGID_TOLERANCE and absf(b.x.dot(b.y))<=RIGID_TOLERANCE and absf(b.x.dot(b.z))<=RIGID_TOLERANCE and absf(b.y.dot(b.z))<=RIGID_TOLERANCE

static func _angle(a: Transform3D,b: Transform3D) -> float:
	var relative: Quaternion = (a.basis.orthonormalized().transposed()*b.basis.orthonormalized()).get_rotation_quaternion().normalized()
	# atan2 remains accurate for small residuals; shortest arc.
	return 2.0*atan2(Vector3(relative.x,relative.y,relative.z).length(),absf(relative.w))
