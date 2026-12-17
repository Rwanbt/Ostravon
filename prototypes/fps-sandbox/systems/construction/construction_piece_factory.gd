class_name ConstructionPieceFactory
extends RefCounted

## Presentation adapter: turns a profile record into a placed body or a preview.
##
## The domain never calls this factory. A profile may reference an existing
## GLB; when that path is absent or fails to load, the factory builds the
## P0.1.2 primitive wood kit from reused plank/log assets and existing wood
## textures. Logical dimensions, anchors and collision boxes stay owned by the
## profile document.

const PIECES_COLLISION_LAYER: int = ConstructionLayers.CONSTRUCTIONS
const PREVIEW_COLLISION_LAYER: int = ConstructionLayers.PREVIEW
const PREVIEW_ALPHA: float = 0.30
const PREVIEW_VALID_COLOR := Color(0.30, 0.80, 0.50, PREVIEW_ALPHA)
const PREVIEW_INVALID_COLOR := Color(0.88, 0.34, 0.30, PREVIEW_ALPHA)
const HIGHLIGHT_COLOR := Color(1.0, 0.78, 0.22, 0.55)
const FALLBACK_COLOR := Color(0.72, 0.55, 0.38)

const WOOD_PLANK_MODEL := "res://assets/environment/construction/ostravon-pine-plank.glb"
const WOOD_LOG_MODEL := "res://assets/environment/forestry/ostravon-pine-log.glb"
const WOOD_TEXTURE_PATH := "res://assets/objects/ostravon-workbench-primitive-v01_Wood_Weathered_Color.jpg"
const WOOD_PLANK_LENGTH := 2.0
const WOOD_PLANK_THICKNESS := 0.044
const WOOD_PLANK_WIDTH := 0.182
const WOOD_LOG_LENGTH := 2.0
const WOOD_LOG_DIAMETER_Y := 0.253
const WOOD_LOG_DIAMETER_Z := 0.252
const PLANK_ASSET_TAG := "ostravon-pine-plank"
const LOG_ASSET_TAG := "ostravon-pine-log"
const WOOD_BASE_COLOR := Color(0.78, 0.66, 0.50)
const JOIST_WIDTH := 0.12


