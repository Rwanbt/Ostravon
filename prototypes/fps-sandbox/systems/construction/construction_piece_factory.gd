class_name ConstructionPieceFactory
extends RefCounted

## Presentation adapter: turns a profile record into a placed body or a preview.
##
## The domain never calls this factory. A profile may reference an existing
## GLB; when that path is absent or fails to load, the factory builds the
## provisional primitive described by `primitive` and `base_size`.

const PIECES_COLLISION_LAYER: int = ConstructionLayers.CONSTRUCTIONS
const PREVIEW_COLLISION_LAYER: int = ConstructionLayers.PREVIEW
const PREVIEW_ALPHA: float = 0.30
const PREVIEW_VALID_COLOR := Color(0.30, 0.80, 0.50, PREVIEW_ALPHA)
const PREVIEW_INVALID_COLOR := Color(0.88, 0.34, 0.30, PREVIEW_ALPHA)
const HIGHLIGHT_COLOR := Color(0.95, 0.82, 0.30, 0.38)
const FALLBACK_COLOR := Color(0.72, 0.55, 0.38)


static func build_body(profile: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PIECES_COLLISION_LAYER
	body.collision_mask = 0
	body.set_meta("profile_id", str(profile.get("id", "")))
	body.add_child(build_visual(profile))
	var size := profile_size(profile)
	var collider := CollisionShape3D.new()
	collider.name = "Collider"
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = Vector3(0.0, size.y * 0.5, 0.0)
	body.add_child(collider)
	return body


static func build_visual(profile: Dictionary) -> Node3D:
	var model_path := str(profile.get("model", ""))
	if not model_path.is_empty() and ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed != null:
			var instance := packed.instantiate()
			if instance is Node3D:
				instance.name = "Visual"
				return instance as Node3D
			if instance != null:
				instance.free()
	var root := Node3D.new()
	root.name = "Visual"
	var size := profile_size(profile)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "ProvisionalMesh"
	if str(profile.get("primitive", "box")) == "cylinder":
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = minf(size.x, size.z) * 0.5
		cylinder.bottom_radius = minf(size.x, size.z) * 0.5
		cylinder.height = size.y
		cylinder.radial_segments = 12
		cylinder.rings = 1
		mesh_instance.mesh = cylinder
	else:
		var box := BoxMesh.new()
		box.size = size
		mesh_instance.mesh = box
	mesh_instance.position = Vector3(0.0, size.y * 0.5, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.from_string(str(profile.get("color", "")), FALLBACK_COLOR)
	material.roughness = 0.9
	mesh_instance.material_override = material
	root.add_child(mesh_instance)
	return root


static func build_preview(profile: Dictionary) -> Node3D:
	var root := build_visual(profile)
	root.name = "ConstructionPreview"
	for node: Node in _mesh_instances(root):
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_preview_valid(root, true)
	return root


static func set_preview_valid(preview_root: Node3D, valid: bool) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = PREVIEW_VALID_COLOR if valid else PREVIEW_INVALID_COLOR
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for node: Node in _mesh_instances(preview_root):
		(node as MeshInstance3D).material_override = material


static func set_highlighted(root: Node3D, enabled: bool) -> void:
	var material: StandardMaterial3D = null
	if enabled:
		material = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = HIGHLIGHT_COLOR
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	for node: Node in _mesh_instances(root):
		(node as MeshInstance3D).material_overlay = material


static func uses_model(profile: Dictionary) -> bool:
	var model_path := str(profile.get("model", ""))
	return not model_path.is_empty() and ResourceLoader.exists(model_path)


static func profile_size(profile: Dictionary) -> Vector3:
	var raw: Variant = profile.get("base_size", [])
	if not raw is Array or (raw as Array).size() != 3:
		return Vector3.ONE * 0.1
	var values: Array = raw
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


static func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		result.append_array(_mesh_instances(child))
	return result
