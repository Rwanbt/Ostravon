extends RefCounted

## One stock per rendered instance. Batches stay fixed for the session.
const Bag = preload("res://systems/inventory/inventory_container.gd")

var _fields: Array[MultiMeshInstance3D] = []


func register(field: MultiMeshInstance3D) -> void:
	if not _fields.has(field):
		_fields.append(field)


func aimed(sight: Dictionary, reach: float, visible_from: Callable) -> Dictionary:
	if sight.is_empty():
		return {}
	var origin: Vector3 = sight.origin
	var eye: Vector3 = sight.eye
	var forward: Vector3 = sight.forward
	var nearest := INF
	var result := {}
	for field in _fields:
		if not field.is_visible_in_tree():
			continue
		var poses: Array = field.get_meta("cover_local")
		var hidden: PackedByteArray = field.get_meta("cover_hidden")
		var bounds := field.multimesh.mesh.get_aabb()
		var base := field.global_transform
		for i in poses.size():
			var pose: Transform3D = poses[i]
			if pose.basis.x.is_zero_approx() or (i < hidden.size() and hidden[i]):
				continue
			var box: AABB = (base * pose) * bounds
			var point := box.get_center()
			if eye.distance_squared_to(point) > reach * reach:
				continue
			var depth := forward.dot(point - origin)
			if depth <= 0.0 or depth >= nearest:
				continue
			var radius := clampf(box.size.length() * 0.35, 0.12, 0.32)
			if point.distance_squared_to(origin + forward * depth) > radius * radius:
				continue
			if not visible_from.call(origin, point) or not visible_from.call(eye, point):
				continue
			nearest = depth
			result = {"field": field, "index": i, "item": field.get_meta("ground_item")}
	return result


func collect(target: Dictionary, bag: Bag, instance_id: int) -> bool:
	if target.is_empty():
		return false
	var field: MultiMeshInstance3D = target.field
	var i: int = target.index
	var poses: Array = field.get_meta("cover_local")
	var hidden: PackedByteArray = field.get_meta("cover_hidden")
	var pose: Transform3D = poses[i]
	if pose.basis.x.is_zero_approx() or (i < hidden.size() and hidden[i]):
		return false
	if bag.grant_resource_unit(field.get_meta("ground_item"), instance_id) != Bag.Result.ACCEPTED:
		return false
	# Reconciliation restores this pose on dismantle. Keep its origin and
	# permanently zero the harvested instance, independently of cover_hidden.
	pose.basis = Basis().scaled(Vector3.ZERO)
	poses[i] = pose
	field.set_meta("cover_local", poses)
	field.multimesh.set_instance_transform(i, pose)
	return true
