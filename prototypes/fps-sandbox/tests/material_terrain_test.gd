extends SceneTree

const Terrain = preload("res://systems/materials/terrain/material_terrain_reference.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	checks += 1
	failures += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _run() -> void:
	_test_weights()
	_test_patch_weights()
	_test_breakup()
	_test_material()
	var fixture: Node3D = Terrain.build()
	root.add_child(fixture)
	_test_geometry(fixture)
	_test_independent_builds(fixture)
	_test_textured(fixture)
	fixture.queue_free()
	await process_frame
	print("Material terrain: %d passed, %d failed." % [checks - failures, failures])
	quit(0 if failures == 0 else 1)


func _sample_weights(xz: Vector2) -> Vector4:
	return Terrain.weights(Vector3(xz.x, Terrain.height_at(xz), xz.y), Terrain.normal_at(xz), Terrain.paint_at(xz))


func _test_weights() -> void:
	_expect(Terrain.weights(Vector3(0, -2, 0), Vector3.UP, Vector4.ZERO).is_equal_approx(Vector4(0, 0, 1, 0)), "Low flat ground is sand")
	_expect(Terrain.weights(Vector3(0, 2, 0), Vector3.UP, Vector4.ZERO).is_equal_approx(Vector4(0, 0, 0, 1)), "High flat ground is grass")
	_expect(Terrain.weights(Vector3(0, 2, 0), Vector3.RIGHT, Vector4.ZERO).is_equal_approx(Vector4(0, 1, 0, 0)), "Steep ground is rock")
	_expect(Terrain.weights(Vector3(0, -2, 0), Vector3.UP, Vector4(1, 0, 0, 0)).is_equal_approx(Vector4(1, 0, 0, 0)), "Full paint overrides slope and altitude")
	_expect(Terrain.weights(Vector3(0, -2, 0), Vector3.UP, Vector4(0.25, 0, 0, 0)).is_equal_approx(Vector4(0.25, 0, 0.75, 0)), "Partial paint retains automatic coverage")
	_expect(Terrain.weights(Vector3.ZERO, Vector3.UP, Vector4(1, 1, 0, 0)).is_equal_approx(Vector4(0.5, 0.5, 0, 0)), "Overlapping paint normalized")
	var invalid: Array[Vector4] = [Vector4(NAN, 0, 0, 0), Vector4(-0.1, 0, 0, 0), Vector4(1.1, 0, 0, 0)]
	for paint: Vector4 in invalid:
		_expect(Terrain.weights(Vector3.ZERO, Vector3.UP, paint) == Vector4.ZERO, "Invalid paint rejected")
	_expect(Terrain.weights(Vector3(INF, 0, 0), Vector3.UP, Vector4.ZERO) == Vector4.ZERO, "Nonfinite position rejected")
	_expect(Terrain.weights(Vector3.ZERO, Vector3.ZERO, Vector4.ZERO) == Vector4.ZERO, "Zero normal rejected")
	_expect(Terrain.weights(Vector3.ZERO, Vector3(NAN, 0, 0), Vector4.ZERO) == Vector4.ZERO, "Nonfinite normal rejected")
	var normalized: bool = true
	var minimum: Vector4 = Vector4.ONE
	var maximum: Vector4 = Vector4.ZERO
	for z: int in range(-32, 33):
		for x: int in range(-32, 33):
			var w: Vector4 = _sample_weights(Vector2(x, z) * 0.25)
			normalized = normalized and w.is_finite() and absf(w.dot(Vector4.ONE) - 1.0) < 0.00001
			for channel: int in range(4):
				normalized = normalized and w[channel] >= -0.000001 and w[channel] <= 1.000001
				minimum[channel] = minf(minimum[channel], w[channel])
				maximum[channel] = maxf(maximum[channel], w[channel])
	_expect(normalized, "4225 sampled weight vectors normalized and bounded")
	for channel: int in range(4):
		_expect(maximum[channel] > 0.6 and minimum[channel] < 0.05, "Layer %d represented with visible transitions" % channel)
	var max_delta: float = 0.0
	for i: int in range(-32, 33):
		var along: float = i * 0.25
		max_delta = maxf(max_delta, _sample_weights(Vector2(-0.001, along)).distance_to(_sample_weights(Vector2(0.001, along))))
		max_delta = maxf(max_delta, _sample_weights(Vector2(along, -0.001)).distance_to(_sample_weights(Vector2(along, 0.001))))
	_expect(max_delta < 0.015, "Cross-axis weight continuity, max L2 delta %.6f over 2 mm" % max_delta)
	for xz: Vector2 in [Vector2(-3, -4), Vector2(0, 0), Vector2(4, 3)]:
		var offset: float = 0.001
		var dx: float = (Terrain.height_at(xz + Vector2(offset, 0)) - Terrain.height_at(xz - Vector2(offset, 0))) / (2.0 * offset)
		var dz: float = (Terrain.height_at(xz + Vector2(0, offset)) - Terrain.height_at(xz - Vector2(0, offset))) / (2.0 * offset)
		_expect(Terrain.normal_at(xz).distance_to(Vector3(-dx, 1, -dz).normalized()) < 0.001, "Analytic normal matches height gradient at %s" % xz)


func _test_patch_weights() -> void:
	var automatic := Vector4(0.4, 0.3, 0.2, 0.1)
	var noise := Vector4(0.1, 0.9, 0.4, 0.6)
	var changed := Terrain.patch_weights(automatic, Vector4.ZERO, noise, 0.8)
	_expect(changed.distance_to(automatic) > 0.1, "Patch modulation changes automatic transition")
	_expect(absf(changed.dot(Vector4.ONE) - 1.0) < 0.00001, "Patch weights normalized")
	_expect(Terrain.patch_weights(automatic, Vector4.ZERO, noise, 0.0).is_equal_approx(automatic), "Disabled modulation retains exact original weighting")
	var paint := Vector4(0.0, 0.0, 1.0, 0.0)
	_expect(Terrain.patch_weights(automatic, paint, noise, 1.0).is_equal_approx(paint), "Full painted layer unaffected")
	var partial := Vector4(0.5, 0.0, 0.0, 0.0)
	_expect(Terrain.patch_weights(automatic, partial, noise, 0.8).is_equal_approx(changed * 0.5 + partial), "Partial paint coverage preserved")
	_expect(Terrain.patch_weights(Vector4(1,0,0,0), Vector4.ZERO, noise, 1.0).is_equal_approx(Vector4(1,0,0,0)), "No phantom layers in pure regions")
	_expect(Terrain.patch_weights(automatic, Vector4.ZERO, noise, NAN) == Vector4.ZERO, "Invalid patch amplitude rejected")
	_expect(Terrain.patch_weights(Vector4.ZERO, Vector4.ZERO, noise, 1.0) == Vector4.ZERO, "Invalid automatic weights rejected")


func _test_breakup() -> void:
	var bounded := true
	var neutral := true
	var distant := true
	var max_delta := 0.0
	var minimum := 1.0
	var maximum := 1.0
	var sum := 0.0
	var sum_sq := 0.0
	var count := 0
	for z: int in range(-32, 33):
		for x: int in range(-32, 33):
			var p := Vector2(x, z) * 1.25
			var gain := Terrain.breakup_gain(p, 0.01, 1.0)
			bounded = bounded and gain >= 0.58 - 0.00001 and gain <= 1.42 + 0.00001
			neutral = neutral and Terrain.breakup_gain(p, 0.01, 0.0) == 1.0
			distant = distant and Terrain.breakup_gain(p, 8.0, 1.0) == 1.0
			minimum = minf(minimum, gain)
			maximum = maxf(maximum, gain)
			sum += gain
			sum_sq += gain * gain
			count += 1
			max_delta = maxf(max_delta, absf(Terrain.breakup_gain(p + Vector2(0.001, 0), 0.01, 1.0) - gain))
	var stddev := sqrt(maxf(0.0, sum_sq / count - pow(sum / count, 2.0)))
	_expect(bounded, "Macro breakup gain bounded across 4225 world points")
	_expect(neutral, "Disabled breakup is exactly neutral")
	_expect(distant, "Both breakup bands fade to neutral at large footprints")
	_expect(maximum - minimum > 0.45 and stddev > 0.07, "Homogeneous material receives substantial macro contrast: range %.3f, std %.3f" % [maximum - minimum, stddev])
	_expect(max_delta < 0.002, "World-coordinate continuity: max gain delta %.6f over 1 mm" % max_delta)
	for scale_m: float in [2.0, 8.0, 64.0]:
		_expect(Terrain.breakup_gain(Vector2(-17, 8), scale_m, 0.9, scale_m) == 1.0, "Derivative fade scales with macro size")
	_expect(Terrain.breakup_gain(Vector2.ZERO, -0.01, 1.0) == 0.0 and Terrain.breakup_gain(Vector2.ZERO, 0.01, NAN) == 0.0, "Invalid footprint or strength rejected")
	_expect(Terrain.breakup_gain(Vector2.ZERO, 0.01, 0.5, 1.0) == 0.0, "Invalid breakup scale rejected")
	var material := ShaderMaterial.new()
	material.shader = Terrain.TEXTURED_SHADER
	_expect(Terrain.set_breakup(material, 0.8, 12.0), "Opt-in breakup setter accepted")
	_expect(not Terrain.set_breakup(material, 0.4, INF) and not Terrain.set_breakup(material, -0.1), "Invalid breakup parameters rejected")
	_expect(is_equal_approx(float(material.get_shader_parameter("breakup_strength")), 0.8) and is_equal_approx(float(material.get_shader_parameter("breakup_scale_m")), 12.0), "Invalid values preserve both breakup settings")
	_expect(not Terrain.set_breakup(Terrain.create_material(), 0.8), "Procedural terrain unaffected")
	# Check the actual shader source contract, not just the CPU equation.
	var shader_code := Terrain.TEXTURED_SHADER.code
	_expect(shader_code.count("textureGrad(") == 12, "Unchanged maximum twelve textureGrad fetches")
	_expect(shader_code.contains("uniform bool terrain_sparse_layers=false;") and shader_code.count("if (!terrain_sparse_layers || weights.")==4,"Exact-zero sampling is opt-in and guards all four layers")
	_expect(shader_code.contains("color *= breakup_gain(p, footprint);") and shader_code.contains("if (breakup_strength > 0.0)"), "Optional gain applied only to blended albedo")


func _test_material() -> void:
	var material: ShaderMaterial = Terrain.create_material(0.35, 0.22)
	_expect(material != null and material.shader == Terrain.TERRAIN_SHADER, "Adapter uses terrain shader")
	_expect(material.get_shader_parameter("slope_range") == Terrain.SLOPE_RANGE, "Shared slope thresholds")
	_expect(material.get_shader_parameter("sand_range") == Terrain.SAND_RANGE, "Shared altitude thresholds")
	_expect(material.get_shader_parameter("grass_range") == Terrain.GRASS_RANGE, "Shared vegetation thresholds")
	_expect(is_equal_approx(float(material.get_shader_parameter("wetness")), 0.35), "Initial wetness applied")
	_expect(is_equal_approx(float(material.get_shader_parameter("macro_strength")), 0.22), "Initial macro strength applied")
	_expect(Terrain.set_macro_strength(material, 0.0), "Macro color modulation can be disabled")
	_expect(not Terrain.set_macro_strength(material, INF) and not Terrain.set_macro_strength(material, -0.1), "Invalid macro strength rejected")
	_expect(float(material.get_shader_parameter("macro_strength")) == 0.0, "Rejected macro strength leaves shader unchanged")
	_expect(Terrain.build(NAN) == null and Terrain.build(0.0, 1.01) == null, "Invalid fixture options rejected")
	_expect(Terrain.set_wetness(material, 1.0), "Wet endpoint accepted")
	_expect(Terrain.set_wetness(material, 0.0), "Dry endpoint accepted")
	for bad: float in [-0.01, 1.01, NAN, INF]:
		_expect(Terrain.create_material(bad) == null and not Terrain.set_wetness(material, bad), "Invalid wetness rejected")
	_expect(float(material.get_shader_parameter("wetness")) == 0.0, "Rejected values leave shader unchanged")
	_expect(not Terrain.set_wetness(ShaderMaterial.new(), 0.5), "Unrelated shader rejected")
	_expect(not Terrain.set_wetness(null, 0.5), "Null material rejected")


func _test_independent_builds(dry: Node3D) -> void:
	var wet: Node3D = Terrain.build(0.65, 0.0)
	var dry_material: ShaderMaterial = (dry.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	var wet_material: ShaderMaterial = (wet.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	_expect(dry_material != wet_material, "A/B fixtures own separate materials")
	_expect(is_equal_approx(float(wet_material.get_shader_parameter("wetness")), 0.65) and float(wet_material.get_shader_parameter("macro_strength")) == 0.0, "Wet fixture options applied")
	_expect(float(dry_material.get_shader_parameter("wetness")) == 0.0 and is_equal_approx(float(dry_material.get_shader_parameter("macro_strength")), 0.14), "Dry fixture unchanged by wet build")
	wet.free()


func _test_textured(procedural: Node3D) -> void:
	_expect(Terrain.build_textured(INF) == null and Terrain.build_textured(0.0, -0.1) == null, "Invalid textured fixture options rejected")
	var catalog := MaterialCatalog.new()
	_expect(catalog.load_catalog() == OK, "Textured terrain catalog available")
	_expect(Terrain._load_original_layer(catalog, &"technical_polymer") == null, "Native material cannot substitute for an original terrain layer")
	_expect(Terrain._load_original_layer(catalog, &"missing_terrain") == null, "Unknown terrain layer refused")
	var pending_entry: Dictionary = catalog.entry(&"soil_dry")
	pending_entry["visual_kind"] = "pending"
	pending_entry.erase("recipe")
	pending_entry.erase("relief_m")
	var pending := MaterialCatalog.new()
	_expect(pending.load_data({"schema_version": 2, "materials": [pending_entry]}) == OK, "Pending terrain catalog fixture valid")
	_expect(Terrain._load_original_layer(pending, &"soil_dry") == null, "Pending catalog entry refused even when source maps exist")
	var fixture: Node3D = Terrain.build_textured(0.65, 0.22)
	if OS.get_cmdline_user_args().has("--require-missing-textured"):
		_expect(fixture == null, "Incomplete original maps fail closed without procedural or CC0 fallback")
		if fixture != null:
			fixture.free()
		return
	if fixture == null:
		var unavailable: bool = false
		for id: StringName in Terrain.TERRAIN_LAYERS:
			var prefix: String = (MaterialVisuals.LIBRARY % id).get_base_dir() + "/"
			unavailable = unavailable or catalog.entry(id).get("visual_kind") != "original"
			unavailable = unavailable or not ResourceLoader.exists(prefix + "material.tres")
			for map_name: String in Terrain.MAP_NAMES:
				unavailable = unavailable or not ResourceLoader.exists(prefix + map_name + ".png", "Texture2D")
		_expect(unavailable and not OS.get_cmdline_user_args().has("--require-textured"), "Optional textured variant fails closed when originals are unavailable")
		return
	_expect(fixture.get_child_count() == 4, "Textured terrain shares four-chunk fixture")
	var material := (fixture.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	_expect(material.shader == Terrain.TEXTURED_SHADER, "Textured adapter binds the dedicated shader")
	_expect(float(material.get_shader_parameter("patch_strength")) == 0.0, "Patch modulation opt-in")
	_expect(float(material.get_shader_parameter("breakup_strength")) == 0.0 and float(material.get_shader_parameter("breakup_scale_m")) == 8.0, "Macro breakup defaults unchanged")
	_expect(Terrain.set_patch_strength(material, 0.7), "Patch modulation setter accepted")
	_expect(not Terrain.set_patch_strength(material, 1.1) and not Terrain.set_patch_strength(material, NAN), "Invalid patch strength rejected")
	_expect(is_equal_approx(float(material.get_shader_parameter("patch_strength")), 0.7), "Invalid patch strength leaves previous value")
	_expect(is_equal_approx(float(material.get_shader_parameter("wetness")), 0.65), "Textured wetness applied")
	_expect(is_equal_approx(float(material.get_shader_parameter("macro_strength")), 0.22), "Textured macro strength applied")
	_expect(Terrain.set_wetness(material, 0.3) and Terrain.set_macro_strength(material, 0.0), "Textured material supports shared setters")
	_expect(not Terrain.set_wetness(material, NAN) and not Terrain.set_macro_strength(material, INF), "Textured invalid setters refused")
	_expect(is_equal_approx(float(material.get_shader_parameter("wetness")), 0.3) and float(material.get_shader_parameter("macro_strength")) == 0.0, "Textured setters preserve last valid values")
	_test_textured_maps(catalog, material)
	var geometry_matches: bool = true
	for index: int in range(fixture.get_child_count()):
		var candidate := fixture.get_child(index) as MeshInstance3D
		var original := procedural.get_child(index) as MeshInstance3D
		geometry_matches = geometry_matches and candidate.position == original.position \
			and candidate.mesh.surface_get_arrays(0) == original.mesh.surface_get_arrays(0) \
			and candidate.material_override == material
	_expect(geometry_matches, "Textured and procedural geometry, masks and normals identical; one shared textured material")
	fixture.free()


func _test_textured_maps(catalog: MaterialCatalog, material: ShaderMaterial) -> void:
	var scales: Vector4 = material.get_shader_parameter("tile_scales")
	var normals: Vector4 = material.get_shader_parameter("normal_strengths")
	var roughness: Vector4 = material.get_shader_parameter("roughness_factors")
	var metallic: Vector4 = material.get_shader_parameter("metallic_factors")
	for index: int in range(Terrain.TERRAIN_LAYERS.size()):
		var id: StringName = Terrain.TERRAIN_LAYERS[index]
		var layer: String = Terrain.LAYER_NAMES[index]
		var master := MaterialVisuals.load_master(catalog, id) as ORMMaterial3D
		var maps_match: bool = master != null
		if master != null:
			maps_match = material.get_shader_parameter(layer + "_albedo") == master.albedo_texture \
				and material.get_shader_parameter(layer + "_normal") == master.normal_texture \
				and material.get_shader_parameter(layer + "_orm") == master.orm_texture \
				and master.albedo_texture.resource_path.begins_with("res://assets/materials/library/%s/" % id)
			_expect(is_equal_approx(normals[index], master.normal_scale) and is_equal_approx(roughness[index], master.roughness) \
				and is_equal_approx(metallic[index], master.metallic), "Authored PBR factors bound: %s" % id)
		_expect(maps_match, "Exact original albedo, normal and ORM bound: %s" % id)
		_expect(is_equal_approx(scales[index] * float(catalog.entry(id)["tile_meters"]), 1.0), "Metric UV repeat: %s" % id)


func _test_geometry(fixture: Node3D) -> void:
	_expect(fixture.get_child_count() == 4 and fixture.get_meta(&"visual_only") == true, "Four visual-only chunks")
	var shared: Material = (fixture.get_child(0) as MeshInstance3D).material_override
	var shared_material: bool = true
	var vertices: int = 0
	var triangles: int = 0
	var border_count: int = 0
	var max_position_error: float = 0.0
	var max_normal_error: float = 0.0
	var max_paint_error: float = 0.0
	var max_weight_error: float = 0.0
	var min_height: float = INF
	var max_height: float = -INF
	var all_valid: bool = true
	var samples: Dictionary[Vector2, Array] = {}
	for child: Node in fixture.get_children():
		var chunk := child as MeshInstance3D
		shared_material = shared_material and chunk.material_override == shared
		var arrays: Array = chunk.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		vertices += points.size()
		triangles += indices.size() / 3
		for i: int in range(0, indices.size(), 3):
			var a: Vector3 = points[indices[i]]
			var b: Vector3 = points[indices[i + 1]]
			var c: Vector3 = points[indices[i + 2]]
			all_valid = all_valid and (b - a).cross(c - a).y < 0.0
		for i: int in range(points.size()):
			var world: Vector3 = chunk.global_transform * points[i]
			min_height = minf(min_height, world.y)
			max_height = maxf(max_height, world.y)
			var xz := Vector2(world.x, world.z)
			var normal: Vector3 = normals[i]
			var color: Color = colors[i]
			var paint := Vector4(color.r, color.g, color.b, color.a)
			var weight: Vector4 = Terrain.weights(world, normal, paint)
			all_valid = all_valid and world.is_finite() and absf(normal.length() - 1.0) < 0.001
			if samples.has(xz):
				var first: Array = samples[xz]
				border_count += 1
				max_position_error = maxf(max_position_error, world.distance_to(first[0]))
				max_normal_error = maxf(max_normal_error, normal.distance_to(first[1]))
				max_paint_error = maxf(max_paint_error, paint.distance_to(first[2]))
				max_weight_error = maxf(max_weight_error, weight.distance_to(first[3]))
			else:
				samples[xz] = [world, normal, paint, weight]
	_expect(shared_material, "Single shared material across chunks")
	_expect(vertices == 4356 and triangles == 8192 and samples.size() == 4225, "Metric grid topology: %d vertices, %d triangles, %d unique points" % [vertices, triangles, samples.size()])
	_expect(all_valid, "Finite geometry, unit normals and upward clockwise winding")
	_expect(border_count == 131, "All duplicate boundary vertices compared: %d" % border_count)
	_expect(max_position_error < 0.000001 and max_normal_error < 0.000001, "Border position/normal errors %.8f / %.8f" % [max_position_error, max_normal_error])
	_expect(max_paint_error < 0.000001 and max_weight_error < 0.000001, "Border mask/weight errors %.8f / %.8f" % [max_paint_error, max_weight_error])
	_expect(samples.has(Vector2(-8, -8)) and samples.has(Vector2(8, 8)), "Exact 16 m bounds across negative coordinates")
	_expect(min_height >= -3.2 and max_height <= 3.2 and max_height - min_height > 3.0, "Terrain elevation bounds %.3f to %.3f m" % [min_height, max_height])
