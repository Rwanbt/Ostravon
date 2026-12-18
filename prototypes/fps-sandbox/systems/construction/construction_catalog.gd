class_name ConstructionCatalog
extends RefCounted

## Strict reader for the construction profile document.
##
## Profiles describe geometry, anchors and future-facing metadata only. They
## never reference a runtime node: optional `model` paths are presentation
## hints resolved by the piece factory, so gameplay code can run without any
## 3D asset loaded.

const SCHEMA_VERSION: int = 1
const ROLES: Array[String] = ["foundation", "post", "beam", "floor", "small_floor",
	"floor_opening", "wall", "half_wall", "workbench", "door_frame", "window_wall",
	"stair", "roof_slope", "roof_overhang", "roof_ridge", "roof_gable",
	"roof_rafter", "roof_ridge_beam", "roof_valley", "roof_hip", "roof_hip_ridge",
	"roof_mono_gable", "roof_gable_half", "roof_riser", "roof_ridge_tee", "roof_ridge_corner",
	"roof_ridge_end", "roof_edge"]
## Legacy seven categories stay untouched for P0.1.4/P0.1.5 contracts and
## radial assertions. The experimental roof addendum declares the optional
## eighth category through ALL_CATEGORIES; the radial skips empty categories.
const CATEGORIES: Array[String] = ["foundations", "structure", "walls", "openings",
	"floors", "access", "furniture"]
const ALL_CATEGORIES: Array[String] = ["foundations", "structure", "walls", "openings",
	"floors", "access", "furniture", "roofs"]
const PRIMITIVES: Array[String] = ["box", "cylinder"]
const ORIGINS: Array[String] = ["bottom_center"]
const ID_CHARACTERS: String = "abcdefghijklmnopqrstuvwxyz0123456789_"
const DEFAULT_SETTINGS: Dictionary = {
	"max_snap_distance_m": 2.0,
	"rotation_step_degrees": 90.0,
	"free_rotation_step_degrees": 22.5,
	"grid_step_m": 1.0,
	"module_m": 2.0,
	"max_reach_m": 7.0,
}

var last_error: String = ""
var _profiles: Dictionary[String, Dictionary] = {}
var _order: Array[String] = []
var _settings: Dictionary = DEFAULT_SETTINGS.duplicate(true)


func load_file(path: String) -> Error:
	if not FileAccess.file_exists(path):
		return _reject("Cannot open construction profiles: %s" % path)
	return load_json(FileAccess.get_file_as_string(path))


func load_json(content: String) -> Error:
	var json := JSON.new()
	if json.parse(content) != OK:
		return _reject("Invalid construction JSON at line %d" % json.get_error_line())
	if not json.data is Dictionary:
		return _reject("Construction profiles root must be an object")
	var document: Dictionary = json.data
	if not _is_integer(document.get("schema_version"), SCHEMA_VERSION, SCHEMA_VERSION):
		return _reject("Unsupported construction schema version")
	var settings := _validate_settings(document.get("settings"))
	if not settings.is_empty() and settings.has("error"):
		return _reject(str(settings["error"]))
	if not document.get("profiles") is Array or (document["profiles"] as Array).is_empty():
		return _reject("Construction profiles must be a non-empty array")
	var next: Dictionary[String, Dictionary] = {}
	var order: Array[String] = []
	for raw: Variant in document["profiles"]:
		if not raw is Dictionary:
			return _reject("Construction profile must be an object")
		var entry: Dictionary = raw
		var error := _validate_profile(entry)
		if not error.is_empty():
			return _reject(error)
		var id: String = str(entry["id"])
		if next.has(id):
			return _reject("Duplicate construction profile: %s" % id)
		next[id] = entry.duplicate(true)
		order.append(id)
	_profiles = next
	_order = order
	_settings = settings
	last_error = ""
	return OK


func contains(profile_id: String) -> bool:
	return _profiles.has(profile_id)


func profile(profile_id: String) -> Dictionary:
	return _profiles.get(profile_id, {}).duplicate(true)


func ids() -> Array[String]:
	return _order.duplicate()


func size() -> int:
	return _profiles.size()


func profiles_in_category(category_id: String) -> Array[String]:
	var result: Array[String] = []
	for profile_id: String in _order:
		if str(_profiles[profile_id].get("category", "")) == category_id:
			result.append(profile_id)
	return result


func settings() -> Dictionary:
	return _settings.duplicate(true)


func max_snap_distance() -> float:
	return float(_settings["max_snap_distance_m"])


func max_reach() -> float:
	return float(_settings["max_reach_m"])


func rotation_step_radians() -> float:
	return deg_to_rad(float(_settings["rotation_step_degrees"]))


func rotation_steps() -> int:
	return maxi(1, int(round(360.0 / float(_settings["rotation_step_degrees"]))))


