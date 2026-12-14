class_name RecipeCatalog
extends RefCounted

# Recipes are pure data: ingredients, result, required station and duration.
# The catalog owns their validation so the crafting transaction never has to
# defend against a malformed recipe.

const SCHEMA_VERSION: int = 1
const STATION_HANDS: String = "hands"
const STATION_BENCH: String = "bench"
const STATIONS: Array[String] = [STATION_HANDS, STATION_BENCH]
const MAX_SECONDS: float = 3600.0

var last_error: String = ""
var _recipes: Dictionary[String, Dictionary] = {}


func load_file(path: String, items: ItemCatalog) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "Cannot open recipes: %s" % path
		return FileAccess.get_open_error()
	return load_json(file.get_as_text(), items)


func load_json(content: String, items: ItemCatalog) -> Error:
	var json := JSON.new()
	if json.parse(content) != OK:
		return _reject("Invalid JSON at line %d" % json.get_error_line())
	if not json.data is Dictionary:
		return _reject("Recipe root must be an object")
	var document: Dictionary = json.data
	if not _is_integer(document.get("schema_version"), SCHEMA_VERSION, SCHEMA_VERSION):
		return _reject("Unsupported recipe version")
	if not document.get("recipes") is Array:
		return _reject("Recipes must be an array")
	var next: Dictionary[String, Dictionary] = {}
	for raw: Variant in document["recipes"]:
		if not raw is Dictionary:
			return _reject("Recipe must be an object")
		var entry: Dictionary = raw
		var error := _validate(entry, items)
		if not error.is_empty():
			return _reject(error)
		var id: String = entry["id"]
		if next.has(id):
			return _reject("Duplicate recipe ID: %s" % id)
		next[id] = {
			"id": id,
			"display_name": entry["display_name"],
			"station": entry["station"],
			"seconds": float(entry.get("seconds", 0.0)),
			"ingredients": (entry["ingredients"] as Array).duplicate(true),
			"result": (entry["result"] as Dictionary).duplicate(true),
		}
	# Replace only after every recipe passed validation.
	_recipes = next
	last_error = ""
	return OK


func has(id: String) -> bool:
	return _recipes.has(id)


func recipe(id: String) -> Dictionary:
	return _recipes.get(id, {}).duplicate(true)


func size() -> int:
	return _recipes.size()


func all() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for id: String in _recipes:
		list.append(_recipes[id].duplicate(true))
	return list


func recipes_for_station(station: String) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for id: String in _recipes:
		if str(_recipes[id]["station"]) == station:
			list.append(_recipes[id].duplicate(true))
	return list


func duration_seconds(recipe_entry: Dictionary) -> float:
	return maxf(0.0, float(recipe_entry.get("seconds", 0.0)))


func _validate(entry: Dictionary, items: ItemCatalog) -> String:
	if not entry.get("id") is String or (entry["id"] as String).is_empty():
		return "Invalid recipe ID"
	if items == null:
		return "Recipe validation needs an item catalog"
	if not entry.get("display_name") is String or (entry["display_name"] as String).strip_edges().is_empty():
		return "Missing recipe display name"
	if not entry.get("station") is String or not STATIONS.has(entry["station"]):
		return "Invalid recipe station"
	var seconds: Variant = entry.get("seconds", 0.0)
	if not (seconds is int or seconds is float):
		return "Invalid recipe duration"
	var duration := float(seconds)
	if not is_finite(duration) or duration < 0.0 or duration > MAX_SECONDS:
		return "Invalid recipe duration"
	var ingredients: Variant = entry.get("ingredients")
	if not ingredients is Array or (ingredients as Array).is_empty():
		return "Recipe needs ingredients"
	var seen: Dictionary[String, bool] = {}
	for raw: Variant in ingredients:
		if not raw is Dictionary:
			return "Ingredient must be an object"
		var ingredient: Dictionary = raw
		if not ingredient.get("item_id") is String or not items.contains(ingredient["item_id"]):
			return "Unknown ingredient item"
		if seen.has(ingredient["item_id"]):
			return "Duplicate ingredient: %s" % ingredient["item_id"]
		seen[ingredient["item_id"]] = true
		if not _is_integer(ingredient.get("quantity"), 1, ItemCatalog.MAX_INTEGER):
			return "Invalid ingredient quantity"
	var result: Variant = entry.get("result")
	if not result is Dictionary:
		return "Recipe needs a result"
	var result_entry: Dictionary = result
	if not result_entry.get("item_id") is String or not items.contains(result_entry["item_id"]):
		return "Unknown result item"
	if not _is_integer(result_entry.get("quantity"), 1, ItemCatalog.MAX_INTEGER):
		return "Invalid result quantity"
	return ""


func _is_integer(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float):
		return false
	var number := float(value)
	return is_finite(number) and number >= minimum and number <= maximum and floor(number) == number


func _reject(message: String) -> Error:
	last_error = message
	return ERR_INVALID_DATA
