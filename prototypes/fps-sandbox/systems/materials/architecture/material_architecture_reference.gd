class_name MaterialArchitectureReference
extends RefCounted
## Two adjacent 4 m modules. Shared metric UV and facade-space mask; the
## construction seam at x=0 is not an exposed geometric edge.

const SHADER := preload("res://systems/materials/architecture/facade_wear.gdshader")
const WIDTH := 8.0
const HEIGHT := 3.0
const THICKNESS := 0.18
const EDGE_WIDTH := 0.22
const MASK_SIZE := Vector2i(512, 192)
const OPENINGS: Array[Rect2] = [
	Rect2(-2.6, 1.05, 1.2, 1.2),
	Rect2(1.4, 1.05, 1.2, 1.2),
	Rect2(-1.05, 0.0, 0.8, 2.2),
]


static func edge_mask(point: Vector2) -> float:
	var distance := minf(WIDTH * 0.5 - absf(point.x), minf(point.y, HEIGHT - point.y))
	for opening: Rect2 in OPENINGS:
		var nearest := point.clamp(opening.position, opening.end)
		distance = minf(distance, point.distance_to(nearest))
	return 1.0 - smoothstep(0.012, EDGE_WIDTH, maxf(distance, 0.0))


static func mask_uv(point: Vector2) -> Vector2:
	return Vector2((point.x + WIDTH * 0.5) / WIDTH, 1.0 - point.y / HEIGHT)


static func bake_mask() -> Image:
	var bytes := PackedByteArray()
	bytes.resize(MASK_SIZE.x * MASK_SIZE.y)
	for y in MASK_SIZE.y:
		for x in MASK_SIZE.x:
			var point := Vector2((x + 0.5) / MASK_SIZE.x * WIDTH - WIDTH * 0.5,
				(1.0 - (y + 0.5) / MASK_SIZE.y) * HEIGHT)
			bytes[y * MASK_SIZE.x + x] = roundi(edge_mask(point) * 255.0)
	var image := Image.create_from_data(MASK_SIZE.x, MASK_SIZE.y, false, Image.FORMAT_R8, bytes)
	if image.generate_mipmaps() != OK:
		return null
	return image


static func create_material(catalog: MaterialCatalog, mask: Texture2D, strength: float) -> ShaderMaterial:
	if catalog == null or mask == null or not is_finite(strength) or strength < 0.0 or strength > 1.0:
		return null
	var plaster := MaterialVisuals.load_master(catalog, &"plaster_aged") as ORMMaterial3D
	var brick := MaterialVisuals.load_master(catalog, &"brick_red") as ORMMaterial3D
	if plaster == null or brick == null:
		return null
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("geometry_mask", mask)
	material.set_shader_parameter("wear_strength", strength)
	material.set_shader_parameter("base_color_map", plaster.albedo_texture)
	material.set_shader_parameter("normal_map", plaster.normal_texture)
	material.set_shader_parameter("orm_map", plaster.orm_texture)
	material.set_shader_parameter("tile_scale", plaster.uv1_scale.x)
	material.set_shader_parameter("substrate_albedo", brick.albedo_texture)
	material.set_shader_parameter("substrate_normal", brick.normal_texture)
	material.set_shader_parameter("substrate_orm", brick.orm_texture)
	material.set_shader_parameter("substrate_scale", brick.uv1_scale.x)
	return material


static func module_mesh(module: int) -> ArrayMesh:
	if module not in [0, 1]:
		return null
	var left := -WIDTH * 0.5 + module * WIDTH * 0.5
	var right := left + WIDTH * 0.5
	var xs: Array[float] = [left, right]
	var ys: Array[float] = [0.0, HEIGHT]
	for opening: Rect2 in OPENINGS:
		if opening.position.x >= left and opening.end.x <= right:
			xs.append(opening.position.x)
			xs.append(opening.end.x)
			ys.append(opening.position.y)
			ys.append(opening.end.y)
	xs.sort()
	ys.sort()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(xs.size() - 1):
		for j in range(ys.size() - 1):
			var cell := Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j])
			if cell.get_area() <= 0.0 or _inside_opening(cell.get_center()):
				continue
			_append_panel(surface, cell)
	surface.generate_tangents()
	return surface.commit()


static func _inside_opening(point: Vector2) -> bool:
	for opening: Rect2 in OPENINGS:
		if opening.has_point(point):
			return true
	return false


static func _append_panel(surface: SurfaceTool, cell: Rect2) -> void:
	var a := cell.position
	var b := Vector2(cell.position.x, cell.end.y)
	var c := cell.end
	var d := Vector2(cell.end.x, cell.position.y)
	for point: Vector2 in [a, b, c, a, c, d]:
		surface.set_normal(Vector3.BACK)
		surface.set_uv(Vector2(point.x, -point.y))
		surface.set_uv2(mask_uv(point))
		surface.add_vertex(Vector3(point.x, point.y, 0.0))


static func build(strength: float = 0.0) -> Node3D:
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK:
		return null
	var image := bake_mask()
	if image == null:
		return null
	var material := create_material(catalog, ImageTexture.create_from_image(image), strength)
	if material == null:
		return null
	var root := Node3D.new()
	root.name = "FacadeReference"
	for index in 2:
		var module := MeshInstance3D.new()
		module.name = "Module%d" % index
		module.mesh = module_mesh(index)
		module.material_override = material
		root.add_child(module)
		var rear := MeshInstance3D.new()
		rear.mesh = module.mesh
		rear.position.z = -THICKNESS
		var backing := StandardMaterial3D.new()
		backing.albedo_color = Color(0.48, 0.44, 0.38)
		backing.roughness = 0.9
		backing.cull_mode = BaseMaterial3D.CULL_DISABLED
		rear.material_override = backing
		root.add_child(rear)
	var reveal := MaterialVisuals.load_master(catalog, &"brick_red")
	for opening: Rect2 in OPENINGS:
		_add_reveals(root, opening, reveal)
	return root


static func _add_reveals(root: Node3D, opening: Rect2, material: BaseMaterial3D) -> void:
	var thickness := 0.025
	for x: float in [opening.position.x - thickness * 0.5, opening.end.x + thickness * 0.5]:
		_add_reveal(root, Vector3(thickness, opening.size.y, THICKNESS), Vector3(x, opening.get_center().y, -THICKNESS * 0.5), material)
	_add_reveal(root, Vector3(opening.size.x, thickness, THICKNESS),
		Vector3(opening.get_center().x, opening.end.y + thickness * 0.5, -THICKNESS * 0.5), material)
	if opening.position.y > 0.0:
		_add_reveal(root, Vector3(opening.size.x, thickness, THICKNESS),
			Vector3(opening.get_center().x, opening.position.y - thickness * 0.5, -THICKNESS * 0.5), material)


static func _add_reveal(root: Node3D, size: Vector3, position: Vector3, material: BaseMaterial3D) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = position
	node.material_override = material
	root.add_child(node)
