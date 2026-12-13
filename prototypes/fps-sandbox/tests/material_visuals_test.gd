extends SceneTree

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _run() -> void:
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK:
		push_error(catalog.last_error)
		quit(1)
		return
	for id: StringName in catalog.ids():
		_check_master(catalog, id)
	_check_references(catalog)
	_check_variation_guards(catalog)
	_check_paver_grid(catalog)
	_check_parallax(catalog)
	_expect(MaterialVisuals.load_master(catalog, &"missing") == null, "Unknown master refused")
	_expect(MaterialVisuals.variant(null, 1.0, 1.0) == null, "Null variant refused")
	print("Material visuals: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_master(catalog: MaterialCatalog, id: StringName) -> void:
	var master := MaterialVisuals.load_master(catalog, id)
	var entry := catalog.entry(id)
	if entry["visual_kind"] == "pending":
		_expect(master == null, "%s has no third-party fallback" % id)
		return
	_expect(master != null, "%s loads" % id)
	if master == null:
		return
	var original_scale := master.uv1_scale
	var variant := MaterialVisuals.variant(master, 2.0, 0.6)
	_expect(variant != null and variant != master and master.uv1_scale == original_scale
		and variant.uv1_scale.is_equal_approx(original_scale * 2.0),
		"%s variant preserves master" % id)
	if entry["visual_kind"] == "original":
		_check_pbr(master as ORMMaterial3D, catalog.entry(id))
	else:
		_expect(master is StandardMaterial3D, "%s uses native material" % id)


func _check_pbr(master: ORMMaterial3D, entry: Dictionary) -> void:
	_expect(master != null, "%s uses native ORM" % entry["id"])
	if master == null:
		return
	for texture: Texture2D in [master.albedo_texture, master.normal_texture, master.orm_texture]:
		_expect(texture != null and texture.get_size() == Vector2(1024, 1024),
			"%s PBR texture has expected resolution" % entry["id"])
	_expect(master.normal_enabled and master.ao_enabled
		and master.uv1_world_triplanar == (entry.get("pattern") == "organic")
		and is_equal_approx(master.uv1_scale.x, 1.0 / float(entry["tile_meters"])),
		"%s native flags and physical scale" % entry["id"])
	var wet := MaterialVisuals.wet_variant(master, 0.7)
	_expect(wet != null and is_equal_approx(wet.get_shader_parameter("wetness"), 0.7),
		"%s wet shader has actual maps" % entry["id"])


func _check_references(catalog: MaterialCatalog) -> void:
	var count := 0
	for id: StringName in catalog.ids():
		var ref := MaterialVisuals.load_reference(catalog, id)
		if ref == null:
			continue
		count += 1
		_expect(ref.resource_path.begins_with("res://assets/materials/references/"), "%s explicit reference" % id)
		var orm := ref as ORMMaterial3D
		_expect(orm != null and orm.normal_enabled and orm.ao_enabled and orm.uv1_world_triplanar,
			"%s historical flags preserved" % id)
		if orm != null:
			for texture: Texture2D in [orm.albedo_texture, orm.normal_texture, orm.orm_texture]:
				_expect(texture != null and texture.get_size() == Vector2(1024, 1024),
					"%s reference map resolution" % id)
			var original_scale := orm.uv1_scale
			var variant := MaterialVisuals.variant(orm, 2.0, 0.6)
			_expect(variant != null and variant != orm and orm.uv1_scale == original_scale
				and variant.uv1_scale.is_equal_approx(original_scale * 2.0), "%s reference variant immutable" % id)
			_expect(MaterialVisuals.wet_variant(orm, 0.7) != null, "%s historical wet adapter" % id)
	_expect(count == 14, "All 14 historical references preserved outside production")
	_expect(MaterialVisuals.load_reference(catalog, &"missing") == null, "Unknown reference refused")

func _check_variation_guards(catalog: MaterialCatalog) -> void:
	var brick := MaterialVisuals.load_master(catalog, &"brick_red") as ORMMaterial3D
	var plaster := MaterialVisuals.load_master(catalog, &"plaster_aged") as ORMMaterial3D
	_expect(MaterialVisuals.variation(catalog, &"brick_red", brick, 2, 0.0) == null,
		"Structured pattern rejects stochastic blending")
	_expect(MaterialVisuals.variation(catalog, &"plaster_aged", plaster, 2, 0.0) == null,
		"Triplanar master rejects UV shader")
	var candidate := MaterialVisuals.variant(plaster, 1.0, 1.0) as ORMMaterial3D
	candidate.uv1_triplanar = false
	_expect(MaterialVisuals.variation(catalog, &"plaster_aged", candidate, 2, 0.0) != null,
		"Organic metric UV variation accepted")
	candidate.normal_texture = brick.normal_texture
	_expect(MaterialVisuals.variation(catalog, &"plaster_aged", candidate, 2, 0.0) == null,
		"Mixed source maps rejected")
	_expect(MaterialVisuals.variation(catalog, &"brick_red", brick, 1, NAN) == null,
		"Nonfinite wetness rejected")

func _check_paver_grid(catalog: MaterialCatalog) -> void:
	var paver := MaterialVisuals.load_master(catalog, &"cobble_stone") as ORMMaterial3D
	_expect(catalog.entry(&"cobble_stone").get("recipe") == "cobble_v2", "V2 paver recipe active")
	var macro := MaterialVisuals.variation(catalog, &"cobble_stone", paver, 1, 0.0, 0.14, 0.12)
	_expect(macro != null, "Paver grid variation accepts metric UVs")
	if macro != null:
		_expect(macro.get_shader_parameter("stone_grid") == Vector2(10, 10)
			and macro.get_shader_parameter("stone_phase_cells") == Vector2(0.25, 0.5),
			"Paver shader matches authored grid and phase")
		_expect(is_equal_approx(float(macro.get_shader_parameter("stone_variation_strength")), 0.12),
			"Paver variation strength configurable")
	var brick := MaterialVisuals.load_master(catalog, &"brick_red") as ORMMaterial3D
	var other := MaterialVisuals.variation(catalog, &"brick_red", brick, 1, 0.0, 0.14, 0.12)
	_expect(other != null and is_zero_approx(float(other.get_shader_parameter("stone_variation_strength"))),
		"Other layouts do not inherit paver grid")
	_expect(MaterialVisuals.variation(catalog, &"cobble_stone", paver, 2, 0.0) == null,
		"Paver stochastic displacement remains prohibited")
	_expect(MaterialVisuals.variation(catalog, &"cobble_stone", paver, 1, 0.0, 0.14, NAN) == null,
		"Invalid paver strength rejected")

func _check_parallax(catalog: MaterialCatalog) -> void:
	var paver := MaterialVisuals.load_master(catalog, &"cobble_stone") as ORMMaterial3D
	var brick := MaterialVisuals.load_master(catalog, &"brick_red") as ORMMaterial3D
	var plaster := MaterialVisuals.load_master(catalog, &"plaster_aged") as ORMMaterial3D
	var zero := MaterialVisuals.parallax(catalog, &"cobble_stone", paver, 1.0, 0.0, 8, 0.0)
	_expect(zero != null and is_zero_approx(float(zero.get_shader_parameter("relief_uv"))),
		"Zero strength retains unshifted UVs")
	var pom := MaterialVisuals.parallax(catalog, &"brick_red", brick, 1.0, 1.0, 32, 0.5)
	_expect(pom != null and is_equal_approx(float(pom.get_shader_parameter("relief_uv")), 0.012 / 1.6),
		"Brick calibrated relief")
	_expect(pom != null and pom.get_shader_parameter("max_steps") == 32
		and is_equal_approx(float(pom.get_shader_parameter("wetness")), 0.5),
		"POM preserves wetness and sample limit")
	_expect(MaterialVisuals.parallax(catalog, &"plaster_aged", plaster, 1.0, 1.0, 24, 0.0) == null,
		"Organic POM refused")
	_expect(MaterialVisuals.parallax(catalog, &"missing", paver, 1.0, 1.0, 24, 0.0) == null,
		"Unknown POM master refused")
	_expect(MaterialVisuals.parallax(catalog, &"cobble_stone", null, 1.0, 1.0, 24, 0.0) == null,
		"Null master refused")
	for layers: int in [0, 7, 33, 100]:
		_expect(MaterialVisuals.parallax(catalog, &"cobble_stone", paver, 1.0, 1.0, layers, 0.0) == null,
			"Invalid POM layer count refused: %d" % layers)
	for strength: float in [-0.1, 1.6, NAN, INF]:
		_expect(MaterialVisuals.parallax(catalog, &"cobble_stone", paver, 1.0, strength, 24, 0.0) == null,
			"Invalid relief strength refused")
	for repeat_factor: float in [0.0, 0.1, 4.1, NAN]:
		_expect(MaterialVisuals.parallax(catalog, &"cobble_stone", paver, repeat_factor, 1.0, 24, 0.0) == null,
			"Invalid repeat factor refused")
	var altered := paver.duplicate() as ORMMaterial3D
	altered.uv1_triplanar = true
	_expect(MaterialVisuals.parallax(catalog, &"cobble_stone", altered, 1.0, 1.0, 24, 0.0) == null,
		"Triplanar POM refused")
	altered.uv1_triplanar = false
	altered.uv1_scale.x *= 2.0
	_expect(MaterialVisuals.parallax(catalog, &"cobble_stone", altered, 1.0, 1.0, 24, 0.0) == null,
		"Anisotropic UV scale refused")
	altered.uv1_scale = paver.uv1_scale
	altered.uv1_offset.x = 0.25
	_expect(MaterialVisuals.parallax(catalog, &"cobble_stone", altered, 1.0, 1.0, 24, 0.0) == null,
		"Unsupported UV offset refused")
	altered.uv1_offset = Vector3.ZERO
	altered.normal_texture = brick.normal_texture
	_expect(MaterialVisuals.parallax(catalog, &"cobble_stone", altered, 1.0, 1.0, 24, 0.0) == null,
		"Mixed-source POM refused")
	altered.normal_texture = paver.orm_texture
	_expect(MaterialVisuals.parallax(catalog, &"cobble_stone", altered, 1.0, 1.0, 24, 0.0) == null,
		"Swapped channel POM refused")
