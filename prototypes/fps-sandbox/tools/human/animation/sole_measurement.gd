extends RefCounted
## Cohesive skinned-sole measurement helper for the human contact probe.
## Owns only the mesh/sole sampling math: blend-shape mix, rest sole metrics,
## skinning transforms, lowest-sole contact patch and joint-world conversion.
## No nodes are created, no runtime data is written and no project state changes.

const FOOT_SIDES: Array[String] = ["left", "right"]
const SIDE_ANKLE := {"left": "foot_l", "right": "foot_r"}
const SIDE_BALL := {"left": "ball_l", "right": "ball_r"}
const CONTACT_EPSILON_M := 0.005
const SOLE_REGION_M := 0.015

var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _skin: Skin
var _to_body := Transform3D.IDENTITY
var _bind_bones := PackedInt32Array()
var _vertex_binds: Array[PackedInt32Array] = []
var _vertex_weights: Array[PackedFloat32Array] = []
var _sole_indices := {}
var _mixed := PackedVector3Array()


func bind(skeleton: Skeleton3D, body: MeshInstance3D, skin: Skin, to_body: Transform3D,
		bind_bones: PackedInt32Array, vertex_binds: Array[PackedInt32Array],
		vertex_weights: Array[PackedFloat32Array], sole_indices: Dictionary) -> bool:
	if skeleton == null or body == null or skin == null:
		return false
	_skeleton = skeleton
	_body = body
	_skin = skin
	_to_body = to_body
	_bind_bones = bind_bones
	_vertex_binds = vertex_binds
	_vertex_weights = vertex_weights
	_sole_indices = sole_indices
	refresh_mixed()
	return true


func refresh_mixed() -> void:
	_mixed = build_mixed_vertices()


func build_mixed_vertices() -> PackedVector3Array:
	var arrays: Array = _body.mesh.surface_get_arrays(0)
	var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var mixed: PackedVector3Array = base.duplicate()
	var shapes: Array = _body.mesh.surface_get_blend_shape_arrays(0)
	var normalized: bool = _body.mesh.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for shape_index: int in _body.mesh.get_blend_shape_count():
		var weight: float = _body.get_blend_shape_value(shape_index)
		if is_zero_approx(weight):
			continue
		var vertices: PackedVector3Array = shapes[shape_index][Mesh.ARRAY_VERTEX]
		for vertex: int in base.size():
			var delta: Vector3 = vertices[vertex]
			if normalized:
				delta -= base[vertex]
			mixed[vertex] += delta * weight
	return mixed


func measure_rest() -> Dictionary:
	var rest := {
		"body_world_y_m": _body.global_transform.origin.y,
		"blend_shape_mode": "normalized" if _body.mesh.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_NORMALIZED else "relative",
		"sole_vertex_counts": {},
		"sides": {},
		"ground_error_m": 0.0,
	}
	var ground_error := 0.0
	for side: String in FOOT_SIDES:
		var indices: PackedInt32Array = _sole_indices[side]
		if indices.is_empty():
			return {}
		var lowest_local := INF
		var lowest_vertex := -1
		for vertex: int in indices:
			if _mixed[vertex].y < lowest_local:
				lowest_local = _mixed[vertex].y
				lowest_vertex = vertex
		var lowest_world := _body.global_transform * _mixed[lowest_vertex]
		var ankle := joint_world(SIDE_ANKLE[side])
		var ball := joint_world(SIDE_BALL[side])
		var sides: Dictionary = rest["sides"]
		sides[side] = {
			"sole_vertex_count": indices.size(),
			"sole_lowest_vertex": lowest_vertex,
			"sole_lowest_y_m": lowest_world.y,
			"ankle_y_m": ankle.y,
			"ball_y_m": ball.y,
			"ankle_to_sole_m": lowest_world.y - ankle.y,
			"ball_to_sole_m": lowest_world.y - ball.y,
		}
		var counts: Dictionary = rest["sole_vertex_counts"]
		counts[side] = indices.size()
		ground_error = maxf(ground_error, absf(lowest_world.y))
	rest["ground_error_m"] = ground_error
	return rest


func skinning_transforms() -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	transforms.resize(_skin.get_bind_count())
	for bind_index: int in _skin.get_bind_count():
		transforms[bind_index] = _to_body * _skeleton.get_bone_global_pose(_bind_bones[bind_index]) * _skin.get_bind_pose(bind_index)
	return transforms


func measure_side(side: String, transforms: Array[Transform3D], rest_side: Dictionary) -> Dictionary:
	var indices: PackedInt32Array = _sole_indices[side]
	var count := indices.size()
	var positions := PackedVector3Array()
	positions.resize(count)
	var min_y := INF
	for index: int in count:
		var vertex := indices[index]
		var local := _mixed[vertex]
		var skinned := Vector3.ZERO
		var influence_binds: PackedInt32Array = _vertex_binds[vertex]
		var influence_weights: PackedFloat32Array = _vertex_weights[vertex]
		for influence: int in influence_binds.size():
			skinned += (transforms[influence_binds[influence]] * local) * influence_weights[influence]
		var world := _body.global_transform * skinned
		positions[index] = world
		min_y = minf(min_y, world.y)
	var centroid := Vector2.ZERO
	var region_count := 0
	for index: int in count:
		if positions[index].y > min_y + SOLE_REGION_M:
			continue
		centroid.x += positions[index].x
		centroid.y += positions[index].z
		region_count += 1
	if region_count > 0:
		centroid = centroid / float(region_count)
	var ankle := joint_world(SIDE_ANKLE[side])
	var ball := joint_world(SIDE_BALL[side])
	var proxy_y: float = ankle.y + float(rest_side["ankle_to_sole_m"])
	var sole_contact := min_y <= CONTACT_EPSILON_M
	var proxy_contact := proxy_y <= CONTACT_EPSILON_M
	return {
		"sole_y_m": min_y,
		"sole_contact": sole_contact,
		"sole_contact_centroid_xz": [centroid.x, centroid.y],
		"ankle_y_m": ankle.y,
		"ball_y_m": ball.y,
		"joint_proxy_y_m": proxy_y,
		"joint_proxy_contact": proxy_contact,
		"sole_minus_joint_proxy_m": min_y - proxy_y,
	}


func joint_world(bone_name: String) -> Vector3:
	var bone := _skeleton.find_bone(bone_name)
	if bone < 0:
		return Vector3.ZERO
	return _body.global_transform * (_to_body * _skeleton.get_bone_global_pose(bone).origin)
