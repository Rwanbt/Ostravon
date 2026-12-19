extends "res://labs/construction_lab/construction_world_p016.gd"

## P0.1.6.1 roof world adapter. Keeps P0.1.6 convex query path and extends the
## bounded roof joint rules to valleys, hip roofs, ridge hubs/ends, monopitch
## pieces and lateral rake trims.

const ROOF_ROLES_V3: Array[String] = ["roof_slope", "roof_overhang", "roof_ridge",
	"roof_gable", "roof_rafter", "roof_ridge_beam", "roof_valley", "roof_hip",
	"roof_hip_ridge", "roof_mono_gable", "roof_gable_half", "roof_ridge_tee",
	"roof_ridge_corner", "roof_ridge_end", "roof_edge", "roof_ridge"]
const TRIM_ROLES: Array[String] = ["roof_valley", "roof_hip_ridge", "roof_ridge_tee",
	"roof_ridge_corner", "roof_ridge_end", "roof_edge", "roof_ridge"]
const STRUCTURAL_ROLES: Array[String] = ["wall", "half_wall", "door_frame",
	"window_wall", "post", "beam", "roof_riser", "foundation", "floor"]
const TRIM_JOINT_MAX_VOLUME: float = 0.50
const ROOF_JOINT_MAX_VOLUME_V3: float = 0.12
const ROOF_JOINT_BAND_V3: float = 0.32
const GABLE_SLOPE_JOINT_BAND_V3: float = 0.16
const GABLE_SLOPE_JOINT_MAX_VOLUME_V3: float = 0.60


func _joint_overlap_allowed(candidate_role: String, existing_role: String,
		candidate_profile: Dictionary, candidate_transform: Transform3D,
		existing_profile: Dictionary, existing_transform: Transform3D) -> bool:
	if not ROOF_ROLES_V3.has(candidate_role) and not ROOF_ROLES_V3.has(existing_role):
		return super._joint_overlap_allowed(candidate_role, existing_role,
			candidate_profile, candidate_transform, existing_profile, existing_transform)
	var extents := _aabb_overlap_extents(candidate_profile, candidate_transform,
		existing_profile, existing_transform)
	var volume := extents.x * extents.y * extents.z
	if TRIM_ROLES.has(candidate_role) or TRIM_ROLES.has(existing_role):
		# Ridge hubs/ends, ridge caps, valleys, hip ridges and rakes dress
		# parent roof pieces and may overlap their ends; trim-vs-roof overlap is
		# allowed because trim pieces are non-structural covers anchored on a seam.
		if volume <= TRIM_JOINT_MAX_VOLUME:
			return true
		if ROOF_ROLES_V3.has(candidate_role) and ROOF_ROLES_V3.has(existing_role):
			return true
	if candidate_role == "roof_slope" and existing_role == "roof_slope":
		if _shared_eave_or_cross_gable(candidate_profile, candidate_transform,
				existing_profile, existing_transform):
			return true
	var min_horizontal := minf(extents.x, extents.z)
	var gable_slope := (candidate_role == "roof_gable" and existing_role == "roof_slope") \
		or (existing_role == "roof_gable" and candidate_role == "roof_slope")
	if gable_slope:
		return min_horizontal <= GABLE_SLOPE_JOINT_BAND_V3 \
			and volume <= GABLE_SLOPE_JOINT_MAX_VOLUME_V3
	var candidate_is_roof := ROOF_ROLES_V3.has(candidate_role)
	var existing_is_roof := ROOF_ROLES_V3.has(existing_role)
	if candidate_is_roof != existing_is_roof:
		var structural_role := existing_role if candidate_is_roof else candidate_role
		if not STRUCTURAL_ROLES.has(structural_role):
			return false
		if min_horizontal > ROOF_JOINT_BAND_V3:
			return false
		if volume <= ROOF_JOINT_MAX_VOLUME_V3:
			return true
		# AABB volume over-estimates sloped roof joints. Allow the high-side
		# contact when the structural top reaches the roof envelope near its
		# support datum, while refusing walls piercing through the roof.
		var roof_profile := candidate_profile if candidate_is_roof else existing_profile
		var roof_transform := candidate_transform if candidate_is_roof else existing_transform
		var struct_profile := existing_profile if candidate_is_roof else candidate_profile
		var struct_transform := existing_transform if candidate_is_roof else candidate_transform
		var roof_top := roof_transform.origin.y + ConstructionPieceFactory.profile_size(roof_profile).y
		var struct_top := struct_transform.origin.y + ConstructionPieceFactory.profile_size(struct_profile).y
		var at_support_datum := absf(roof_transform.origin.y - struct_top) <= 0.08
		var at_high_side := absf(roof_top - struct_top) <= 0.20
		return at_support_datum or at_high_side
	return min_horizontal <= ROOF_JOINT_BAND_V3 and volume <= ROOF_JOINT_MAX_VOLUME_V3


func _shared_eave_or_cross_gable(first_profile: Dictionary, first_transform: Transform3D,
		second_profile: Dictionary, second_transform: Transform3D) -> bool:
	var first_roof: Dictionary = first_profile.get("roof", {})
	var second_roof: Dictionary = second_profile.get("roof", {})
	if not is_equal_approx(float(first_roof.get("pitch_degrees", 0.0)),
			float(second_roof.get("pitch_degrees", 0.0))):
		return false
	# Shared eave line (two run1 roofs meeting back-to-back on a T footprint).
	var first_eave := _eave_support_world(first_profile, first_transform)
	var second_eave := _eave_support_world(second_profile, second_transform)
	if first_eave.distance_to(second_eave) <= 0.06:
		return true
	# Crossing gable volumes: same pitch, perpendicular ridge directions.
	var first_ridge := Vector3(first_transform.basis.x.x, 0.0, first_transform.basis.x.z).normalized()
	var second_ridge := Vector3(second_transform.basis.x.x, 0.0, second_transform.basis.x.z).normalized()
	return absf(first_ridge.dot(second_ridge)) <= 0.12


func _eave_support_world(profile: Dictionary, transform_value: Transform3D) -> Vector3:
	for raw_anchor: Variant in profile.get("anchors", []):
		if raw_anchor is Dictionary and str((raw_anchor as Dictionary).get("id", "")) == "wall_support":
			var raw_pos: Array = (raw_anchor as Dictionary).get("position", [0, 0, 0])
			return transform_value * Vector3(float(raw_pos[0]), float(raw_pos[1]), float(raw_pos[2]))
	return transform_value.origin
