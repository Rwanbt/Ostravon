extends RefCounted
## Independent, continuous grooming parameters; bald is the migration default.

const COLORS: Dictionary[String, Color] = {
	"hair_color": Color("#38271e"), "hair_tip_color": Color("#594031"),
	"beard_color": Color("#463024"), "moustache_color": Color("#463024"),
}
const TYPES: Array[String] = ["1 · Straight", "2A · Loose waves", "2B · Waves", "2C · Strong waves", "3A · Loose curls", "3B · Ringlets", "3C · Tight curls", "4A · Coils", "4B · Tight coils", "4C · Very tight coils"]
const SCULPT_REGIONS: Array[String] = ["front", "crown", "back", "left", "right", "front_left", "front_right"]
const V7_RANGES: Dictionary[String, Vector3] = {
		"hair_drape_split": Vector3(0, 1, 0), "hair_drape_sweep": Vector3(-1, 1, 0),
	"hair_sculpt_front_left_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_left_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_left_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_left_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_left_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_left_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_type": Vector3(0, 9, 0),
	"hair_weight": Vector3(0.1, 2.0, 1),
	"hair_gravity": Vector3(0, 2, 1),
	"hair_stiffness": Vector3(0, 1, 0.25),
	"hair_clump": Vector3(0, 1, 0.5),
	"hair_frizz": Vector3(0, 1, 0.1),
	"hair_face_drape": Vector3(0, 1, 0),
	"hair_curl_scale": Vector3(0.5, 2, 1),
	"beard_type": Vector3(0, 9, 0),
	"beard_weight": Vector3(0.1, 2, 1),
	"beard_gravity": Vector3(0, 2, 1),
	"beard_stiffness": Vector3(0, 1, 0.25),
	"moustache_type": Vector3(0, 9, 0),
	"moustache_weight": Vector3(0.1, 2, 1),
	"moustache_gravity": Vector3(0, 2, 1),
	"moustache_stiffness": Vector3(0, 1, 0.25),
	"hair_sculpt_front_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_tip_z": Vector3(-0.2, 0.2, 0),
}
const NEW_RANGES: Dictionary[String, Vector3] = {
	"hair_front_length": Vector3(0.05, 2.0, 1),
	"hair_back_length": Vector3(0.05, 2.0, 1),
	"hair_crown_length": Vector3(0.05, 2.0, 1),
	"hair_fade": Vector3(0, 1, 0), "hair_fade_height": Vector3(0, 1, 0.5),
	"hair_strip": Vector3(0, 1, 0), "hair_strip_width": Vector3(0.12, 1, 0.5),
	"hair_fringe": Vector3(0, 1, 0), "hair_fringe_sweep": Vector3(-1, 1, 0),
	"hair_back_sweep": Vector3(0, 1, 0), "hair_spike": Vector3(0, 1, 0),
	"beard_cheek_line": Vector3(0, 1, 1), "beard_neck_line": Vector3(0, 1, 0),
	"beard_width": Vector3(0.12, 1, 1), "beard_goatee": Vector3(0, 1, 0),
	"beard_chin_length": Vector3(0.2, 2.5, 1), "beard_side_length": Vector3(0.05, 2, 1),
	"beard_point": Vector3(0, 1, 0), "beard_soul_patch": Vector3(0, 1, 0),
	"moustache_width": Vector3(0.25, 1, 1), "moustache_center_gap": Vector3(0, 1, 0),
	"moustache_tip_length": Vector3(0.3, 3, 1), "moustache_tip_lift": Vector3(-1, 1, 0),
}
const RANGES: Dictionary[String, Vector3] = {
		"hair_drape_split": Vector3(0, 1, 0), "hair_drape_sweep": Vector3(-1, 1, 0),
	"hair_sculpt_front_left_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_left_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_left_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_left_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_left_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_left_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_right_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_type": Vector3(0, 9, 0),
	"hair_weight": Vector3(0.1, 2.0, 1),
	"hair_gravity": Vector3(0, 2, 1),
	"hair_stiffness": Vector3(0, 1, 0.25),
	"hair_clump": Vector3(0, 1, 0.5),
	"hair_frizz": Vector3(0, 1, 0.1),
	"hair_face_drape": Vector3(0, 1, 0),
	"hair_curl_scale": Vector3(0.5, 2, 1),
	"beard_type": Vector3(0, 9, 0),
	"beard_weight": Vector3(0.1, 2, 1),
	"beard_gravity": Vector3(0, 2, 1),
	"beard_stiffness": Vector3(0, 1, 0.25),
	"moustache_type": Vector3(0, 9, 0),
	"moustache_weight": Vector3(0.1, 2, 1),
	"moustache_gravity": Vector3(0, 2, 1),
	"moustache_stiffness": Vector3(0, 1, 0.25),
	"hair_sculpt_front_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_front_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_crown_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_back_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_left_tip_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_mid_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_mid_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_mid_z": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_tip_x": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_tip_y": Vector3(-0.2, 0.2, 0),
	"hair_sculpt_right_tip_z": Vector3(-0.2, 0.2, 0),

	"hair_density": Vector3(0, 1, 0), "hair_length": Vector3(0.005, 0.28, 0.045),
	"hair_thickness": Vector3(0.5, 1.8, 1), "hair_curl": Vector3(0, 1, 0.15),
	"hair_volume": Vector3(0, 1, 0.4), "hair_sweep": Vector3(-1, 1, 0.2),
	"hair_part": Vector3(-1, 1, 0), "hairline": Vector3(0, 1, 0.15),
	"temple_recession": Vector3(0, 1, 0), "side_length": Vector3(0.05, 1, 0.55),
	"hair_grey": Vector3(0, 1, 0), "hair_roughness": Vector3(0.25, 0.85, 0.48),
	"beard_density": Vector3(0, 1, 0), "beard_length": Vector3(0.002, 0.12, 0.025),
	"beard_thickness": Vector3(0.5, 1.8, 1), "beard_curl": Vector3(0, 1, 0.2),
	"beard_cheek": Vector3(0, 1, 0.8), "beard_chin": Vector3(0, 1, 1),
	"beard_sideburn": Vector3(0, 1, 0.75), "beard_grey": Vector3(0, 1, 0),
	"moustache_density": Vector3(0, 1, 0), "moustache_length": Vector3(0.002, 0.07, 0.015),
	"moustache_thickness": Vector3(0.5, 1.8, 1), "moustache_curl": Vector3(0, 1, 0.1),
	"moustache_sweep": Vector3(0, 1, 0.45), "moustache_grey": Vector3(0, 1, 0),
	"hair_front_length": Vector3(0.05, 2.0, 1),
	"hair_back_length": Vector3(0.05, 2.0, 1),
	"hair_crown_length": Vector3(0.05, 2.0, 1),
	"hair_fade": Vector3(0, 1, 0), "hair_fade_height": Vector3(0, 1, 0.5),
	"hair_strip": Vector3(0, 1, 0), "hair_strip_width": Vector3(0.12, 1, 0.5),
	"hair_fringe": Vector3(0, 1, 0), "hair_fringe_sweep": Vector3(-1, 1, 0),
	"hair_back_sweep": Vector3(0, 1, 0), "hair_spike": Vector3(0, 1, 0),
	"beard_cheek_line": Vector3(0, 1, 1), "beard_neck_line": Vector3(0, 1, 0),
	"beard_width": Vector3(0.12, 1, 1), "beard_goatee": Vector3(0, 1, 0),
	"beard_chin_length": Vector3(0.2, 2.5, 1), "beard_side_length": Vector3(0.05, 2, 1),
	"beard_point": Vector3(0, 1, 0), "beard_soul_patch": Vector3(0, 1, 0),
	"moustache_width": Vector3(0.25, 1, 1), "moustache_center_gap": Vector3(0, 1, 0),
	"moustache_tip_length": Vector3(0.3, 3, 1), "moustache_tip_lift": Vector3(-1, 1, 0),
}

