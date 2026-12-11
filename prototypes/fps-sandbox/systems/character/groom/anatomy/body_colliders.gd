extends RefCounted
## G3 CPU reference envelope. All coordinates are unskinned/posed body-local
## metres. Refit after anatomy changes, then pose without reading the mesh.
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const ROOT_ALLOWANCE_COUNT: int = 2
const SURFACE_PADDING: float = 0.001

# HM08 canonical medial landmarks, not a second skin mesh. Overlapping regions
# avoid the excessive clearance of a single enclosing head sphere.
const TEMPLATES: Array[Dictionary] = [
	{"region": &"crown", "a": Vector3(0,1.596,0.035), "b": Vector3(0,1.596,0.035), "radius": 0.065, "bone_a": &"head", "bone_b": &"head"},
	{"region": &"occiput", "a": Vector3(0,1.545,0.014), "b": Vector3(0,1.575,0.014), "radius": 0.061, "bone_a": &"head", "bone_b": &"head"},
	{"region": &"forehead", "a": Vector3(0,1.555,0.075), "b": Vector3(0,1.585,0.075), "radius": 0.064, "bone_a": &"head", "bone_b": &"head"},
	{"region": &"jaw", "a": Vector3(0,1.476,0.075), "b": Vector3(0,1.494,0.09), "radius": 0.052, "bone_a": &"head", "bone_b": &"head"},
	{"region": &"cheeks", "a": Vector3(0,1.51,0.086), "b": Vector3(0,1.535,0.086), "radius": 0.061, "bone_a": &"head", "bone_b": &"head"},
	{"region": &"nose", "a": Vector3(0,1.507,0.131), "b": Vector3(0,1.54,0.12), "radius": 0.027, "bone_a": &"head", "bone_b": &"head"},
	{"region": &"neck", "a": Vector3(0,1.423,0.025), "b": Vector3(0,1.478,0.028), "radius": 0.045, "bone_a": &"neck_01", "bone_b": &"head"},
	{"region": &"ear_l", "a": Vector3(0.071,1.515,0.037), "b": Vector3(0.074,1.545,0.043), "radius": 0.019, "bone_a": &"head", "bone_b": &"head"},
	{"region": &"ear_r", "a": Vector3(-0.071,1.515,0.037), "b": Vector3(-0.074,1.545,0.043), "radius": 0.019, "bone_a": &"head", "bone_b": &"head"},
	{"region": &"trapezius_l", "a": Vector3(0.05,1.374,0.012), "b": Vector3(0.135,1.35,0.012), "radius": 0.055, "bone_a": &"neck_01", "bone_b": &"clavicle_l"},
	{"region": &"trapezius_r", "a": Vector3(-0.05,1.374,0.012), "b": Vector3(-0.135,1.35,0.012), "radius": 0.055, "bone_a": &"neck_01", "bone_b": &"clavicle_r"},
	{"region": &"shoulder_l", "a": Vector3(0.06,1.32,0.014), "b": Vector3(0.195,1.32,0.014), "radius": 0.085, "bone_a": &"clavicle_l", "bone_b": &"upperarm_l"},
	{"region": &"shoulder_r", "a": Vector3(-0.06,1.32,0.014), "b": Vector3(-0.195,1.32,0.014), "radius": 0.085, "bone_a": &"clavicle_r", "bone_b": &"upperarm_r"},
]

var _fitted: Array[Dictionary] = []
var _rest: Dictionary[StringName, Transform3D] = {}


## Includes upper torso only as far as the shoulder. Region membership must be
## evaluated on canonical vertices so extreme morphs cannot move a vertex out.
static func covers_canonical(point: Vector3) -> bool:
	return (point.y >= 1.4 and absf(point.x) < 0.10) or (point.y >= 1.30 and point.y < 1.4 and absf(point.x) < 0.235)


func fit(body: MeshInstance3D, frame: PoseFrame) -> bool:
	_fitted.clear()
	_rest.clear()
	if not is_instance_valid(body) or frame == null:
		return false
	var mesh: ArrayMesh = body.mesh as ArrayMesh
	if mesh == null or mesh.get_surface_count() != 1:
		return false
	for template: Dictionary in TEMPLATES:
		for bone: StringName in [template.bone_a, template.bone_b]:
			if not _valid_bone(frame, bone):
				return false
	var canonical: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var regions: Array[PackedInt32Array] = _partition(canonical)
	var fitted_vertices: PackedVector3Array = _morph_vertices(body, canonical, regions)
	if fitted_vertices.is_empty():
		return false
	var candidate: Array[Dictionary] = []
	for index: int in TEMPLATES.size():
		var collider: Dictionary = _fit_region(TEMPLATES[index], regions[index], canonical, fitted_vertices)
		if collider.is_empty():
			return false
		candidate.append(collider)
	_fitted = candidate
	for template: Dictionary in TEMPLATES:
		_rest[template.bone_a] = frame.rest[template.bone_a]
		_rest[template.bone_b] = frame.rest[template.bone_b]
	return true


## No mesh access here. Empty result signals invalid/stale anatomical fit.
func posed(frame: PoseFrame) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if frame == null or _fitted.is_empty():
		return result
	var transforms: Dictionary[StringName, Transform3D] = {}
	for bone: StringName in _rest:
		if not _valid_bone(frame, bone) or not frame.rest[bone].is_equal_approx(_rest[bone]):
			return []
		transforms[bone] = frame.skin_transform(bone)
	for collider: Dictionary in _fitted:
		var transform_a: Transform3D = transforms[collider.bone_a]
		var transform_b: Transform3D = transforms[collider.bone_b]
		var scale_a: float = _maximum_scale(transform_a.basis)
		var scale_b: float = _maximum_scale(transform_b.basis)
		result.append({"region": collider.region, "a": transform_a * collider.a, "b": transform_b * collider.b, "radius": collider.radius * maxf(scale_a, scale_b)})
	return result


