extends RefCounted
## Review-only directional visual for independent, unit-scale CSG boxes.
## CSG remains the collision and navigation source. No CSG geometry or material
## is modified. Its camera layers, shadow and GI contribution are suppressed
## while an exact-size visual child renders the native metric UV material.
const CHILD_NAME := "MetricDirectionalReview"
const MIN_SIZE := 0.001
const MAX_SIZE := 100.0


static func _valid_size(size: Vector3) -> bool:
	return size.is_finite() and size.x >= MIN_SIZE and size.y >= MIN_SIZE and size.z >= MIN_SIZE \
		and size.x <= MAX_SIZE and size.y <= MAX_SIZE and size.z <= MAX_SIZE


static func _unit_basis(basis: Basis) -> bool:
	return basis.is_finite() and basis.is_equal_approx(basis.orthonormalized()) \
		and is_equal_approx(basis.determinant(),1.0)


static func build_mesh(size: Vector3) -> ArrayMesh:
	if not _valid_size(size):
		return null
	var source := BoxMesh.new()
	source.size = size
	var arrays := source.surface_get_arrays(0)
	if arrays.size() != Mesh.ARRAY_MAX:
		return null
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if vertices.is_empty() or vertices.size() != normals.size():
		return null
	var uvs := PackedVector2Array()
	for i: int in vertices.size():
		# Match the qualified architectural box convention. U follows local X
		# except on X-normal faces, where it follows local forward (-Z).
		# UV units are metres, not normalized 0..1. No world-axis rotation.
		# Primitive normals can be octahedrally quantized. Snap to the known
		# exact face axis so there is no metric drift on large boxes.
		var normal := normals[i].round()
		normals[i] = normal
		var axis_u := Vector3.RIGHT if absf(normal.x) < 0.5 else Vector3.FORWARD
		var axis_v := normal.cross(axis_u)
		uvs.append(Vector2(vertices[i].dot(axis_u),-vertices[i].dot(axis_v)))
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var metric := ArrayMesh.new()
	metric.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var surface := SurfaceTool.new()
	surface.create_from(metric,0)
	surface.generate_tangents()
	return surface.commit()


static func _eligible(box: CSGBox3D, material: ORMMaterial3D) -> bool:
	if not is_instance_valid(box) or material == null or not box.is_root_shape() \
			or box.operation != CSGShape3D.OPERATION_UNION or not box.use_collision \
			or not box.visible or box.layers == 0 \
			or box.material_override != null or box.material_overlay != null \
			or box.get_child_count() != 0 or not _valid_size(box.size) \
			or not _unit_basis(box.transform.basis) or not box.transform.origin.is_finite():
		return false
	if box.is_inside_tree() and not _unit_basis(box.global_transform.basis):
		return false
	return not material.uv1_triplanar and not material.uv1_world_triplanar \
		and material.uv1_scale.is_finite() and material.uv1_scale.x > 0.0 \
		and is_equal_approx(material.uv1_scale.x,material.uv1_scale.y) \
		and is_equal_approx(material.uv1_scale.x,material.uv1_scale.z) \
		and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED


## Preflight allocates only a mesh resource; no node or scene mutation.
## The returned Dictionary is a single-use transaction until restored.
static func prepare(box: CSGBox3D, material: ORMMaterial3D) -> Dictionary:
	if not _eligible(box,material):
		return {}
	var mesh := build_mesh(box.size)
	if mesh == null:
		return {}
	return {"box":box,"mesh":mesh,"material":material,"original_material":box.material,
		"size":box.size,"transform":box.transform,"layers":box.layers,
		"cast_shadow":box.cast_shadow,"gi_mode":box.gi_mode,
		"collision_layer":box.collision_layer,"collision_mask":box.collision_mask,
		"visual":null,"applied":false}


## Revalidate before committing. Caller may preflight all boxes first and roll
## back previous successful applications if any subsequent application fails.
static func apply(prepared: Dictionary) -> bool:
	if prepared.is_empty() or prepared.get("applied",false):
		return false
	var box := prepared.get("box") as CSGBox3D
	var material := prepared.get("material") as ORMMaterial3D
	if not _eligible(box,material) or not prepared.get("mesh") is ArrayMesh:
		return false
	if box.size != prepared["size"] or box.transform != prepared["transform"] \
			or box.layers != prepared["layers"] or box.cast_shadow != prepared["cast_shadow"] \
			or box.gi_mode != prepared["gi_mode"] or box.material != prepared["original_material"] \
			or box.collision_layer != prepared["collision_layer"] or box.collision_mask != prepared["collision_mask"]:
		return false
	var visual := MeshInstance3D.new()
	visual.name = CHILD_NAME
	visual.mesh = prepared["mesh"]
	visual.material_override = material
	visual.layers = box.layers
	visual.cast_shadow = box.cast_shadow
	visual.gi_mode = box.gi_mode
	# CSG visibility and collision are untouched. All camera cull masks have
	# zero intersection with layers=0; the old surface cannot z-fight.
	box.layers = 0
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	box.add_child(visual)
	prepared["visual"] = visual
	prepared["applied"] = true
	return true


static func restore(prepared: Dictionary) -> void:
	if not prepared.get("applied",false):
		return
	var visual: Variant = prepared.get("visual")
	if is_instance_valid(visual):
		visual.hide()
		if visual.get_parent() != null:
			visual.get_parent().remove_child(visual)
		visual.queue_free()
	var box: Variant = prepared.get("box")
	if is_instance_valid(box):
		box.layers = prepared["layers"]
		box.cast_shadow = prepared["cast_shadow"]
		box.gi_mode = prepared["gi_mode"]
	prepared["visual"] = null
	prepared["applied"] = false