var colors: Dictionary[String, Color] = COLORS.duplicate()
var values: Dictionary[String, float] = {}
const MAX_STROKES: int = 64
const ROOT_COUNT: int = 3560
var strokes: Array = []


func _init() -> void:
	for key: String in RANGES:
		set_value(key, RANGES[key].z)


func set_value(key: String, value: float) -> bool:
	if not RANGES.has(key) or not is_finite(value):
		return false
	var limits: Vector3 = RANGES[key]
	if key.ends_with("_type") and not is_equal_approx(value,roundf(value)):
		return false
	if value < limits.x - 0.000001 or value > limits.y + 0.000001:
		return false
	values[key] = roundf(clampf(value, limits.x, limits.y) * 1000000.0) / 1000000.0
	return true


func to_dictionary() -> Dictionary:
	var result: Dictionary = {}
	for key: String in COLORS:
		result[key] = colors[key].to_html(false)
	for key: String in RANGES:
		result[key] = values[key]
	result["strokes"] = strokes.duplicate(true)
	return result


func read_dictionary(data: Variant, version: int = 7) -> bool:
	var omitted: int = (NEW_RANGES.size() if version == 5 else 0) + (V7_RANGES.size() if version < 7 else 0)
	if not data is Dictionary or data.size() != COLORS.size() + RANGES.size() - omitted + (1 if version>=7 else 0):
		return false
	var candidate: RefCounted = load("res://systems/character/groom/data/human_hair_style.gd").new()
	for key: String in COLORS:
		var value: Variant = data.get(key)
		if not value is String or value.length() != 6 or not Color.html_is_valid(value):
			return false
		candidate.colors[key] = Color.html(value)
	for key: String in RANGES:
		if (version == 5 and NEW_RANGES.has(key)) or (version < 7 and V7_RANGES.has(key)):
			continue
		var value: Variant = data.get(key)
		if not (value is float or value is int) or not candidate.set_value(key, float(value)):
			return false
	if version>=7:
		var edits: Variant = data.get("strokes")
		if not edits is Array or edits.size()>MAX_STROKES:
			return false
		for edit: Variant in edits:
			if not candidate.add_stroke(edit):
				return false
	strokes = candidate.strokes
	colors = candidate.colors
	values = candidate.values
	return true


func add_stroke(edit: Variant) -> bool:
	if strokes.size()>=MAX_STROKES or not edit is Array or edit.size()!=6:
		return false
	var clean: Array = []
	for value: Variant in edit:
		if not (value is float or value is int) or not is_finite(float(value)):
			return false
		clean.append(roundf(float(value)*1000000.0)/1000000.0)
	if clean[0]!=floorf(clean[0]) or clean[0]<0 or clean[0]>=ROOT_COUNT or clean[1]<0.01 or clean[1]>0.08:
		return false
	if absf(clean[2])>0.2 or absf(clean[3])>0.2 or absf(clean[4])>0.2 or absf(clean[5])>0.15:
		return false
	strokes.append(clean)
	return true