func grid_step() -> float:
	return float(_settings["grid_step_m"])


func module_size() -> float:
	return float(_settings["module_m"])


func profile_rotation_step_degrees(profile: Dictionary, free_mode: bool = false) -> float:
	if free_mode:
		return float(_settings["free_rotation_step_degrees"])
	return float(profile.get("rotation_step_degrees", _settings["rotation_step_degrees"]))


func profile_rotation_steps(profile: Dictionary, free_mode: bool = false) -> int:
	return maxi(1, int(round(360.0 / profile_rotation_step_degrees(profile, free_mode))))


func profile_rotation_radians(profile: Dictionary, free_mode: bool = false) -> float:
	return deg_to_rad(profile_rotation_step_degrees(profile, free_mode))


func grid_step_for(profile: Dictionary) -> float:
	return float(profile.get("grid_step_m", _settings["grid_step_m"]))


func _validate_settings(raw: Variant) -> Dictionary:
	if raw == null:
		return DEFAULT_SETTINGS.duplicate(true)
	if not raw is Dictionary:
		return {"error": "Construction settings must be an object"}
	var input: Dictionary = raw
	var result: Dictionary = DEFAULT_SETTINGS.duplicate(true)
	for key: String in DEFAULT_SETTINGS:
		if input.has(key):
			if not _is_number(input[key]) or float(input[key]) <= 0.0:
				return {"error": "settings.%s must be positive" % key}
			result[key] = float(input[key])
	for key: String in ["rotation_step_degrees", "free_rotation_step_degrees"]:
		var step := float(result[key])
		if not is_equal_approx(fmod(360.0, step), 0.0) or step < 15.0:
			return {"error": "settings.%s must divide 360" % key}
	return result


func _validate_profile(entry: Dictionary) -> String:
	var id: Variant = entry.get("id")
	if not id is String or not _valid_id(id):
		return "Invalid construction profile ID"
	var label := "Profile %s" % id
	if not entry.get("display_name") is String or str(entry["display_name"]).strip_edges().is_empty():
		return "%s: missing display_name" % label
	if not entry.get("role") is String or not ROLES.has(entry["role"]):
		return "%s: unknown role" % label
	if not entry.get("category") is String or not ALL_CATEGORIES.has(entry["category"]):
		return "%s: unknown category" % label
	if not _is_vector3(entry.get("base_size")) or _vector3(entry["base_size"]).x <= 0.0 \
			or _vector3(entry["base_size"]).y <= 0.0 or _vector3(entry["base_size"]).z <= 0.0:
		return "%s: base_size must be three positive numbers" % label
	if entry.has("origin") and (not entry["origin"] is String or not ORIGINS.has(entry["origin"])):
		return "%s: unsupported origin" % label
	if not entry.get("ground_allowed") is bool:
		return "%s: ground_allowed must be a boolean" % label
	var has_model: bool = entry.get("model") is String and not str(entry["model"]).is_empty()
	if has_model and not str(entry["model"]).begins_with("res://"):
		return "%s: model must be a res:// path" % label
	if entry.has("primitive") and (not entry["primitive"] is String or not PRIMITIVES.has(entry["primitive"])):
		return "%s: unsupported primitive" % label
	if not has_model and not entry.has("primitive"):
		return "%s: needs a primitive or a model" % label
	if entry.has("color") and (not entry["color"] is String or not str(entry["color"]).begins_with("#")):
		return "%s: color must be a hex string" % label
	if entry.has("requirements"):
		var error := _validate_requirements(entry["requirements"])
		if not error.is_empty():
			return "%s: %s" % [label, error]
	if entry.has("build_seconds") and (not _is_number(entry["build_seconds"]) or float(entry["build_seconds"]) <= 0.0):
		return "%s: build_seconds must be positive" % label
	if entry.has("health_max") and (not _is_integer(entry["health_max"], 1, 1000000)):
		return "%s: health_max must be a positive integer" % label
	if entry.has("rotation_step_degrees"):
		if not _is_number(entry["rotation_step_degrees"]) or float(entry["rotation_step_degrees"]) < 15.0 \
				or not is_equal_approx(fmod(360.0, float(entry["rotation_step_degrees"])), 0.0):
			return "%s: rotation_step_degrees must divide 360" % label
	if entry.has("grid_step_m") and (not _is_number(entry["grid_step_m"]) or float(entry["grid_step_m"]) <= 0.0):
		return "%s: grid_step_m must be positive" % label
	if entry.has("collision_boxes"):
		var boxes_error := _validate_collision_boxes(entry["collision_boxes"])
		if not boxes_error.is_empty():
			return "%s: %s" % [label, boxes_error]
	if entry.has("opening"):
		var opening_error := _validate_opening(entry["opening"], _vector3(entry["base_size"]))
		if not opening_error.is_empty():
			return "%s: %s" % [label, opening_error]
	if not entry.get("anchors") is Array or (entry["anchors"] as Array).is_empty():
		return "%s: anchors must be a non-empty array" % label
	var anchor_ids: Dictionary[String, bool] = {}
	for raw: Variant in entry["anchors"]:
		if not raw is Dictionary:
			return "%s: anchor must be an object" % label
		var anchor: Dictionary = raw
		var error := _validate_anchor(anchor)
		if not error.is_empty():
			return "%s: %s" % [label, error]
		var anchor_id: String = str(anchor["id"])
		if anchor_ids.has(anchor_id):
			return "%s: duplicate anchor %s" % [label, anchor_id]
		anchor_ids[anchor_id] = true
	return ""