static func build_body(profile: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PIECES_COLLISION_LAYER
	body.collision_mask = 0
	body.set_meta("profile_id", str(profile.get("id", "")))
	body.add_child(build_visual(profile))
	if str(profile.get("role", "")) == "stair":
		# Smooth hidden walk ramp under the visible steps: the FPS controller
		# climbs a continuous 33.4 deg slope instead of snapping 0.22 m per stair.
		var wedge := build_stair_walk_collider(profile)
		if wedge != null:
			body.add_child(wedge)
		return body
	var boxes := collision_boxes(profile)
	for index in range(boxes.size()):
		var box: Dictionary = boxes[index]
		var collider := CollisionShape3D.new()
		collider.name = "Collider" if index == 0 else "Collider_%d" % (index + 1)
		var shape := BoxShape3D.new()
		shape.size = box["size"]
		collider.shape = shape
		collider.position = box["center"]
		body.add_child(collider)
	return body


static func build_stair_walk_collider(profile: Dictionary) -> CollisionShape3D:
	var size := profile_size(profile)
	var boxes := collision_boxes(profile)
	var half_width := 0.0
	for box: Dictionary in boxes:
		var center: Vector3 = box["center"]
		var box_size: Vector3 = box["size"]
		half_width = maxf(half_width, absf(center.x) + box_size.x * 0.5)
	if half_width <= 0.05:
		half_width = size.x * 0.5
	var half_run := size.z * 0.5
	var top_height := size.y
	var points := PackedVector3Array()
	for side: float in [-half_width, half_width]:
		# Solid triangular prism under the exact walking slope: same top ramp as
		# the visible steps and solid body matching the placement step volume.
		points.append(Vector3(side, 0.0, -half_run))
		points.append(Vector3(side, 0.0, half_run))
		points.append(Vector3(side, top_height, half_run))
	var convex := ConvexPolygonShape3D.new()
	convex.points = points
	var collider := CollisionShape3D.new()
	collider.name = "WalkRampCollider"
	collider.shape = convex
	return collider


static func collision_boxes(profile: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw: Variant = profile.get("collision_boxes", [])
	if raw is Array and not (raw as Array).is_empty():
		for item: Variant in raw:
			if item is Dictionary:
				var box: Dictionary = item
				result.append({
					"center": _to_vector3(box.get("center", []), Vector3.ZERO),
					"size": _to_vector3(box.get("size", []), Vector3.ONE * 0.1),
				})
		return result
	var size := profile_size(profile)
	result.append({"center": Vector3(0.0, size.y * 0.5, 0.0), "size": size})
	return result


static func build_visual(profile: Dictionary, options: Dictionary = {}) -> Node3D:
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
	return _build_wood_kit(profile, options)


static func _build_wood_kit(profile: Dictionary, options: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "Visual"
	var role := str(profile.get("role", ""))
	var size := profile_size(profile)
	var material := _wood_material()
	var wall_like := ["wall", "half_wall", "door_frame", "window_wall"]
	var trim_minus := float(options.get("trim_minus", 0.0)) if wall_like.has(role) else 0.0
	var trim_plus := float(options.get("trim_plus", 0.0)) if wall_like.has(role) else 0.0
	var extension: Vector4 = options.get("edge_extension", Vector4.ZERO)
	match role:
		"foundation":
			_build_foundation_kit(root, size, material, extension)
		"floor", "small_floor":
			_build_floor_kit(root, size, material, extension)
		"wall", "half_wall":
			_build_plank_wall_kit(root, size, material, trim_minus, trim_plus)
		"door_frame", "window_wall", "floor_opening":
			_build_opening_kit(root, profile, size, material, trim_minus, trim_plus, extension)
		"post":
			_build_post_kit(root, size, material)
		"beam":
			_build_beam_kit(root, size, material)
		"stair":
			_build_stair_kit(root, profile, size, material)
		_:
			_add_wood_box(root, size, Vector3(0.0, size.y * 0.5, 0.0), material)
	return root


static func _build_foundation_kit(root: Node3D, size: Vector3, material: StandardMaterial3D,
		extension: Vector4 = Vector4.ZERO) -> void:
	var visual_size := size
	var center_offset := Vector3.ZERO
	if extension != Vector4.ZERO:
		visual_size.x = size.x + extension.x + extension.y
		visual_size.z = size.z + extension.z + extension.w
		center_offset = Vector3((extension.x - extension.y) * 0.5, 0.0,
			(extension.z - extension.w) * 0.5)
	var base_height := maxf(0.05, size.y - WOOD_PLANK_THICKNESS)
	_add_wood_box(root, Vector3(visual_size.x, base_height, visual_size.z),
		center_offset + Vector3(0.0, base_height * 0.5, 0.0), material)
	_add_plank_deck(root, visual_size.x, visual_size.z, size.y, material, center_offset)


static func _build_floor_kit(root: Node3D, size: Vector3, material: StandardMaterial3D,
		extension: Vector4 = Vector4.ZERO) -> void:
	var visual_size := size
	var center_offset := Vector3.ZERO
	if extension != Vector4.ZERO:
		visual_size.x = size.x + extension.x + extension.y
		visual_size.z = size.z + extension.z + extension.w
		center_offset = Vector3((extension.x - extension.y) * 0.5, 0.0,
			(extension.z - extension.w) * 0.5)
	var deck_bottom := maxf(0.02, size.y - WOOD_PLANK_THICKNESS)
	var rim_width := minf(JOIST_WIDTH, minf(visual_size.x, visual_size.z) * 0.16)
	var interior_depth := maxf(0.05, visual_size.z - rim_width * 2.0)
	# Perimeter rim closes the deck edge down to its underside; without it the
	# recessed joists left a visible 9.6 cm slit under walls and supports.
	_add_wood_box(root, Vector3(visual_size.x, deck_bottom, rim_width),
		center_offset + Vector3(0.0, deck_bottom * 0.5, -visual_size.z * 0.5 + rim_width * 0.5),
		material, "floor_rim")
	_add_wood_box(root, Vector3(visual_size.x, deck_bottom, rim_width),
		center_offset + Vector3(0.0, deck_bottom * 0.5, visual_size.z * 0.5 - rim_width * 0.5),
		material, "floor_rim")
	_add_wood_box(root, Vector3(rim_width, deck_bottom, interior_depth),
		center_offset + Vector3(-visual_size.x * 0.5 + rim_width * 0.5, deck_bottom * 0.5, 0.0),
		material, "floor_rim")
	_add_wood_box(root, Vector3(rim_width, deck_bottom, interior_depth),
		center_offset + Vector3(visual_size.x * 0.5 - rim_width * 0.5, deck_bottom * 0.5, 0.0),
		material, "floor_rim")
	var interior_half_width := maxf(0.05, visual_size.x * 0.5 - rim_width)
	var joist_count := 3 if visual_size.x > 1.2 else 2
	for index in range(joist_count):
		var ratio := 0.0 if joist_count == 1 else float(index) / float(joist_count - 1)
		var x := lerpf(-interior_half_width * 0.68, interior_half_width * 0.68, ratio)
		_add_wood_box(root, Vector3(JOIST_WIDTH, deck_bottom, interior_depth),
			center_offset + Vector3(x, deck_bottom * 0.5, 0.0), material, "floor_joist")
	_add_plank_deck(root, visual_size.x, visual_size.z, size.y, material, center_offset)


static func _add_plank_deck(root: Node3D, width: float, depth: float, top_y: float,
		material: StandardMaterial3D, center_offset: Vector3 = Vector3.ZERO) -> void:
	var count := maxi(1, int(round(depth / WOOD_PLANK_WIDTH)))
	var plank_depth := depth / float(count)
	var scale_z := plank_depth / WOOD_PLANK_WIDTH
	var center_y := top_y - WOOD_PLANK_THICKNESS * 0.5
	for index in range(count):
		var z := -depth * 0.5 + (float(index) + 0.5) * plank_depth
		_add_plank(root, center_offset + Vector3(0.0, center_y, z),
			Vector3(width / WOOD_PLANK_LENGTH, 1.0, scale_z), material,
			Transform3D.IDENTITY)


static func _build_plank_wall_kit(root: Node3D, size: Vector3, material: StandardMaterial3D,
		trim_minus: float = 0.0, trim_plus: float = 0.0) -> void:
	var trim_minus_clamped := clampf(trim_minus, -size.x * 0.4, size.x * 0.4)
	var trim_plus_clamped := clampf(trim_plus, -size.x * 0.4, size.x * 0.4)
	var visual_width := maxf(0.08, size.x - trim_minus_clamped - trim_plus_clamped)
	var center_x := (trim_minus_clamped - trim_plus_clamped) * 0.5
	var rows := maxi(1, int(round(size.y / WOOD_PLANK_WIDTH)))
	var board_height := size.y / float(rows)
	var core_thickness := maxf(0.02, size.z - WOOD_PLANK_THICKNESS * 2.0 - 0.01)
	_add_wood_box(root, Vector3(maxf(0.05, visual_width - 0.06), maxf(0.05, size.y - 0.06),
		core_thickness), Vector3(center_x, size.y * 0.5, 0.0), material)
	var face_offset := size.z * 0.5 - WOOD_PLANK_THICKNESS * 0.5
	for layer in [-1.0, 1.0]:
		for row in range(rows):
			var y := (float(row) + 0.5) * board_height
			_add_plank(root, Vector3(center_x, y, layer * face_offset),
				Vector3(visual_width / WOOD_PLANK_LENGTH, 1.0, board_height / WOOD_PLANK_WIDTH),
				material, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))


static func _build_opening_kit(root: Node3D, profile: Dictionary, size: Vector3,
		material: StandardMaterial3D, trim_minus: float = 0.0, trim_plus: float = 0.0,
		extension: Vector4 = Vector4.ZERO) -> void:
	var half_width := size.x * 0.5
	var trim_minus_clamped := clampf(trim_minus, -size.x * 0.4, size.x * 0.4)
	var trim_plus_clamped := clampf(trim_plus, -size.x * 0.4, size.x * 0.4)
	var role := str(profile.get("role", ""))
	for box: Dictionary in collision_boxes(profile):
		var center: Vector3 = box["center"]
		var box_size: Vector3 = box["size"]
		var min_x := center.x - box_size.x * 0.5
		var max_x := center.x + box_size.x * 0.5
		# Floor-opening rims sit on the X edges of the 2 x 4 m module; the
		# exposed-side extension widens only the outer side of those rims and
		# never touches the 1.90 m clear hole.
		if role == "floor_opening" and extension != Vector4.ZERO and box_size.x < size.x * 0.5:
			if max_x <= 0.0:
				min_x -= extension.y
			elif min_x >= 0.0:
				max_x += extension.x
		if trim_minus_clamped > 0.0 and min_x <= -half_width + 0.0001:
			min_x += trim_minus_clamped
		if trim_plus_clamped > 0.0 and max_x >= half_width - 0.0001:
			max_x -= trim_plus_clamped
		if max_x - min_x < 0.005:
			continue
		var adjusted_center := Vector3((min_x + max_x) * 0.5, center.y, center.z)
		var adjusted_size := Vector3(max_x - min_x, box_size.y, box_size.z)
		_add_wood_box(root, adjusted_size, adjusted_center, material)


static func _build_post_kit(root: Node3D, size: Vector3, material: StandardMaterial3D) -> void:
	var scale := Vector3(size.y / WOOD_LOG_LENGTH, size.x / WOOD_LOG_DIAMETER_Y,
		size.z / WOOD_LOG_DIAMETER_Z)
	var center := Vector3(0.0, size.y * 0.5, 0.0)
	var rotation := Basis(Vector3.BACK, PI * 0.5)
	if not _add_log(root, center, scale, rotation, material):
		_add_wood_box(root, size, center, material)


static func _build_beam_kit(root: Node3D, size: Vector3, material: StandardMaterial3D) -> void:
	var scale := Vector3(size.x / WOOD_LOG_LENGTH, size.y / WOOD_LOG_DIAMETER_Y,
		size.z / WOOD_LOG_DIAMETER_Z)
	var center := Vector3(0.0, size.y * 0.5, 0.0)
	if not _add_log(root, center, scale, Basis.IDENTITY, material):
		_add_wood_box(root, size, center, material)


static func _build_stair_kit(root: Node3D, profile: Dictionary, _size: Vector3,
		material: StandardMaterial3D) -> void:
	for box: Dictionary in collision_boxes(profile):
		_add_wood_box(root, box["size"], box["center"], material)


static func _add_wood_box(root: Node3D, size: Vector3, center: Vector3,
		material: StandardMaterial3D, part_tag: String = "") -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "ProvisionalMesh"
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.position = center
	mesh_instance.material_override = material
	if not part_tag.is_empty():
		mesh_instance.set_meta("kit_part", part_tag)
	root.add_child(mesh_instance)
	return mesh_instance


static func _add_plank(root: Node3D, center: Vector3, scale: Vector3,
		material: StandardMaterial3D, extra_transform: Transform3D) -> void:
	var local_basis := extra_transform.basis * Basis.from_scale(scale)
	var transform_value := Transform3D(local_basis, center + extra_transform.origin)
	var node := _instantiate_asset(root, WOOD_PLANK_MODEL, PLANK_ASSET_TAG, transform_value)
	if node == null:
		var fallback_size := Vector3(WOOD_PLANK_LENGTH * scale.x, WOOD_PLANK_THICKNESS * scale.y,
			WOOD_PLANK_WIDTH * scale.z)
		_add_wood_box(root, fallback_size, center, material)


static func _add_log(root: Node3D, center: Vector3, scale: Vector3, rotation: Basis,
		material: StandardMaterial3D) -> bool:
	var basis := rotation * Basis.from_scale(scale)
	var node := _instantiate_asset(root, WOOD_LOG_MODEL, LOG_ASSET_TAG,
		Transform3D(basis, center))
	if node != null:
		return true
	var fallback_size := Vector3(WOOD_LOG_LENGTH * scale.x, WOOD_LOG_DIAMETER_Y * scale.y,
		WOOD_LOG_DIAMETER_Z * scale.z)
	_add_wood_box(root, fallback_size, center, material)
	return false


static func _instantiate_asset(root: Node3D, path: String, asset_tag: String,
		transform_value: Transform3D) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var instance := packed.instantiate()
	if not instance is Node3D:
		if instance != null:
			instance.free()
		return null
	var node := instance as Node3D
	node.transform = transform_value
	node.set_meta("kit_asset", asset_tag)
	root.add_child(node)
	return node


static func _wood_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = WOOD_BASE_COLOR
	if ResourceLoader.exists(WOOD_TEXTURE_PATH):
		var texture := load(WOOD_TEXTURE_PATH) as Texture2D
		if texture != null:
			material.albedo_texture = texture
			material.uv1_triplanar = true
			material.uv1_scale = Vector3(1.0, 1.0, 1.0)
			material.albedo_color = Color.WHITE
	material.roughness = 0.88
	material.metallic = 0.0
	return material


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
	return _to_vector3(profile.get("base_size", []), Vector3.ONE * 0.1)


static func _to_vector3(value: Variant, fallback: Vector3) -> Vector3:
	if not value is Array or (value as Array).size() != 3:
		return fallback
	var values: Array = value
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


static func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		result.append_array(_mesh_instances(child))
	return result
