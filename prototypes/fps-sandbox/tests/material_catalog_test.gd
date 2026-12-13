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
	_expect(catalog.load_catalog() == OK, "Logical catalog loads: %s" % catalog.last_error)
	_expect(catalog.ids().size() == 23, "23 logical IDs including 4 pending planned materials")
	for id: StringName in catalog.ids():
		var surface := catalog.surface(id)
		var data := catalog.gameplay(id)
		_expect(CombatSurface.PROFILES.has(surface) and LabAcousticMaterial.PROFILES.has(surface),
			"%s maps to existing surface" % id)
		_expect(data.get("friction") == CombatSurface.profile(surface)["friction"]
			and data.get("traction_speed") == CombatSurface.locomotion(surface),
			"%s preserves physics and traction" % id)
		_expect(catalog.acoustics(id) == LabAcousticMaterial.profile(surface),
			"%s preserves acoustic coefficients" % id)
		_expect(not ResourceLoader.has_cached("res://assets/materials/library/%s/material.tres" % id),
			"%s has no visual resource cached by logical load" % id)
	_expect(catalog.surface(&"missing").is_empty() and catalog.gameplay(&"missing").is_empty(),
		"Unknown IDs do not silently become concrete")
	var sample := catalog.entry(&"concrete_smooth")
	sample["surface"] = "metal"
	_expect(catalog.surface(&"concrete_smooth") == &"concrete", "Entry is a defensive copy")
	_check_invalid(catalog)
	_check_migration(catalog)
	print("Material catalog: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_invalid(catalog: MaterialCatalog) -> void:
	var first := catalog.entry(&"concrete_smooth")
	_expect(catalog.load_data(null) != OK, "Null catalog rejected")
	_expect(catalog.load_data({"schema_version": 999, "materials": [first]}) != OK, "Unknown schema rejected")
	_expect(catalog.load_data({"schema_version": 2, "materials": [first, first]}) != OK, "Duplicate ID rejected")
	for key: String in ["id", "surface", "tile_meters", "family", "source", "pattern", "visual_kind"]:
		var corrupt := first.duplicate()
		corrupt[key] = "../invalid"
		_expect(catalog.load_data({"schema_version": 2, "materials": [corrupt]}) != OK,
			"Invalid %s rejected" % key)
	first["tile_meters"] = INF
	_expect(catalog.load_data({"schema_version": 2, "materials": [first]}) != OK, "Nonfinite scale rejected")
	_expect(catalog.ids().size() == 23, "Rejected update preserves previously valid catalog")


func _check_migration(catalog: MaterialCatalog) -> void:
	var legacy := {"id": "concrete_smooth", "label": "Concrete", "family": "architecture",
		"surface": "concrete", "source": "concrete_floor", "tile_meters": 2.08}
	_expect(catalog.load_data({"schema_version": 1, "materials": [legacy]}) == OK,
		"Legacy source migrates")
	_expect(catalog.entry(&"concrete_smooth").get("visual_kind") == "pending"
		and not catalog.entry(&"concrete_smooth").has("source"), "Legacy library cannot become production")
	_expect(catalog.surface(&"concrete_smooth") == &"concrete", "Migration preserves physical identity")
	legacy["source"] = "../bad"
	_expect(catalog.load_data({"schema_version": 1, "materials": [legacy]}) != OK,
		"Malformed legacy source rejected")
	_expect(catalog.load_catalog() == OK and catalog.ids().size() == 23, "Reload current catalog")
	var original := catalog.entry(&"brick_red")
	for value: Variant in [INF, -0.01, 0.0, 0.2, "bad"]:
		var corrupt := original.duplicate()
		corrupt["relief_m"] = value
		_expect(catalog.load_data({"schema_version": 2, "materials": [corrupt]}) != OK,
			"Invalid original relief rejected")
