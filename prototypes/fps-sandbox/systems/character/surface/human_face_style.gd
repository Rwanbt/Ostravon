extends RefCounted
## Surface appearance is independent from anatomical morph parameters.

const COLORS: Dictionary[String, Color] = {
	"iris_l": Color("#687b60"), "iris_r": Color("#687b60"),
	"brow_color": Color("#4b3023"), "lash_color": Color("#30201a"),
}
const RANGES: Dictionary[String, Vector3] = {
	"iris_scale_l": Vector3(0.85, 1.15, 1.0), "iris_scale_r": Vector3(0.85, 1.15, 1.0),
	"pupil_scale_l": Vector3(0.7, 1.4, 1.0), "pupil_scale_r": Vector3(0.7, 1.4, 1.0),
	"brow_opacity": Vector3(0.0, 1.0, 1.0), "lash_opacity": Vector3(0.0, 1.0, 1.0),
}

var colors: Dictionary[String, Color] = COLORS.duplicate()
var values: Dictionary[String, float] = {}


func _init() -> void:
	for key: String in RANGES:
		values[key] = RANGES[key].z


func set_value(key: String, value: float) -> bool:
	if not RANGES.has(key) or not is_finite(value):
		return false
	var limits: Vector3 = RANGES[key]
	if value < limits.x - 0.000001 or value > limits.y + 0.000001:
		return false
	values[key] = clampf(value, limits.x, limits.y)
	return true


func to_dictionary() -> Dictionary:
	var result: Dictionary = {}
	for key: String in COLORS:
		result[key] = colors[key].to_html(false)
	for key: String in RANGES:
		result[key] = values[key]
	return result


func read_dictionary(data: Variant) -> bool:
	if not data is Dictionary or data.size() != COLORS.size() + RANGES.size():
		return false
	for key: String in COLORS:
		var value: Variant = data.get(key)
		if not value is String or value.length() != 6 or not Color.html_is_valid(value):
			return false
		colors[key] = Color.html(value)
	for key: String in RANGES:
		var value: Variant = data.get(key)
		if not (value is float or value is int) or not set_value(key, float(value)):
			return false
	return true
