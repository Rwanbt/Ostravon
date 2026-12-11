extends SceneTree

const DNA = preload("res://systems/character/human_dna.gd")
const Catalog = preload("res://systems/character/anatomy/human_catalog.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const SkinStyle = preload("res://systems/character/surface/human_skin_style.gd")
const HairStyle = preload("res://systems/character/groom/data/human_hair_style.gd")
const HairRoots = preload("res://systems/character/groom/legacy/hair_roots.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const LAB: PackedScene = preload("res://labs/character_lab/character_lab.tscn")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	_test_dna()
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	await process_frame
	_test_asset(model)
	model.queue_free()
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	_expect(lab.get("_sliders").size() == DNA.PARAMETERS.size(), "Lab exposes every control")
	var sliders: Dictionary = lab.get("_sliders")
	(sliders["weight"] as HSlider).value = 0.6
	(sliders["nose_width"] as HSlider).value = -0.5
	var dna: RefCounted = lab.get("_dna")
	_expect(is_equal_approx(dna.morphs["weight"], 0.6), "Body control connected")
	_expect(is_equal_approx(dna.morphs["nose_width"], -0.5), "Face control connected")
	lab.call("_select_group", 3)
	var rows: Dictionary = lab.get("_rows")
	_expect(rows["eye_size_l"].visible and not rows["weight"].visible, "Face category filtering")
	(sliders["eye_size_l"] as HSlider).value = 0.4
	_expect(is_equal_approx(dna.morphs["eye_size_r"], 0.4), "Linked bilateral morph")
	(lab.get("_symmetry") as CheckButton).button_pressed = false
	(sliders["eye_size_l"] as HSlider).value = -0.3
	_expect(is_equal_approx(dna.morphs["eye_size_r"], 0.4) and
		is_equal_approx(dna.morphs["eye_size_l"], -0.3), "Independent left and right eyes")
	(lab.get("_search") as LineEdit).text = "corner"
	lab.call("_filter_controls")
	_expect(rows["eye_inner_corner_l"].visible and not rows["eye_size_l"].visible, "Regional search")
	lab.call("_select_group", 9)
	var style_rows: Dictionary = lab.get("_style_rows")
	_expect(style_rows["iris_l"].visible and not rows["eye_size_l"].visible, "Appearance category")
	lab.call("_change_style_color", Color("#426b9a"), "iris_l")
	lab.call("_change_style_color", Color("#89552d"), "iris_r")
	_expect(dna.face.colors["iris_l"] != dna.face.colors["iris_r"], "Independent iris colors")
	lab.call("_change_style_value", 1.1, "iris_scale_l")
	_expect(is_equal_approx(dna.face.values["iris_scale_l"], 1.1) and
		is_equal_approx(dna.face.values["iris_scale_r"], 1.0), "Independent iris size")
	lab.call("_select_group", 10)
	_expect(rows["asym_nose_bridge"].visible and not rows["nose_width"].visible, "Central asymmetry region")
	(sliders["asym_nose_bridge"] as HSlider).value = -0.35
	_expect(is_equal_approx(dna.morphs["asym_nose_bridge"], -0.35), "Central asymmetric deformation")
	lab.call("_select_group", 11)
	_expect(style_rows["lip_color"].visible and not style_rows["scar_strength"].visible, "Skin category")
	lab.call("_change_style_color", Color("#aa7766"), "lip_color")
	lab.call("_change_style_value", 0.7, "lip_tint")
	_expect(dna.surface.colors["lip_color"] == Color("#aa7766"), "Independent lip color")
	_expect(is_equal_approx(dna.surface.values["lip_tint"], 0.7), "Lip intensity")
	lab.call("_select_group", 12)
	_expect(style_rows["scar_strength"].visible and not style_rows["lip_color"].visible, "Marks category")
	lab.call("_change_style_value", 0.8, "scar_strength")
	lab.call("_change_style_value", -120.0, "scar_angle")
	_expect(is_equal_approx(dna.surface.values["scar_angle"], -120.0), "Scar orientation")
	_expect(is_equal_approx(dna.surface.values["scar_strength"], 0.8), "Scar visibility")
	lab.call("_select_group", 13)
	_expect(style_rows["hair_density"].visible and not style_rows["beard_density"].visible, "Hair region")
	lab.call("_change_style_value", 0.4, "hair_density")
	lab.call("_change_style_value", 0.05, "hair_length")
	lab.call("_refresh_hair")
	var appearance: RefCounted = lab.get("_appearance")
	var hair: RefCounted = appearance.get("_hair")
	_expect(hair.stats[0]["roots"] > 0 and hair.stats[1]["roots"] == 0, "Independent scalp geometry")
	lab.call("_select_group", 14)
	_expect(style_rows["beard_density"].visible and not style_rows["hair_density"].visible, "Beard region")
	lab.call("_change_style_value", 0.5, "beard_density")
	lab.call("_select_group", 15)
	_expect(style_rows["moustache_density"].visible and not style_rows["beard_density"].visible, "Moustache region")
	lab.call("_change_style_value", 0.5, "moustache_density")
	lab.call("_refresh_hair")
	_expect(hair.stats[1]["roots"] > 0 and hair.stats[2]["roots"] > 0, "Independent facial hair geometry")
	_test_hair(hair, dna)
	lab.call("_save")
	lab.call("_reset")
	lab.call("_load")
	var loaded: RefCounted = lab.get("_dna")
	_expect(loaded.to_dictionary() == dna.to_dictionary(), "Lab save and load round trip")
	lab.queue_free()
	await process_frame
	print("Human foundation: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _test_dna() -> void:
	var dna: RefCounted = DNA.new()
	_expect(dna.set_morph("weight", 0.75), "Valid continuous value")
	_expect(dna.set_morph("nose_width", -0.3), "Independent face value")
	_expect(not dna.set_morph("height", 2.0), "Reject out-of-range value")
	_expect(not dna.set_morph("height", NAN), "Reject NaN")
	_expect(not dna.set_morph("height", INF), "Reject infinity")
	_expect(not dna.set_morph("unknown", 0.5), "Reject unknown parameter")
	_expect(not dna.set_morph("head_shape_round", -0.5), "Reject negative one-sided shape")
	dna.skin = Color("#805344")
	dna.face.colors["iris_l"] = Color("#446699")
	dna.face.set_value("pupil_scale_r", 1.25)
	dna.surface.set_value("freckles", 0.6)
	dna.surface.colors["lip_color"] = Color("#985544")
	var wire: String = JSON.stringify(dna.to_dictionary())
	var restored: RefCounted = DNA.from_dictionary(JSON.parse_string(wire))
	_expect(restored != null, "JSON round trip")
	if restored != null:
		_expect(restored.to_dictionary() == dna.to_dictionary(), "Canonical values preserved")
	var legacy: Dictionary = {"schema_version": 1, "morphs": {}, "skin": "805344"}
	for parameter: String in Catalog.V1_PARAMETERS:
		legacy["morphs"][parameter] = dna.morphs[parameter]
	var migrated: RefCounted = DNA.from_dictionary(legacy)
	_expect(migrated != null, "Migrate v1 record")
	if migrated != null:
		_expect(is_equal_approx(migrated.morphs["weight"], 0.75) and
			is_zero_approx(migrated.morphs["eye_size_l"]), "Preserve v1 values and default new parameters")
	var v2: Dictionary = JSON.parse_string(wire)
	v2["schema_version"] = 2
	v2.erase("face")
	v2.erase("surface")
	v2.erase("hair")
	for parameter: String in DNA.PARAMETERS:
		if not Catalog.V2_PARAMETERS.has(parameter):
			v2["morphs"].erase(parameter)
	var migrated_v2: RefCounted = DNA.from_dictionary(v2)
	_expect(migrated_v2 != null, "Migrate v2 morphology record")
	if migrated_v2 != null:
		_expect(migrated_v2.face.colors["iris_l"] != dna.face.colors["iris_l"],
			"Migration initializes independent face styles")
		_expect(is_zero_approx(migrated_v2.morphs["asym_nose_bridge"]),
			"Migration initializes central asymmetry")
	var v3: Dictionary = JSON.parse_string(wire)
	v3["schema_version"] = 3
	v3.erase("surface")
	v3.erase("hair")
	var migrated_v3: RefCounted = DNA.from_dictionary(v3)
	_expect(migrated_v3 != null, "Migrate v3 face record")
	if migrated_v3 != null:
		_expect(migrated_v3.face.colors["iris_l"] == dna.face.colors["iris_l"], "Preserve v3 iris")
		_expect(is_zero_approx(migrated_v3.surface.values["freckles"]), "Initialize v4 details")
	for key: String in SkinStyle.RANGES:
		var limits: Vector3 = SkinStyle.RANGES[key]
		_expect(not dna.surface.set_value(key, limits.y + 1.0), "Reject out-of-range skin parameter " + key)
		_expect(not dna.surface.set_value(key, NAN), "Reject NaN skin parameter " + key)
	var v4: Dictionary = JSON.parse_string(wire)
	v4["schema_version"] = 4
	v4.erase("hair")
	var migrated_v4: RefCounted = DNA.from_dictionary(v4)
	_expect(migrated_v4 != null, "Migrate v4")
	if migrated_v4 != null:
		_expect(is_equal_approx(migrated_v4.surface.values["freckles"], dna.surface.values["freckles"]), "Preserve v4 skin")
		_expect(is_zero_approx(migrated_v4.hair.values["hair_density"]), "Old characters remain bald")
	for key: String in HairStyle.RANGES:
		var limits: Vector3 = HairStyle.RANGES[key]
		_expect(not dna.hair.set_value(key, limits.y + 1.0), "Reject hair parameter " + key)
		_expect(not dna.hair.set_value(key, NAN), "Reject NaN hair parameter " + key)
	var malformed: Dictionary = JSON.parse_string(wire)
	malformed["schema_version"] = 99
	_expect(DNA.from_dictionary(malformed) == null, "Reject unknown version")
	malformed = JSON.parse_string(wire)
	malformed["morphs"]["weight"] = "0.5"
	_expect(DNA.from_dictionary(malformed) == null, "Reject strings")
	malformed = JSON.parse_string(wire)
	malformed["morphs"].erase("height")
	_expect(DNA.from_dictionary(malformed) == null, "Reject missing parameter")
	malformed = JSON.parse_string(wire)
	malformed["skin"] = "not-a-color"
	_expect(DNA.from_dictionary(malformed) == null, "Reject malformed color")
	malformed = JSON.parse_string(wire)
	malformed["face"]["iris_l"] = "not-a-color"
	_expect(DNA.from_dictionary(malformed) == null, "Reject malformed iris color")
	malformed = JSON.parse_string(wire)
	malformed["face"]["iris_scale_l"] = 9.0
	_expect(DNA.from_dictionary(malformed) == null, "Reject invalid iris size")
	malformed = JSON.parse_string(wire)
	malformed["surface"]["scar_width"] = 100.0
	_expect(DNA.from_dictionary(malformed) == null, "Reject invalid scar width")
	malformed = JSON.parse_string(wire)
	malformed["surface"]["lip_color"] = "broken"
	_expect(DNA.from_dictionary(malformed) == null, "Reject invalid lip color")
	malformed = JSON.parse_string(wire)
	malformed["hair"]["data"]["hair_density"] = 2.0
	_expect(DNA.from_dictionary(malformed) == null, "Reject invalid hair density")
	malformed = JSON.parse_string(wire)
	malformed["hair"]["data"]["hair_color"] = "broken"
	_expect(DNA.from_dictionary(malformed) == null, "Reject invalid hair color")


func _test_hair(hair: RefCounted, dna: RefCounted) -> void:
	var roots: RefCounted = HairRoots.shared()
	_expect(roots != null, "Root data loads and matches manifest")
	if roots == null:
		return
	_expect(roots.blocks.size() == 294 and roots.base_positions.size() == 3560, "All root morph blocks")
	var neutral: Dictionary = roots.deform(DNA.new().morphs)
	var shaped: Dictionary = roots.deform({"head_width": 0.5, "head_height": 0.4, "chin_width": -0.5})
	_expect(not shaped.is_empty(), "Decode mixed root morphs")
	if not shaped.is_empty():
		_expect(neutral["positions"] != shaped["positions"], "Roots follow anatomical morphs")
	var nodes: Array = hair.get("_nodes")
	for i: int in 3:
		var mesh: ArrayMesh = nodes[i].mesh
		_expect(mesh != null and mesh.get_surface_count() == 1, "Real generated hair mesh")
		if mesh != null:
			var arrays: Array = mesh.surface_get_arrays(0)
			_expect(arrays[Mesh.ARRAY_VERTEX].size() == hair.stats[i]["roots"] * 4 * (hair.stats[i]["segments"]+1), "Bounded card vertex budget")
			_expect(arrays[Mesh.ARRAY_INDEX].size() == hair.stats[i]["triangles"] * 3, "Triangle statistics")
			var valid: bool = true
			for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				if not vertex.is_finite():
					valid = false
					break
			_expect(valid, "Finite generated geometry")
	var first: ArrayMesh = nodes[0].mesh
	var first_vertices: PackedVector3Array = first.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	dna.hair.colors["hair_color"] = Color("#675544")
	_expect(hair.apply(dna.groom,dna.morphs) and nodes[0].mesh == first, "Color changes do not regenerate mesh")
	dna.hair.set_value("hair_length", 0.12)
	_expect(hair.apply(dna.groom,dna.morphs) and nodes[0].mesh != first, "Length regenerates geometry")
	var longer: ArrayMesh = nodes[0].mesh
	_expect(longer.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] != first_vertices, "Length changes real vertices")
	dna.hair.set_value("hair_length", 0.05)
	_expect(hair.apply(dna.groom,dna.morphs), "Rebuild original length")
	_expect(nodes[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == first_vertices, "Deterministic mesh regeneration")
	dna.hair.set_value("hair_density", 0)
	_expect(hair.apply(dna.groom,dna.morphs) and nodes[0].mesh == null and nodes[1].mesh != null, "Bald does not remove beard")
	dna.hair.set_value("hair_density", 0.4)
	_expect(hair.apply(dna.groom,dna.morphs), "Restore scalp")
	print("Hair preview geometry: ", hair.stats, " last build us=", hair.last_build_usec)


func _test_asset(model: Node3D) -> void:
	var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	_expect(meshes.size() == 5, "One body and four facial part meshes")
	_expect(skeletons.size() == 1, "One skeleton")
	if meshes.size() != 5 or skeletons.size() != 1:
		return
	var body: MeshInstance3D = model.find_child("HumanBody", true, false) as MeshInstance3D
	_expect(body != null, "Named body mesh")
	if body == null:
		return
	var rig: Skeleton3D = skeletons[0] as Skeleton3D
	_expect(rig.get_bone_count() == 53, "Candidate skeleton has 53 bones")
	_expect(body.skin != null, "Skin bindings imported")
	var expected_shapes: int = 0
	for parameter: String in DNA.PARAMETERS:
		expected_shapes += 1 if Catalog.META[parameter]["one_sided"] else 2
	_expect(body.mesh.get_blend_shape_count() == expected_shapes, "All morphs imported")
	var vertices: PackedVector3Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var world_bounds := AABB(body.global_transform * vertices[0], Vector3.ZERO)
	for vertex: Vector3 in vertices:
		world_bounds = world_bounds.expand(body.global_transform * vertex)
	print("Body bounds: ", world_bounds)
	_expect(absf(world_bounds.position.y) < 0.05, "Body grounded")
	_expect(world_bounds.size.y > 1.4 and world_bounds.size.y < 2.1, "Human scale in metres")
	var surface: Array = body.mesh.surface_get_arrays(0)
	var weights: PackedFloat32Array = surface[Mesh.ARRAY_WEIGHTS]
	var influences: int = weights.size() / vertices.size()
	var normalized := influences == 4 or influences == 8
	if normalized:
		for index: int in range(0, weights.size(), influences):
			var total: float = 0.0
			for offset: int in influences:
				total += weights[index + offset]
			if absf(total - 1.0) > 0.001:
				normalized = false
				break
	_expect(normalized, "Every exported vertex has normalized skin weights")
	var arrays: Array = (body.mesh as ArrayMesh).surface_get_blend_shape_arrays(0)
	_expect(arrays.size() == expected_shapes, "All morph geometry buffers imported")
	for index: int in arrays.size():
		var shape: PackedVector3Array = arrays[index][Mesh.ARRAY_VERTEX]
		_expect(shape.size() == vertices.size(), "Stable morph topology")
		var displacement: float = 0.0
		for vertex_index: int in shape.size():
			var delta: Vector3 = shape[vertex_index]
			if body.mesh.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
				delta -= vertices[vertex_index]
			displacement = maxf(displacement, delta.length())
		_expect(displacement > 0.0001, "Real geometry displacement: " + str(index))
		_expect(is_zero_approx(body.get_blend_shape_value(index)), "Neutral morph default")
	var appearance: RefCounted = Appearance.new()
	_expect(appearance.bind_model(model), "Bind imported body and facial parts")
	_test_face_parts(model, appearance)
	var dna: RefCounted = DNA.new()
	var second: Node3D = MODEL.instantiate()
	root.add_child(second)
	var second_body: MeshInstance3D = second.find_child("HumanBody", true, false) as MeshInstance3D
	var base_material: Material = second_body.get_active_material(0)
	for parameter: String in DNA.PARAMETERS:
		var low: int = body.find_blend_shape_by_name(parameter + "_min")
		var high: int = body.find_blend_shape_by_name(parameter + "_max")
		var one_sided: bool = Catalog.META[parameter]["one_sided"]
		_expect(high >= 0 and (low < 0 if one_sided else low >= 0), "Expected morph names: " + parameter)
		if not one_sided:
			dna.set_morph(parameter, -0.25)
			_expect(appearance.apply_morph(parameter, -0.25), "Apply negative: " + parameter)
			_expect(is_equal_approx(body.get_blend_shape_value(low), 0.25) and
				is_zero_approx(body.get_blend_shape_value(high)), "Negative interpolation: " + parameter)
		dna.set_morph(parameter, 0.7)
		_expect(appearance.apply_morph(parameter, 0.7), "Apply positive: " + parameter)
		_expect((low < 0 or is_zero_approx(body.get_blend_shape_value(low))) and
			is_equal_approx(body.get_blend_shape_value(high), 0.7), "Positive interpolation: " + parameter)
	for parameter: String in DNA.PARAMETERS:
		var high: int = body.find_blend_shape_by_name(parameter + "_max")
		_expect(is_equal_approx(body.get_blend_shape_value(high), 0.7),
			"Simultaneous independent morph: " + parameter)
	dna.skin = Color("#805344")
	_expect(appearance.apply(dna), "Apply tint")
	var skin: ShaderMaterial = body.get_active_material(0) as ShaderMaterial
	_expect(skin != null, "Parametric PBR shader installed")
	if skin != null:
		_expect(skin.get_shader_parameter("skin_tone") == dna.skin, "Tint applied relative to diffuse reference")
		for key: String in SkinStyle.RANGES:
			var bounds: Vector3 = SkinStyle.RANGES[key]
			var value: float = lerpf(bounds.x, bounds.y, 0.65)
			dna.surface.set_value(key, value)
			_expect(appearance.apply_skin(dna), "Apply skin parameter " + key)
			_expect(is_equal_approx(skin.get_shader_parameter(key), value), "Shader parameter " + key)
		for key: String in SkinStyle.COLORS:
			dna.surface.colors[key] = Color("#995544")
			appearance.apply_skin(dna)
			_expect(skin.get_shader_parameter(key) == dna.surface.colors[key], "Shader color " + key)
		for key: String in ["regions", "details", "pore_normal", "wrinkle_normal"]:
			_expect(skin.get_shader_parameter(key) is Texture2D, "Bound detail map " + key)
	_expect(body.get_active_material(0) != base_material, "Per-character material isolation")
	_expect(second_body.get_active_material(0) == base_material, "Second character material untouched")
	second.queue_free()


func _test_face_parts(model: Node3D, appearance: RefCounted) -> void:
	var dna: RefCounted = DNA.new()
	for name: String in Appearance.PART_NAMES:
		var part: MeshInstance3D = model.find_child(name, true, false) as MeshInstance3D
		_expect(part != null, "Named face part: " + name)
		if part != null:
			_test_part_geometry(part)
	for pair: Array in [["HumanEyes", "eye_spacing_l"], ["HumanBrows", "brow_height"],
			["HumanLashes", "eye_opening_middle_l"], ["HumanTeeth", "mouth_width"]]:
		var part: MeshInstance3D = model.find_child(pair[0], true, false) as MeshInstance3D
		_expect(part != null and part.skin != null, "Fitted and skinned part: " + pair[0])
		if part == null:
			continue
		var index: int = part.find_blend_shape_by_name(pair[1] + "_max")
		_expect(index >= 0, "Fitting target exists: " + pair[0])
		dna.set_morph(pair[1], 0.4)
		_expect(appearance.apply(dna), "Apply part fitting")
		if index >= 0:
			_expect(is_equal_approx(part.get_blend_shape_value(index), 0.4), "Part follows face slider")
	var eyes: MeshInstance3D = model.find_child("HumanEyes", true, false) as MeshInstance3D
	var body: MeshInstance3D = model.find_child("HumanBody", true, false) as MeshInstance3D
	_expect((body.get_active_material(0) as ShaderMaterial).get_shader_parameter("skin_texture") != null, "CC0 diffuse skin imported")
	if eyes == null:
		return
	dna.face.colors["iris_l"] = Color("#34659b")
	dna.face.colors["iris_r"] = Color("#916b3c")
	dna.face.set_value("iris_scale_l", 1.1)
	_expect(appearance.apply_face_style(dna.face), "Apply face appearance")
	var materials: RefCounted = appearance.get("_face_materials")
	var irises: Dictionary = materials.get("_irises")
	_expect(irises.size() == 2, "Two independent iris materials")
	if irises.size() == 2:
		_expect(irises["l"].get_shader_parameter("iris_color") == dna.face.colors["iris_l"], "Left iris tint")
		_expect(irises["r"].get_shader_parameter("iris_color") == dna.face.colors["iris_r"], "Right iris tint")
		_expect(is_equal_approx(irises["l"].get_shader_parameter("iris_scale"), 1.1), "Left iris size")
		_expect(is_equal_approx(irises["r"].get_shader_parameter("iris_scale"), 1.0), "Right iris size preserved")


func _test_part_geometry(part: MeshInstance3D) -> void:
	var mesh := part.mesh as ArrayMesh
	var maximums: PackedFloat32Array = PackedFloat32Array()
	maximums.resize(mesh.get_blend_shape_count())
	for surface: int in mesh.get_surface_count():
		var base: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		var shapes: Array = mesh.surface_get_blend_shape_arrays(surface)
		_expect(shapes.size() == mesh.get_blend_shape_count(), "Part morph buffers: " + part.name)
		for index: int in shapes.size():
			var vertices: PackedVector3Array = shapes[index][Mesh.ARRAY_VERTEX]
			_expect(vertices.size() == base.size(), "Stable part topology")
			for vertex: int in vertices.size():
				var delta: Vector3 = vertices[vertex]
				if mesh.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
					delta -= base[vertex]
				maximums[index] = maxf(maximums[index], delta.length())
	for index: int in maximums.size():
		_expect(maximums[index] > 0.000005, "Part has real fitting displacement")
		_expect(is_zero_approx(part.get_blend_shape_value(index)), "Neutral part morph default")
