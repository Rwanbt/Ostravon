extends RefCounted
## Surface-only identity; UV marks are attached to the canonical mesh.

const COLORS: Dictionary[String, Color] = {
	"lip_color": Color("#ad6661"),
	"freckle_color": Color("#79503b"),
	"mole_color": Color("#51352d"),
	"scar_color": Color("#cb9c91"),
}
const RANGES: Dictionary[String, Vector3] = {
	"undertone": Vector3(-1, 1, 0), "flush": Vector3(0, 1, 0.12),
	"lip_tint": Vector3(0, 1, 0), "lip_roughness": Vector3(0.25, 0.85, 0.53),
	"roughness": Vector3(0.3, 0.85, 0.58), "subsurface": Vector3(0, 1, 0.28),
	"pores": Vector3(0, 1, 0.35), "mottling": Vector3(0, 1, 0.16),
	"wrinkles": Vector3(0, 1, 0), "freckles": Vector3(0, 1, 0),
	"mole_strength": Vector3(0, 1, 0), "mole_x": Vector3(-1, 1, -0.5),
	"mole_y": Vector3(-1, 1, -0.1), "mole_size": Vector3(0.5, 2.5, 1),
	"scar_strength": Vector3(0, 1, 0), "scar_x": Vector3(-1, 1, 0.55),
	"scar_y": Vector3(-1, 1, -0.1), "scar_length": Vector3(0.5, 2.5, 1),
	"scar_width": Vector3(0.5, 2.0, 1), "scar_angle": Vector3(-180, 180, 30),
}

var colors: Dictionary[String, Color] = COLORS.duplicate()
var values: Dictionary[String, float] = {}


func _init() -> void:
	for key: String in RANGES:
		set_value(key, RANGES[key].z)


func set_value(key: String, value: float) -> bool:
	if not RANGES.has(key) or not is_finite(value):
		return false
	var limits: Vector3 = RANGES[key]
	if value < limits.x - 0.000001 or value > limits.y + 0.000001:
		return false
	# Canonicalize Vector3's float32 bounds/defaults to stable JSON decimals.
	values[key] = roundf(clampf(value, limits.x, limits.y) * 1000000.0) / 1000000.0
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
	var candidate: RefCounted = load("res://systems/character/surface/human_skin_style.gd").new()
	for key: String in COLORS:
		var value: Variant = data.get(key)
		if not value is String or value.length() != 6 or not Color.html_is_valid(value):
			return false
		candidate.colors[key] = Color.html(value)
	for key: String in RANGES:
		var value: Variant = data.get(key)
		if not (value is float or value is int) or not candidate.set_value(key, float(value)):
			return false
	colors = candidate.colors
	values = candidate.values
	return true
