extends RefCounted
## Fast, conservative per-joint envelope for a fixed V8 morphology.
##
## The caller adds morph-aware bind-space vertices per influencing joint. The
## runtime update transforms each joint's bind-space AABB by its current
## skinning matrix and unions the results. This file never samples vertices,
## touches the scene tree, or installs production bounds.

var _joint_boxes: Dictionary = {}
var _bind_indices: Dictionary = {}


func clear() -> void:
	_joint_boxes.clear()
	_bind_indices.clear()


## Builds the envelope owner from the current morphology of every surface.
## The caller must rebuild after a morphology change; this is not a per-frame
## operation.
func fit_mesh(mesh: MeshInstance3D) -> Dictionary:
	clear()
	var surface_count := mesh.mesh.get_surface_count()
	var vertex_count := 0
	for surface_index: int in surface_count:
		var arrays: Array = mesh.mesh.surface_get_arrays(surface_index)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var shape_arrays: Array = mesh.mesh.surface_get_blend_shape_arrays(surface_index)
		var active_shapes: Array = []
		for shape_index: int in mini(mesh.mesh.get_blend_shape_count(), shape_arrays.size()):
			var value := mesh.get_blend_shape_value(shape_index)
			if absf(value) <= 0.000001:
				continue
			var shape: Array = shape_arrays[shape_index]
			if shape.is_empty() or shape[Mesh.ARRAY_VERTEX] == null:
				continue
			active_shapes.append({"value": value, "vertices": shape[Mesh.ARRAY_VERTEX]})
		var stride := joints.size() / maxi(positions.size(), 1)
		for index: int in positions.size():
			var vertex := positions[index]
			for shape: Dictionary in active_shapes:
				var shape_vertices: PackedVector3Array = shape["vertices"]
				if index < shape_vertices.size():
					vertex += float(shape["value"]) * (shape_vertices[index] - positions[index])
			for slot: int in stride:
				var weight := weights[index * stride + slot]
				if weight <= 0.0:
					continue
				var bind_index := joints[index * stride + slot]
				var bone_name := mesh.skin.get_bind_name(bind_index)
				if bone_name.is_empty():
					continue
				add_vertex(bone_name, vertex)
		vertex_count += positions.size()
	return {"surfaces": surface_count, "vertices": vertex_count, "joints": joint_count()}



func add_vertex(bone_name: String, vertex: Vector3) -> void:
	if bone_name.is_empty():
		return
	if not _joint_boxes.has(bone_name):
		_joint_boxes[bone_name] = AABB(vertex, Vector3.ZERO)
		return
	var box: AABB = _joint_boxes[bone_name]
	var minimum := box.position.min(vertex)
	var maximum := (box.position + box.size).max(vertex)
	_joint_boxes[bone_name] = AABB(minimum, maximum - minimum)


func joint_count() -> int:
	return _joint_boxes.size()


func corner_count() -> int:
	return _joint_boxes.size() * 8


## Returns the conservative union AABB in the same local frame as the caller's
## morph vertices. Each joint box is transformed by bone_global_pose * bind_pose.
func build_union(skin: Skin, skeleton: Skeleton3D) -> AABB:
	if skin == null or skeleton == null or _joint_boxes.is_empty():
		return AABB()
	_cache_bind_indices(skin)
	var union := AABB()
	for bone_name: String in _joint_boxes:
		var bind_index := int(_bind_indices.get(bone_name, -1))
		var bone_index := skeleton.find_bone(bone_name)
		if bind_index < 0 or bone_index < 0:
			continue
		var transform := skeleton.get_bone_global_pose(bone_index) * skin.get_bind_pose(bind_index)
		var transformed := _transform_aabb(transform, _joint_boxes[bone_name])
		if union.size == Vector3.ZERO:
			union = transformed
		else:
			var minimum := union.position.min(transformed.position)
			var maximum := (union.position + union.size).max(transformed.position + transformed.size)
			union = AABB(minimum, maximum - minimum)
	return union


func contains(union: AABB, vertex: Vector3) -> bool:
	return union.has_point(vertex)


func _transform_aabb(transform: Transform3D, box: AABB) -> AABB:
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for x: int in 2:
		for y: int in 2:
			for z: int in 2:
				var corner := box.position + Vector3(box.size.x * x, box.size.y * y, box.size.z * z)
				var transformed := transform * corner
				minimum = minimum.min(transformed)
				maximum = maximum.max(transformed)
	return AABB(minimum, maximum - minimum)


func _cache_bind_indices(skin: Skin) -> void:
	if not _bind_indices.is_empty():
		return
	for index: int in skin.get_bind_count():
		_bind_indices[skin.get_bind_name(index)] = index
