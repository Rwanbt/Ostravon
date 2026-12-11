extends SceneTree

var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _run() -> void:
	const ARCH := preload("res://systems/materials/architecture/material_architecture_reference.gd")
	_expect(ARCH.edge_mask(Vector2(-2.61, 1.65)) > 0.95, "Window edge worn")
	_expect(ARCH.edge_mask(Vector2(-1.06, 1.0)) > 0.95, "Door edge worn")
	_expect(ARCH.edge_mask(Vector2(0, 1.5)) == 0.0, "Internal module seam not worn")
	_expect(ARCH.edge_mask(Vector2(-4, 1.5)) == 1.0, "Exterior corner recognized")
	_expect(ARCH.edge_mask(Vector2(0, 2.99)) > 0.95, "Exposed top edge")
	_expect(ARCH.edge_mask(Vector2(3.4, 1.5)) == 0.0, "Intact surface far from edges")
	var image := ARCH.bake_mask()
	_expect(image != null and image.get_size() == ARCH.MASK_SIZE and image.has_mipmaps(), "Baked geometry mask with mips")
	var total_area := 0.0
	var boundaries: Array[Dictionary] = [{}, {}]
	for index in 2:
		var mesh := ARCH.module_mesh(index)
		_expect(mesh != null and mesh.get_surface_count() == 1, "Module has real geometry")
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		for i in range(0, vertices.size(), 3):
			var center := (vertices[i] + vertices[i + 1] + vertices[i + 2]) / 3.0
			for opening: Rect2 in ARCH.OPENINGS:
				_expect(not opening.has_point(Vector2(center.x, center.y)), "No triangle covers an opening")
			total_area += (vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i]).length() * 0.5
		for i in vertices.size():
			_expect(uv[i].is_equal_approx(Vector2(vertices[i].x, -vertices[i].y)), "Metric UV")
			if is_zero_approx(vertices[i].x):
				boundaries[index][vertices[i].y] = uv2[i]
	# Tessellations may differ along the seam, but shared endpoints and the
	# affine UV function agree everywhere, so there is no texture phase jump.
	_expect(boundaries[0][0.0] == boundaries[1][0.0] and boundaries[0][3.0] == boundaries[1][3.0], "Shared mask phase")
	_expect(is_equal_approx(total_area, 24.0 - 2.0 * 1.2 * 1.2 - 0.8 * 2.2), "Exact facade area minus openings")
	var catalog := MaterialCatalog.new()
	_expect(catalog.load_catalog() == OK, "Catalog available")
	_expect(ARCH.create_material(catalog, ImageTexture.create_from_image(image), NAN) == null, "Invalid wear rejected")
	var facade := ARCH.build(0.8)
	_expect(facade != null and facade.get_node("Module0").material_override == facade.get_node("Module1").material_override, "Shared visual resource")
	if facade != null:
		facade.free()
	print("Architecture: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed == 0 else 1)
