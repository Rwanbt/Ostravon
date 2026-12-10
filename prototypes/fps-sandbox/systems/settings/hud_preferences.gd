extends RefCounted

## Optional section of the existing preferences format. Positions represent
## the fraction of available screen travel, not pixel coordinates.

const ELEMENTS := {
	"health": ["Vie et score"],
	"armor": ["Protection"],
	"stamina": ["Endurance"],
	"weapon": ["Arme et munitions"],
	"compass": ["Boussole"],
	"minimap": ["Minicarte"],
	"notice": ["Notifications de session"],
	"hints": ["Aide des commandes"],
	"loadout": ["Emplacements d’armes"],
}
const MAX_CUSTOM_PROFILES := 32
const MAX_NAME_LENGTH := 32
const SHARE_PREFIX := "OSH1:"
const MAX_SHARE_LENGTH := 8192
const SCALE_MIN := 0.5
const SCALE_MAX := 1.5


static func defaults() -> Dictionary:
	# Factory layout captured from the maintainer’s approved playtest.
	return {
		"enabled": true, "opacity": 0.99, "scale": 1.0,
		"map_range": 40.0, "map_rotate": false, "map_shape": "square", "map_background": 0.5,
		"elements": {
			"health": {"opacity": 1.0, "scale": 0.7, "visible": true, "x": 0.0, "y": 0.9377201795578},
			"armor": {"opacity": 1.0, "scale": 0.7, "visible": true, "x": 0.0, "y": 1.0},
			"stamina": {"opacity": 1.0, "scale": 0.7, "visible": true, "x": 0.5, "y": 1.0},
			"weapon": {"opacity": 1.0, "scale": 0.5, "visible": true, "x": 1.0, "y": 1.0},
			"compass": {"opacity": 1.0, "scale": 0.7, "visible": true, "x": 0.5, "y": 0.0},
			"minimap": {"opacity": 1.0, "scale": 0.6, "visible": true, "x": 1.0, "y": 0.0},
			"notice": {"opacity": 1.0, "scale": 0.8, "visible": true, "x": 0.5, "y": 0.15},
			"hints": {"opacity": 1.0, "scale": 1.0, "visible": false, "x": 0.0, "y": 0.0},
			"loadout": {"opacity": 1.0, "scale": 0.6, "visible": false, "x": 1.0, "y": 0.84},
		},
	}


static func sanitize(raw: Variant) -> Dictionary:
	var result := defaults()
	if not raw is Dictionary:
		return result
	result["enabled"] = _bool(raw.get("enabled"), true)
	result["opacity"] = _number(raw.get("opacity"), result["opacity"], 0.0, 1.0)
	result["scale"] = _number(raw.get("scale"), 1.0, SCALE_MIN, SCALE_MAX)
	result["map_range"] = _number(raw.get("map_range"), 40.0, 15.0, 100.0)
	result["map_rotate"] = _bool(raw.get("map_rotate"), false)
	result["map_shape"] = raw.get("map_shape") if raw.get("map_shape") in ["square", "circle"] else "square"
	result["map_background"] = _number(raw.get("map_background"), 0.5, 0.0, 1.0)
	var elements: Variant = raw.get("elements")
	if not elements is Dictionary:
		return result
	for key: String in ELEMENTS:
		var input: Variant = elements.get(key)
		if not input is Dictionary:
			continue
		var element: Dictionary = result["elements"][key]
		element["visible"] = _bool(input.get("visible"), element["visible"])
		element["opacity"] = _number(input.get("opacity"), 1.0, 0.0, 1.0)
		element["scale"] = _number(input.get("scale"), element["scale"], SCALE_MIN, SCALE_MAX)
		element["x"] = _number(input.get("x"), element["x"], 0.0, 1.0)
		element["y"] = _number(input.get("y"), element["y"], 0.0, 1.0)
	return result


static func _bool(value: Variant, fallback: bool) -> bool:
	return value if value is bool else fallback


static func _number(value: Variant, fallback: float, minimum: float, maximum: float) -> float:
	return clampf(float(value), minimum, maximum) if SettingsValues.is_finite_number(value) else fallback

static func sanitize_name(value: Variant) -> String:
	if not value is String or value.length() > MAX_NAME_LENGTH:
		return ""
	for index in value.length():
		var point: int = value.unicode_at(index)
		if point < 32 or (point >= 127 and point <= 159) or point in [8232, 8233]:
			return ""
	return value.strip_edges()


static func sanitize_custom_profiles(raw: Variant) -> Dictionary:
	var result := {}
	if not raw is Dictionary:
		return result
	for key in raw:
		var name := sanitize_name(key)
		if not name.is_empty() and not result.has(name) and raw[key] is Dictionary:
			result[name] = sanitize(raw[key])
		if result.size() >= MAX_CUSTOM_PROFILES:
			break
	return result


static func encode_share(profile: Dictionary) -> String:
	return SHARE_PREFIX + Marshalls.utf8_to_base64(JSON.stringify(sanitize(profile), "", true, true))


static func decode_share(code: String) -> Dictionary:
	if code.length() > MAX_SHARE_LENGTH:
		return {}
	var cleaned := code.strip_edges()
	if not cleaned.begins_with(SHARE_PREFIX):
		return {}
	var encoded := cleaned.substr(SHARE_PREFIX.length())
	var grammar := RegEx.create_from_string(r"\A(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?\z")
	if encoded.is_empty() or grammar.search(encoded) == null:
		return {}
	var bytes := Marshalls.base64_to_raw(encoded)
	if bytes.is_empty() or Marshalls.raw_to_base64(bytes) != encoded:
		return {}
	# Reject invalid UTF-8 before conversion (to avoid logging a malformed
	# external share as an engine error). Exported HUD JSON is ASCII.
	for byte in bytes:
		if byte > 127:
			return {}
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_ascii()) != OK:
		return {}
	var raw: Variant = parser.data
	if not raw is Dictionary or not raw.get("elements") is Dictionary:
		return {}
	for key in ELEMENTS:
		var element: Variant = raw["elements"].get(key)
		if not element is Dictionary:
			return {}
		for field in ["opacity", "scale", "x", "y"]:
			if not SettingsValues.is_finite_number(element.get(field)):
				return {}
		if not element.get("visible") is bool:
			return {}
	for field in ["opacity", "scale", "map_range", "map_background"]:
		if not SettingsValues.is_finite_number(raw.get(field)):
			return {}
	if not raw.get("enabled") is bool or not raw.get("map_rotate") is bool or not raw.get("map_shape") in ["square", "circle"]:
		return {}
	return sanitize(raw)
