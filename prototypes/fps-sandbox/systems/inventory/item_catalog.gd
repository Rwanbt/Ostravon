class_name ItemCatalog
extends RefCounted

const SCHEMA_VERSION: int = 1
const MAX_INTEGER: int = 1000000000
const ID_CHARACTERS: String = "abcdefghijklmnopqrstuvwxyz0123456789_"
const CATEGORIES: Array[String] = ["weapon", "tool", "medical", "ammo", "resource", "equipment", "consumable", "shield", "grenade"]

var last_error: String = ""
var _definitions: Dictionary[String, Dictionary] = {}


func load_file(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "Cannot open catalog: %s" % path
		return FileAccess.get_open_error()
	return load_json(file.get_as_text())


func load_json(content: String) -> Error:
	var json := JSON.new()
	if json.parse(content) != OK:
		return _reject("Invalid JSON at line %d" % json.get_error_line())
	if not json.data is Dictionary:
		return _reject("Catalog root must be an object")
	var document: Dictionary = json.data
	if not _is_integer(document.get("schema_version"), SCHEMA_VERSION, SCHEMA_VERSION):
		return _reject("Unsupported catalog version")
	if not document.get("items") is Array:
		return _reject("Catalog items must be an array")
	var next: Dictionary[String, Dictionary] = {}
	for raw: Variant in document["items"]:
		if not raw is Dictionary:
			return _reject("Item definition must be an object")
		var entry: Dictionary = raw
		var error := _validate(entry)
		if not error.is_empty():
			return _reject(error)
		var id: String = entry["id"]
		if next.has(id):
			return _reject("Duplicate item ID: %s" % id)
		next[id] = {
			"id": id, "category": entry["category"], "display_name": entry["display_name"],
			"description": entry["description"], "weight_grams": int(entry["weight_grams"]),
			"max_stack": int(entry["max_stack"]),
		}
	# Replace only after every definition passed validation.
	_definitions = next
	last_error = ""
	return OK


func contains(id: String) -> bool:
	return _definitions.has(id)


func definition(id: String) -> Dictionary:
	return _definitions.get(id, {}).duplicate(true)


func size() -> int:
	return _definitions.size()


func _validate(entry: Dictionary) -> String:
	if not entry.get("id") is String or not _valid_id(entry["id"]):
		return "Invalid item ID"
	if not entry.get("category") is String or not CATEGORIES.has(entry["category"]):
		return "Invalid item category"
	if not entry.get("display_name") is String or entry["display_name"].strip_edges().is_empty():
		return "Missing item display name"
	if not entry.get("description") is String:
		return "Invalid item description"
	if not _is_integer(entry.get("weight_grams"), 1, MAX_INTEGER):
		return "Weight must be a positive integer in grams"
	if not _is_integer(entry.get("max_stack"), 1, MAX_INTEGER):
		return "Maximum stack must be a positive integer"
	return ""


func _valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 64:
		return false
	if not "abcdefghijklmnopqrstuvwxyz".contains(id[0]):
		return false
	for character: String in id:
		if not ID_CHARACTERS.contains(character):
			return false
	return true


func _is_integer(value: Variant, minimum: int, maximum: int) -> bool:
	# JSON numbers may be parsed as floats, including integral values.
	if not (value is int or value is float):
		return false
	var number := float(value)
	return is_finite(number) and number >= minimum and number <= maximum and floor(number) == number


func _reject(message: String) -> Error:
	last_error = message
	return ERR_INVALID_DATA