static func _valid_bone(frame: PoseFrame, bone: StringName) -> bool:
	return frame.rest.has(bone) and frame.pose.has(bone) and frame.rest[bone].is_finite() and frame.pose[bone].is_finite() and absf(frame.rest[bone].basis.determinant()) > 0.000001 and absf(frame.pose[bone].basis.determinant()) > 0.000001


static func _maximum_scale(basis: Basis) -> float:
	var scale: Vector3 = basis.get_scale().abs()
	return maxf(scale.x, maxf(scale.y, scale.z))


static func _partition(canonical: PackedVector3Array) -> Array[PackedInt32Array]:
	var regions: Array[PackedInt32Array] = []
	for template: Dictionary in TEMPLATES:
		regions.append(PackedInt32Array())
	for index: int in canonical.size():
		var point: Vector3 = canonical[index]
		if not covers_canonical(point):
			continue
		var closest: int = 0
		var best: float = INF
		for region: int in TEMPLATES.size():
			var template: Dictionary = TEMPLATES[region]
			var distance: float = _axis_distance(point, template.a, template.b) - template.radius
			if distance < best:
				best = distance
				closest = region
		regions[closest].append(index)
	return regions


static func _morph_vertices(body: MeshInstance3D, canonical: PackedVector3Array, regions: Array[PackedInt32Array]) -> PackedVector3Array:
	var fitted: PackedVector3Array = canonical.duplicate()
	var active: Array[int] = []
	for shape: int in body.mesh.get_blend_shape_count():
		var weight: float = body.get_blend_shape_value(shape)
		if not is_finite(weight):
			return PackedVector3Array()
		if not is_zero_approx(weight):
			active.append(shape)
	if active.is_empty():
		return fitted
	var mesh: ArrayMesh = body.mesh as ArrayMesh
	var blend_arrays: Array = mesh.surface_get_blend_shape_arrays(0)
	for shape: int in active:
		var target: PackedVector3Array = blend_arrays[shape][Mesh.ARRAY_VERTEX]
		if target.size() != canonical.size():
			return PackedVector3Array()
		var weight: float = body.get_blend_shape_value(shape)
		for region: PackedInt32Array in regions:
			for index: int in region:
				var delta: Vector3 = target[index]
				if mesh.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
					delta -= canonical[index]
				fitted[index] += delta * weight
	return fitted


static func _fit_region(template: Dictionary, indices: PackedInt32Array, canonical: PackedVector3Array, fitted: PackedVector3Array) -> Dictionary:
	if indices.size() < 3:
		return {}
	var canonical_min := Vector3.INF
	var canonical_max := -Vector3.INF
	var fitted_min := Vector3.INF
	var fitted_max := -Vector3.INF
	for index: int in indices:
		if not fitted[index].is_finite():
			return {}
		canonical_min = canonical_min.min(canonical[index])
		canonical_max = canonical_max.max(canonical[index])
		fitted_min = fitted_min.min(fitted[index])
		fitted_max = fitted_max.max(fitted[index])
	var extent: Vector3 = canonical_max - canonical_min
	if minf(extent.x, minf(extent.y, extent.z)) < 0.00001:
		return {}
	var scale: Vector3 = (fitted_max - fitted_min) / extent
	var canonical_center: Vector3 = (canonical_min + canonical_max) * 0.5
	var fitted_center: Vector3 = (fitted_min + fitted_max) * 0.5
	var a: Vector3 = fitted_center + (template.a - canonical_center) * scale
	var b: Vector3 = fitted_center + (template.b - canonical_center) * scale
	var radius: float = 0.0
	for index: int in indices:
		radius = maxf(radius, _axis_distance(fitted[index], a, b))
	if not a.is_finite() or not b.is_finite() or not is_finite(radius) or radius <= 0.0:
		return {}
	return {"region": template.region, "a": a, "b": b, "radius": radius + SURFACE_PADDING, "bone_a": template.bone_a, "bone_b": template.bone_b}


static func _axis_distance(point: Vector3, a: Vector3, b: Vector3) -> float:
	var axis: Vector3 = b - a
	var length_squared: float = axis.length_squared()
	if length_squared < 0.000000000001:
		return point.distance_to(a)
	return point.distance_to(a + axis * clampf((point - a).dot(axis) / length_squared, 0.0, 1.0))


## Positive penetration, zero outside. Root exemption is a solver policy:
## the two kinematic points are immutable, and segments touching them are
## reported separately from fully dynamic segments.
static func point_penetration(point: Vector3, colliders: Array[Dictionary]) -> float:
	var penetration: float = 0.0
	for collider: Dictionary in colliders:
		penetration = maxf(penetration, collider.radius - _axis_distance(point, collider.a, collider.b))
	return penetration


## Exact segment/capsule overlap, including crossings with both endpoints clear.
static func segment_penetration(a: Vector3, b: Vector3, colliders: Array[Dictionary]) -> float:
	var penetration: float = 0.0
	for collider: Dictionary in colliders:
		var distance: float
		if a.distance_squared_to(b) < 0.000000000001:
			distance = _axis_distance(a, collider.a, collider.b)
		elif collider.a.distance_squared_to(collider.b) < 0.000000000001:
			distance = _axis_distance(collider.a, a, b)
		else:
			var closest: PackedVector3Array = Geometry3D.get_closest_points_between_segments(a, b, collider.a, collider.b)
			distance = closest[0].distance_to(closest[1])
		penetration = maxf(penetration, collider.radius - distance)
	return penetration
