class_name SurvivalProfile
extends RefCounted

# Data-driven starting conditions for a play session. The sandbox profile stays
# implicit in InventoryOverlay: only an explicit profile replaces its seed, so
# the existing labs keep their validated starting bag.

const SCHEMA_VERSION: int = 1
const MAX_INTEGER: int = 1000000000
const MAX_SECONDS: float = 3600.0
const ID_CHARACTERS: String = "abcdefghijklmnopqrstuvwxyz0123456789_"
const BUSH_TRANSITIONS: int = 2

var last_error: String = ""
var _id: String = ""
var _max_weight_grams: int = 0
var _credits: int = 0
var _items: Array[Dictionary] = []
var _loose_branches: int = 0
var _woody_bushes: int = 0
var _bush_hits: int = 2
var _bush_yields: Array[int] = [2, 1]
var _bush_respawn_seconds: float = 0.0
var _loose_stones: int = 0
var _fiber_patches: int = 0
var _fiber_yield: int = 0
var _fiber_respawn_seconds: float = 0.0


func load_file(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "Cannot open profile: %s" % path
		return FileAccess.get_open_error()
	return load_json(file.get_as_text())


func load_json(content: String) -> Error:
	var json := JSON.new()
	if json.parse(content) != OK:
		return _reject("Invalid JSON at line %d" % json.get_error_line())
	if not json.data is Dictionary:
		return _reject("Profile root must be an object")
	var error := _validate(json.data)
	if not error.is_empty():
		return _reject(error)
	last_error = ""
	return OK


func id() -> String:
	return _id


func max_weight_grams() -> int:
	return _max_weight_grams


func credits() -> int:
	return _credits


func starting_items() -> Array[Dictionary]:
	return _items.duplicate(true)


func loose_branches() -> int:
	return _loose_branches


func woody_bushes() -> int:
	return _woody_bushes


func bush_hits() -> int:
	return _bush_hits


func bush_yields() -> Array[int]:
	return _bush_yields.duplicate()


func bush_respawn_seconds() -> float:
	return _bush_respawn_seconds


func loose_stones() -> int:
	return _loose_stones


func fiber_patches() -> int:
	return _fiber_patches


func fiber_yield() -> int:
	return _fiber_yield


func fiber_respawn_seconds() -> float:
	return _fiber_respawn_seconds


func _validate(document: Dictionary) -> String:
	if not _is_integer(document.get("schema_version"), SCHEMA_VERSION, SCHEMA_VERSION):
		return "Unsupported profile version"
	if not document.get("id") is String or not _valid_id(document["id"]):
		return "Invalid profile id"
	var inventory: Variant = document.get("inventory")
	if not inventory is Dictionary:
		return "Missing inventory block"
	if not _is_integer((inventory as Dictionary).get("max_weight_grams"), 1, MAX_INTEGER):
		return "Invalid transport capacity"
	if not _is_integer(document.get("credits", 0), 0, MAX_INTEGER):
		return "Invalid starting credits"
	var items: Variant = document.get("items", [])
	if not items is Array:
		return "Profile items must be an array"
	var parsed: Array[Dictionary] = []
	for raw: Variant in items:
		if not raw is Dictionary:
			return "Profile item must be an object"
		var entry: Dictionary = raw
		if not entry.get("item_id") is String or (entry["item_id"] as String).is_empty():
			return "Invalid profile item id"
		if not _is_integer(entry.get("quantity"), 1, MAX_INTEGER):
			return "Invalid profile item quantity"
		parsed.append({"item_id": entry["item_id"], "quantity": int(entry["quantity"])})
	if not _is_integer(document.get("loose_branches", 0), 0, 1000):
		return "Invalid loose branch count"
	if not _is_integer(document.get("loose_stones", 0), 0, 1000):
		return "Invalid loose stone count"
	if not _is_integer(document.get("fiber_patches", 0), 0, 1000):
		return "Invalid fiber patch count"
	if not _is_integer(document.get("fiber_yield", 0), 0, 1000):
		return "Invalid fiber yield"
	var respawn: Variant = document.get("fiber_respawn_seconds", 0.0)
	if not (respawn is int or respawn is float):
		return "Invalid fiber respawn delay"
	var seconds := float(respawn)
	if not is_finite(seconds) or seconds < 0.0 or seconds > MAX_SECONDS:
		return "Invalid fiber respawn delay"
	var bush := _bush_values(document)
	if not str(bush.get("error", "")).is_empty():
		return str(bush["error"])
	_id = document["id"]
	_max_weight_grams = int((inventory as Dictionary)["max_weight_grams"])
	_credits = int(document.get("credits", 0))
	_items = parsed
	_loose_branches = int(document.get("loose_branches", 0))
	_woody_bushes = int(document.get("woody_bushes", 0))
	_bush_hits = int(document.get("bush_hits", 2))
	_bush_yields.clear()
	for value: Variant in bush["yields"] as Array:
		_bush_yields.append(int(value))
	_bush_respawn_seconds = float(bush["respawn"])
	_loose_stones = int(document.get("loose_stones", 0))
	_fiber_patches = int(document.get("fiber_patches", 0))
	_fiber_yield = int(document.get("fiber_yield", 0))
	_fiber_respawn_seconds = seconds
	return ""


func _bush_values(document: Dictionary) -> Dictionary:
	if not _is_integer(document.get("woody_bushes", 0), 0, 1000):
		return {"error": "Invalid woody bush count"}
	if not _is_integer(document.get("bush_hits", 2), 1, 1000):
		return {"error": "Invalid bush hit count"}
	var raw_yields: Variant = document.get("bush_yields", [2, 1])
	if not raw_yields is Array or (raw_yields as Array).size() != BUSH_TRANSITIONS:
		return {"error": "Bush yields must describe both transitions"}
	var yields: Array[int] = []
	for raw: Variant in raw_yields as Array:
		if not _is_integer(raw, 0, 1000):
			return {"error": "Invalid bush yield"}
		yields.append(int(raw))
	var respawn: Variant = document.get("bush_respawn_seconds", 0.0)
	if not (respawn is int or respawn is float):
		return {"error": "Invalid bush respawn delay"}
	var seconds := float(respawn)
	if not is_finite(seconds) or seconds < 0.0 or seconds > MAX_SECONDS:
		return {"error": "Invalid bush respawn delay"}
	return {"error": "", "yields": yields, "respawn": seconds}


func _valid_id(value: String) -> bool:
	if value.is_empty() or value.length() > 64:
		return false
	for character: String in value:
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
