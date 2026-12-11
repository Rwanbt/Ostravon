extends SceneTree

const Details := preload("res://systems/materials/architecture/architectural_details.gd")
const ASSETS := "res://assets/materials/architecture/"
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])

func _run() -> void:
	var wall := Node3D.new()
	root.add_child(wall)
	var details := Details.decorate(wall)
	_expect(details.get_parent() == wall and details.get_child_count() == 6, "Four trim profiles and two runoff projectors")
	_expect(Details.decorate(wall) == details and wall.get_child_count() == 1, "Decoration is idempotent")
	for child: Node in details.get_children():
		if child is MeshInstance3D:
			_check_trim(child)
		elif child is Decal:
			_check_decal(child)
	for name: String in ["trim_albedo.png", "trim_normal.png", "trim_orm.png"]:
		_check_atlas(name)
	_check_runoff()
	wall.queue_free()
	await process_frame
	print("Architectural details: %d passed, %d failed." % [checks - failed, failed])
	quit(0 if failed == 0 else 1)

func _check_trim(instance: MeshInstance3D) -> void:
	var row := 0 if String(instance.name).begins_with("Sill") else 1
	var arrays := instance.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var min_v := Details.atlas_v(row, 0)
	var max_v := Details.atlas_v(row, 1)
	var uv_ok := vertices.size() == uvs.size()
	var phase_ok := true
	var tangent_ok := tangents.size() == vertices.size() * 4
	for i: int in vertices.size():
		uv_ok = uv_ok and uvs[i].y >= min_v - 0.00001 and uvs[i].y <= max_v + 0.00001
		if absf(normals[i].x) < 0.1:
			phase_ok = phase_ok and absf(uvs[i].x - (instance.position.x + vertices[i].x)) < 0.00001
	for value: float in tangents:
		tangent_ok = tangent_ok and is_finite(value)
	var winding_ok := true
	for i: int in range(0, vertices.size(), 3):
		var cross := (vertices[i + 1] - vertices[i]).cross(vertices[i + 2] - vertices[i])
		winding_ok = winding_ok and cross.dot(normals[i]) < -0.000001
	_expect(uv_ok and phase_ok, "%s atlas row and metric U phase" % instance.name)
	_expect(tangent_ok and winding_ok, "%s finite tangents and outward clockwise faces" % instance.name)
	var bounds := instance.mesh.get_aabb()
	var expected_y := 1.05 if row == 0 else 2.25
	_expect(absf(bounds.size.x - 1.42) < 0.00001 and absf(instance.position.y - expected_y) < 0.00001, "%s placement and width" % instance.name)
	_expect(instance.material_override is ShaderMaterial, "%s trim shader assigned" % instance.name)

func _check_decal(decal: Decal) -> void:
	var wall_normal := decal.transform.basis.y
	_expect(wall_normal.is_equal_approx(Vector3.FORWARD * -1.0), "%s projects into +Z wall face" % decal.name)
	_expect(decal.position.z - decal.size.y * 0.5 < 0 and decal.position.z + decal.size.y * 0.5 < 0.03, "%s shallow projection straddles front face" % decal.name)
	_expect(decal.position.y - decal.size.z * 0.5 > 0 and decal.position.y + decal.size.z * 0.5 < 0.96, "%s below sill, above ground" % decal.name)
	_expect(decal.texture_albedo != null and decal.normal_fade > 0.8, "%s alpha texture and normal rejection" % decal.name)

func _check_atlas(name: String) -> void:
	var image := _read_source(name)
	_expect(not image.is_empty() and image.get_size() == Vector2i(1024, 512), "%s dimensions" % name)
	if image.is_empty():
		return
	var padding_ok := true
	var seam_ok := true
	for row: int in range(2):
		var first := row * 256 + 64
		var last := first + 127
		var wrap_sum := 0.0
		var adjacent_sum := 0.0
		for x: int in range(0, 1024, 17):
			for pad: int in range(64):
				padding_ok = padding_ok and image.get_pixel(x, first - 1 - pad).is_equal_approx(image.get_pixel(x, first))
				padding_ok = padding_ok and image.get_pixel(x, last + 1 + pad).is_equal_approx(image.get_pixel(x, last))
		for y: int in range(first, last + 1):
			wrap_sum += _difference(image.get_pixel(0, y), image.get_pixel(1023, y))
			for x: int in range(0, 1023, 17):
				adjacent_sum += _difference(image.get_pixel(x, y), image.get_pixel(x + 1, y))
		var ratio := wrap_sum / maxf(adjacent_sum / 61.0, 0.000001)
		print("%s row %d sampled U wrap/adjacent ratio: %.3f" % [name, row, ratio])
		seam_ok = seam_ok and ratio < 1.5
	_expect(padding_ok and seam_ok, "%s extruded margins and U seam gate" % name)
	# At the shader's maximum LOD, a 64-pixel margin remains four texels wide.
	# Each sampled UV and its bilinear neighbour must be inside its assigned row.
	var footprint_ok := true
	for level: int in range(5):
		var mip_height := 512.0 / pow(2.0, level)
		for row: int in range(2):
			var first_texel := floori(Details.atlas_v(row, 0) * mip_height - 0.5)
			var last_texel := floori(Details.atlas_v(row, 1) * mip_height - 0.5) + 1
			footprint_ok = footprint_ok and first_texel >= row * mip_height / 2.0
			footprint_ok = footprint_ok and last_texel < (row + 1) * mip_height / 2.0
	_expect(footprint_ok, "%s bilinear footprints stay in row through LOD 4" % name)

func _difference(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)

func _read_source(name: String) -> Image:
	var image := Image.new()
	var error := image.load_png_from_buffer(FileAccess.get_file_as_bytes(ASSETS + name))
	_expect(error == OK, "%s source PNG decoded" % name)
	var settings := ConfigFile.new()
	var loaded := settings.load(ASSETS + name + ".import")
	_expect(loaded == OK and settings.get_value("params", "mipmaps/generate", false)
		and settings.get_value("params", "detect_3d/compress_to", -1) == 0,
		"%s mip generation enabled and auto compression disabled" % name)
	return image

func _check_runoff() -> void:
	var image := _read_source("runoff_albedo.png")
	_expect(not image.is_empty() and image.get_format() == Image.FORMAT_RGBA8, "Runoff RGBA source")
	if image.is_empty():
		return
	var borders_clear := true
	for i: int in image.get_width():
		borders_clear = borders_clear and image.get_pixel(i, 0).a == 0.0
		borders_clear = borders_clear and image.get_pixel(i, 511).a == 0.0
		borders_clear = borders_clear and image.get_pixel(0, i).a == 0.0
		borders_clear = borders_clear and image.get_pixel(511, i).a == 0.0
	var max_alpha := 0.0
	for y: int in range(0, 512, 3):
		for x: int in range(0, 512, 3):
			max_alpha = maxf(max_alpha, image.get_pixel(x, y).a)
	_expect(borders_clear and max_alpha > 0.15 and max_alpha < 0.56, "Runoff has transparent borders and bounded nonzero stain")