func _validate_requirements(raw: Variant) -> String:
	if not raw is Array:
		return "requirements must be an array"
	for item: Variant in raw:
		if not item is Dictionary:
			return "requirement must be an object"
		var entry: Dictionary = item
		if not entry.get("item_id") is String or not _valid_id(entry["item_id"]):
			return "requirement item_id is invalid"
		if not _is_integer(entry.get("quantity"), 1, 1000000):
			return "requirement quantity must be a positive integer"
	return ""


func _validate_collision_boxes(raw: Variant) -> String:
	if not raw is Array or (raw as Array).is_empty():
		return "collision_boxes must be a non-empty array"
	for item: Variant in raw:
		if not item is Dictionary:
			return "collision box must be an object"
		var box: Dictionary = item
		if not _is_vector3(box.get("center")) or not _is_vector3(box.get("size")):
			return "collision box center and size must be three numbers"
		var size := _vector3(box["size"])
		if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0:
			return "collision box size must be positive"
	return ""


func _validate_opening(raw: Variant, base_size: Vector3) -> String:
	if not raw is Dictionary:
		return "opening must be an object"
	var opening: Dictionary = raw
	for key: String in ["width", "height", "sill"]:
		if not _is_number(opening.get(key)):
			return "opening.%s must be a number" % key
	var width := float(opening["width"])
	var height := float(opening["height"])
	var sill := float(opening["sill"])
	if width <= 0.0 or height <= 0.0 or sill < 0.0:
		return "opening dimensions must be positive"
	if width > base_size.x + 0.001 or sill + height > base_size.y + 0.001:
		return "opening must fit inside base_size"
	return ""


func _validate_anchor(anchor: Dictionary) -> String:
	var id: Variant = anchor.get("id")
	if not id is String or not _valid_id(id):
		return "invalid anchor ID"
	if not _is_vector3(anchor.get("position")):
		return "anchor %s position must be three numbers" % id
	if not _is_vector3(anchor.get("normal")):
		return "anchor %s normal must be three numbers" % id
	var normal := _vector3(anchor["normal"])
	if normal.length() < 0.99 or normal.length() > 1.01:
		return "anchor %s normal must be a unit vector" % id
	if anchor.has("tangent"):
		if not _is_vector3(anchor["tangent"]):
			return "anchor %s tangent must be three numbers" % id
		var tangent := _vector3(anchor["tangent"])
		if tangent.length() < 0.01:
			return "anchor %s tangent must not be zero" % id
	if anchor.has("span"):
		var span: Variant = anchor["span"]
		if not span is Array or (span as Array).size() != 2 \
				or not _is_vector3((span as Array)[0]) or not _is_vector3((span as Array)[1]):
			return "anchor %s span must be two 3D points" % id
		if _vector3((span as Array)[0]).is_equal_approx(_vector3((span as Array)[1])):
			return "anchor %s span must not be zero length" % id
	if not anchor.get("accepts") is Array or (anchor["accepts"] as Array).is_empty():
		return "anchor %s accepts must be a non-empty array" % id
	for role: Variant in anchor["accepts"]:
		if not role is String or not ROLES.has(role):
			return "anchor %s accepts unknown role" % id
	return ""


func _valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 64 or not "abcdefghijklmnopqrstuvwxyz".contains(id[0]):
		return false
	for character: String in id:
		if not ID_CHARACTERS.contains(character):
			return false
	return true


func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _is_integer(value: Variant, minimum: int, maximum: int) -> bool:
	if not _is_number(value):
		return false
	var number := float(value)
	return number >= minimum and number <= maximum and floor(number) == number


func _is_vector3(value: Variant) -> bool:
	if not value is Array or (value as Array).size() != 3:
		return false
	for component: Variant in value:
		if not _is_number(component):
			return false
	return true


func _vector3(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


func _reject(message: String) -> Error:
	last_error = message
	return ERR_INVALID_DATA
