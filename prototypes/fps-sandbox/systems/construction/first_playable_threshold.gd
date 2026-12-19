extends RefCounted

# Solo pilot. Call after physics registration on a ground-floor door frame.
# Separate the entrance step from the logical wall's placement envelope.
static func attach(door: StaticBody3D) -> bool:
	if not is_instance_valid(door) or not door.is_inside_tree() or door.get_meta("profile_id", "") != "door_frame":
		return false
	if door.has_node("EntranceStep") or door.global_basis.y.dot(Vector3.UP) < 0.999:
		return false
	var space := door.get_world_3d().direct_space_state
	for side in [-1.0, 1.0]:
		var dz: float = side * 0.39
		var clear := true
		for x in [-0.55, 0.0, 0.55]:
			for depth in [0.19, 0.66]:
				var top := door.to_global(Vector3(x, 0.08, side * depth))
				var ray := PhysicsRayQueryParameters3D.create(top, top - Vector3.UP * 0.60, 17)
				var hit := space.intersect_ray(ray)
				if hit.is_empty() or absf(top.y - hit.position.y - 0.52) > 0.025 or hit.normal.y < 0.97:
					clear = false
		if not clear:
			continue
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.2, 0.22, 0.70)
		var center := Vector3(0, -0.33, dz)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = door.global_transform * Transform3D(Basis.IDENTITY, center + Vector3.UP * 0.04)
		query.exclude = [door.get_rid()]
		if not space.intersect_shape(query, 1).is_empty():
			continue
		var step := CollisionShape3D.new()
		step.name = "EntranceStep"
		step.position = center
		step.shape = shape
		door.add_child(step)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.47, 0.30, 0.18)
		ConstructionPieceFactory._add_plank_deck(step, 1.2, 0.70, 0.11, mat)
		for x in [-0.47, 0.47]:
			var support := MeshInstance3D.new()
			var block := BoxMesh.new()
			block.size = Vector3(0.14, 0.18, 0.66)
			support.mesh = block
			support.material_override = mat
			support.position = Vector3(x, -0.02, 0)
			step.add_child(support)
		return true
	return false
