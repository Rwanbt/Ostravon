class_name MaterialCatalog
extends RefCounted
## Logical identity only. No texture, shader, audio clip or visual resource is loaded.

const PATH := "res://assets/materials/catalog.json"
const SCHEMA_VERSION := 2
const PATTERNS := ["structured", "organic", "directional"]
const VISUAL_KINDS := ["pending", "native", "original"]
const FAMILIES := ["architecture", "metal", "futuristic", "organic", "terrain"]
const NATIVE_KINDS := ["polymer", "glass", "emissive"]
const MAX_TILE_METERS := 100.0
const MIN_TILE_METERS := 0.01

var last_error := ""
var _entries: Dictionary[StringName, Dictionary] = {}


func load_catalog(path: String = PATH) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _reject("Cannot open catalog: %s" % path, FileAccess.get_open_error())
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return _reject("Invalid JSON: %s" % parser.get_error_message())
	return load_data(parser.data)


func load_data(data: Variant) -> Error:
	if not data is Dictionary:
		return _reject("Invalid material catalog")
	var version: Variant = data.get("schema_version")
	if version != 1 and version != SCHEMA_VERSION:
		return _reject("Unsupported material catalog schema")
	var entries: Variant = data.get("materials")
	if not entries is Array or entries.is_empty():
		return _reject("Missing material entries")
	var pattern := RegEx.create_from_string("^[a-z][a-z0-9_]*$")
	var validated: Dictionary[StringName, Dictionary] = {}
	for item: Variant in entries:
		if not item is Dictionary:
			return _reject("Invalid material entry")
		if version == 1:
			item = _migrate_legacy(item, pattern)
		if not _valid_entry(item, pattern):
			return _reject("Invalid material entry: %s" % str(item))
		var id := StringName(item["id"])
		if validated.has(id):
			return _reject("Duplicate material ID: %s" % id)
		validated[id] = item.duplicate(true)
	_entries = validated
	last_error = ""
	return OK


func _valid_entry(item: Dictionary, pattern: RegEx) -> bool:
	for field: String in ["id", "label", "family", "surface"]:
		if not item.get(field) is String or item[field].is_empty():
			return false
	if pattern.search(item["id"]) == null or item["family"] not in FAMILIES:
		return false
	var surface := StringName(item["surface"])
	if not CombatSurface.PROFILES.has(surface) or not LabAcousticMaterial.PROFILES.has(surface):
		return false
	var scale: Variant = item.get("tile_meters")
	if not (scale is float or scale is int) or not is_finite(float(scale)):
		return false
	if float(scale) < MIN_TILE_METERS or float(scale) > MAX_TILE_METERS:
		return false
	if item.has("source") or item.get("pattern") not in PATTERNS:
		return false
	var kind: Variant = item.get("visual_kind")
	if kind not in VISUAL_KINDS:
		return false
	match kind:
		"pending":
			return not item.has("native") and not item.has("recipe") and not item.has("relief_m")
		"native":
			return item.get("native") in NATIVE_KINDS and not item.has("recipe") and not item.has("relief_m")
		"original":
			var recipe: Variant = item.get("recipe")
			var relief: Variant = item.get("relief_m")
			return not item.has("native") and recipe is String and pattern.search(recipe) != null \
				and (relief is float or relief is int) and is_finite(float(relief)) \
				and float(relief) > 0.0 and float(relief) <= 0.1
	return false


func _migrate_legacy(item: Dictionary, pattern: RegEx) -> Dictionary:
	# Legacy downloaded visual assets may never become production masters by migration.
	if item.has("source") == item.has("native"):
		return {}
	var migrated := item.duplicate(true)
	if item.has("source"):
		if not item["source"] is String or pattern.search(item["source"]) == null:
			return {}
		migrated.erase("source")
		migrated["visual_kind"] = "pending"
	else:
		migrated["visual_kind"] = "native"
	migrated["pattern"] = "organic"
	return migrated


func _reject(message: String, error: Error = ERR_INVALID_DATA) -> Error:
	last_error = message
	return error


func ids() -> Array[StringName]:
	return _entries.keys()


func has(id: StringName) -> bool:
	return _entries.has(id)


func entry(id: StringName) -> Dictionary:
	return _entries.get(id, {}).duplicate(true)


func surface(id: StringName) -> StringName:
	return StringName(_entries.get(id, {}).get("surface", ""))


func gameplay(id: StringName) -> Dictionary:
	if not has(id):
		return {}
	var family := surface(id)
	var profile := CombatSurface.profile(family)
	return {"surface": family, "friction": profile["friction"], "bounce": profile["bounce"],
		"traction_speed": CombatSurface.locomotion(family), "cue": profile["cue"],
		"pitch": profile["pitch"], "burst_scale": profile["burst_scale"]}


func acoustics(id: StringName) -> Vector3:
	# Unknown materials are rejected by has() rather than assigned a default surface.
	if not has(id):
		return Vector3.ZERO
	return LabAcousticMaterial.profile(surface(id))
