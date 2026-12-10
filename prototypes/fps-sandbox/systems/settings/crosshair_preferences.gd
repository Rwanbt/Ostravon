class_name CrosshairPreferences
extends RefCounted

const SECTION = &"crosshair"
const DEFAULT_PRESET := "precision"
const PRESETS := {
	DEFAULT_PRESET: "Ostravon Precision", "green": "Ostravon Precision Green", "classic": "Ostravon Classic",
}
const CENTER_SHAPES := ["dot", "ring", "square", "diamond"]
const ARM_SHAPES := ["plus", "cross", "ring"]
const OPTICS_SHAPES := ["default", "dot", "ring", "plus", "cross", "t", "chevron"]
const NUMERIC_RANGES := {
	"radius": Vector2(1, 32), "length": Vector2(1, 64), "thickness": Vector2(0, 16),
	"waist_thickness": Vector2(0, 16), "waist_position": Vector2(0, 1), "tick_growth": Vector2(-8, 16),
	"gap": Vector2(0, 64), "opacity": Vector2(0, 1), "outline_opacity": Vector2(0, 1),
	"tip_thickness": Vector2(0, 16), "tick_count": Vector2(0, 12),
	"tick_spacing": Vector2(2, 64), "tick_length": Vector2(1, 64), "tick_thickness": Vector2(0.5, 8),
	"duration": Vector2(0.05, 0.6), "outline_thickness": Vector2(0, 8), "scale": Vector2(0.25, 3),
	"center_radius": Vector2(0.5, 16), "chevron_angle": Vector2(10, 80),
	"ring_radius": Vector2(1, 64), "ring_thickness": Vector2(0.25, 16), "tick_end_thickness": Vector2(0, 8),
}
## The scope aperture radius is 0.435 × the short screen side, about 313 reference
## units at any resolution; branch lengths up to it must stay reachable.
const SCOPE_RANGES := {"length": Vector2(1, 320), "gap": Vector2(0, 320), "ring_radius": Vector2(1, 320)}
## Keys older OSC1 writers emitted that no longer exist; tolerated on import only.
const _RETIRED_SHARE_KEYS := {"scope": ["fill_aperture"], "hitmarkers": ["critical_elimination"]}
const MAX_NAME_LENGTH := 32
const MAX_CUSTOM_PROFILES := 32
const _SHARE_PREFIX := "OSC1:"
const _MAX_SHARE_LENGTH := 8192
const _REQUIRED_SHARE_SECTIONS := ["ranged", "melee", "optics"]
const _CONTEXTS := ["ranged", "melee"]
const _LAYERS := ["center", "spread", "static"]
const _MELEE_RANGE_COLOR := Color(1.0, 0.35, 0.25)
## A zero waist adds nothing: the branch stays the straight shape between its two ends.
const _WAIST := {"waist_thickness": 0.0, "waist_position": 0.5}
const _PRECISION_GREEN := Color(0.0, 1.0, 0.0)
const _CLASSIC_FOREGROUND := Color(0.97, 0.99, 1.0)
const _CLASSIC_OUTLINE := Color(0.03, 0.04, 0.055)
## Historic red dot of the scope sight, kept by Classic for pixel parity.
const CLASSIC_SCOPE_DOT := Color(0.94, 0.17, 0.08)
const CLASSIC_SCOPE_INK := Color(0.07, 0.08, 0.08)


static func preset(id: String) -> Dictionary:
	var profile := _precision()
	if id == "green":
		for layer: String in _LAYERS:
			profile["ranged"][layer]["color"] = _PRECISION_GREEN
		profile["optics"]["color"] = _PRECISION_GREEN
		for key: String in ["color", "center_color", "ring_color", "tick_color"]:
			profile["scope"][key] = _PRECISION_GREEN
			if profile["optics"].has(key):
				profile["optics"][key] = _PRECISION_GREEN
	elif id == "classic":
		profile["ranged"] = {
			"dynamic": true,
			"center": _center(false, 1.0, 1.0, 1.0, 1.0),
			"spread": _arms(true, 6.0, 1.6, 2.0, 1.0, 1.0, 1.0),
			"static": _arms(false, 18.0, 4.0, 10.0, 0.8, 0.01, 1.0),
		}
		for layer: String in _LAYERS:
			profile["ranged"][layer]["color"] = _CLASSIC_FOREGROUND
			profile["ranged"][layer]["outline_color"] = _CLASSIC_OUTLINE
		profile["melee"]["custom"] = false
		profile["optics"] = _optic(Color.WHITE, "default", 1.0)
		profile["optics"]["override_color"] = false
		profile["scope"]["override_color"] = false
		profile["scope"]["scale"] = 1.0
		profile["scope"]["center_color"] = CLASSIC_SCOPE_DOT
		profile["scope"]["tick_color"] = CLASSIC_SCOPE_INK
	return profile


## Factory profile, captured from the maintainer's in-game playtest session.
## Values are literal on purpose: this is a product artefact reviewed against the
## reference captures, so a change here must be a deliberate factory-default change.
static func _precision() -> Dictionary:
	return {
		"ranged": {
			"dynamic": false,
			"center": _center(true, 1.0, 0.95, 0.2, 0.0),
			"spread": _tapered(true, "plus", {"length": 10.0, "gap": 12.0, "thickness": 1.5,
				"tip_thickness": 0.0, "opacity": 0.35, "outline_opacity": 0.25, "outline_thickness": 0.0}),
			"static": _tapered(true, "plus", {"length": 8.0, "gap": 8.0, "thickness": 1.0,
				"tip_thickness": 0.5, "waist_thickness": 2.0, "waist_position": 0.2,
				"opacity": 0.85, "outline_opacity": 0.01, "outline_thickness": 1.0}),
		},
		"melee": {
			"custom": true, "dynamic": false,
			"range_color_enabled": true, "range_color": _MELEE_RANGE_COLOR,
			"center": _center(true, 6.0, 0.85, 0.85, 0.0).merged({"shape": "ring"}, true),
			"spread": _tapered(true, "ring", {"length": 12.0, "gap": 2.0, "thickness": 3.0,
				"tip_thickness": 3.0, "opacity": 0.35, "outline_opacity": 0.25, "outline_thickness": 0.0}),
			"static": _tapered(false, "plus", {"length": 18.0, "gap": 10.0, "thickness": 4.0,
				"tip_thickness": 4.0, "opacity": 0.8, "outline_opacity": 0.01, "outline_thickness": 1.0}),
		},
		"hitmarkers": {
			"hit": _marker(Color.WHITE, 7.07, 0.16),
			"head": _marker(Color(1.0, 0.58, 0.26), 7.07, 0.16),
			"critical": _marker(Color(1.0, 0.81, 0.33), 8.0, 0.20),
			"elimination": _marker(Color(1.0, 0.38, 0.42), 9.0, 0.24),
		},
		"optics": _optic(Color.GREEN, "dot", 0.75).merged({
			"opacity": 0.8, "gap": 10.0, "length": 10.0, "thickness": 0.8, "tip_thickness": 0.0,
			"waist_thickness": 1.0, "waist_position": 0.2,
		}, true),
		"scope": _optic(Color.BLACK, "plus", 1.0).merged({
			"override_color": true, "opacity": 1.0, "gap": 0.0, "length": 320.0,
			"thickness": 0.0, "tip_thickness": 0.25, "waist_thickness": 1.0, "waist_position": 0.2,
			"ring_color": Color.WHITE, "center_enabled": true, "center_color": Color.GREEN,
			"center_radius": 0.75, "ticks_enabled": true, "ticks_in_front": true,
			"tick_count": 6.0, "tick_spacing": 18.0, "tick_length": 10.0, "tick_growth": 1.0,
			"tick_thickness": 0.5, "tick_end_thickness": 0.5, "tick_color": Color.BLACK,
		}, true),
	}


## Branch layer built from explicit dimensions, on the factory white ink.
static func _tapered(enabled: bool, shape: String, dimensions: Dictionary) -> Dictionary:
	var layer := _ink(enabled, dimensions.get("opacity", 1.0),
		dimensions.get("outline_opacity", 1.0), dimensions.get("outline_thickness", 0.0))
	layer.merge({"shape": shape, "length": dimensions["length"], "thickness": dimensions["thickness"],
		"tip_thickness": dimensions.get("tip_thickness", dimensions["thickness"]),
		"gap": dimensions["gap"], "waist_thickness": dimensions.get("waist_thickness", 0.0),
		"waist_position": dimensions.get("waist_position", 0.5)}, true)
	return layer


## Every optic shares one schema: the symbol, its outline, an optional ring and centre dot.
static func _optic(tint: Color, shape: String, scale: float) -> Dictionary:
	return {"override_color": true, "color": tint, "opacity": 1.0, "shape": shape, "scale": scale,
		"thickness": 1.4, "tip_thickness": 1.4, "length": 5.0, "gap": 2.0, "chevron_angle": 45.0,
		"outline_color": Color.BLACK, "outline_opacity": 1.0, "outline_thickness": 0.0,
		"ring_enabled": false, "ring_color": tint, "ring_radius": 6.0, "ring_thickness": 1.0,
		"center_enabled": false, "center_color": tint, "center_radius": 1.35,
	}.merged(_WAIST)


static func _marker(tint: Color, length: float, duration: float) -> Dictionary:
	var style := _arms(true, length, 2.0, 5.66, 0.85, 1.0, 0.0)
	style["shape"] = "cross"
	# Pointed tips keep the small marker readable over a busy scene.
	style["tip_thickness"] = 0.0
	style["color"] = tint
	style["outline_color"] = _CLASSIC_OUTLINE
	style["duration"] = duration
	return style


static func _center(enabled: bool, radius: float, opacity: float, edge_alpha: float, edge_width: float) -> Dictionary:
	var layer := _ink(enabled, opacity, edge_alpha, edge_width)
	layer["shape"] = CENTER_SHAPES[0]
	layer["radius"] = radius
	return layer


static func _arms(enabled: bool, length: float, thickness: float, gap: float, opacity: float, edge_alpha: float, edge_width: float) -> Dictionary:
	var layer := _ink(enabled, opacity, edge_alpha, edge_width)
	layer.merge({"shape": ARM_SHAPES[0], "length": length, "thickness": thickness, "tip_thickness": thickness, "gap": gap})
	layer.merge(_WAIST)
	return layer


static func _ink(enabled: bool, opacity: float, edge_alpha: float, edge_width: float) -> Dictionary:
	return {
		"enabled": enabled, "color": Color.WHITE, "opacity": opacity,
		"outline_color": Color.BLACK, "outline_opacity": edge_alpha, "outline_thickness": edge_width,
	}


## Repairs known fields against factory defaults; unknown fields never enter the profile.
static func sanitize(value: Variant) -> Dictionary:
	var source := _dictionary(value)
	var profile := preset(DEFAULT_PRESET)
	for context: String in _CONTEXTS:
		var input := _dictionary(source.get(context))
		var output: Dictionary = profile[context]
		output["dynamic"] = _boolean(input.get("dynamic"), output["dynamic"])
		if context == "melee":
			output["custom"] = _boolean(input.get("custom"), output["custom"])
			output["range_color_enabled"] = _boolean(input.get("range_color_enabled"), output["range_color_enabled"])
			output["range_color"] = _color(input.get("range_color"), output["range_color"])
		for layer: String in _LAYERS:
			var shapes := CENTER_SHAPES if layer == "center" else ARM_SHAPES
			_sanitize_style(_dictionary(input.get(layer)), output[layer], shapes, layer != "center")
	var markers := _dictionary(source.get("hitmarkers"))
	for outcome: String in profile["hitmarkers"]:
		_sanitize_style(_dictionary(markers.get(outcome)), profile["hitmarkers"][outcome], ARM_SHAPES, true)
	_sanitize_style(_dictionary(source.get("optics")), profile["optics"], OPTICS_SHAPES)
	_sanitize_style(_dictionary(source.get("scope")), profile["scope"], OPTICS_SHAPES, false, "scope")
	return profile


## Valid bounds of a numeric field; the scope allows branches long enough to reach its edge.
static func range_for(section: String, key: String) -> Vector2:
	if section == "scope" and SCOPE_RANGES.has(key):
		return SCOPE_RANGES[key]
	return NUMERIC_RANGES[key]


static func _sanitize_style(input: Dictionary, output: Dictionary, shapes: Array,
		uniform_legacy: bool = false, section: String = "") -> void:
	for key: String in output:
		var candidate: Variant = input.get(key)
		if NUMERIC_RANGES.has(key):
			var fallback: float = output[key]
			# A legacy branch had one uniform width: its saved thickness is the tip.
			# Only a payload that actually carries a thickness is treated as legacy,
			# so loading the factory defaults never alters their pointed tips.
			if key == "tip_thickness" and uniform_legacy and input.has("thickness"):
				fallback = _number(input.get("thickness"), output["thickness"], NUMERIC_RANGES["thickness"])
			output[key] = _number(candidate, fallback, range_for(section, key))
		elif key == "shape":
			if candidate is String and shapes.has(candidate):
				output[key] = candidate
		elif output[key] is Color:
			output[key] = _color(candidate, output[key])
		else:
			output[key] = _boolean(candidate, output[key])


static func _dictionary(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _boolean(value: Variant, fallback: bool) -> bool:
	return value if value is bool else fallback


static func _number(value: Variant, fallback: float, limits: Vector2) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		return clampf(float(value), limits.x, limits.y)
	return fallback


static func _color(value: Variant, fallback: Color) -> Color:
	if value is String and value.length() <= 9 and Color.html_is_valid(value):
		value = Color.html(value)
	if value is Array and value.size() == 3:
		for channel: Variant in value:
			if not (channel is float or channel is int) or not is_finite(float(channel)):
				return fallback
		value = Color(float(value[0]), float(value[1]), float(value[2]))
	if not value is Color:
		return fallback
	var channels := Vector2(0, 1)
	# Layer opacity owns transparency, independent of the RGB picker.
	return Color(_number(value.r, fallback.r, channels), _number(value.g, fallback.g, channels),
		_number(value.b, fallback.b, channels))


## Normalizes a display name; empty means invalid rather than an implicit rename.
static func sanitize_name(value: Variant) -> String:
	if not value is String or value.length() > MAX_NAME_LENGTH:
		return ""
	for index in value.length():
		var point: int = value.unicode_at(index)
		if point < 32 or (point >= 127 and point <= 159) or point == 8232 or point == 8233:
			return ""
	return value.strip_edges()


static func sanitize_custom_profiles(value: Variant) -> Dictionary:
	var result := {}
	var input := _dictionary(value)
	for key: Variant in input:
		var label := sanitize_name(key)
		if not label.is_empty() and not result.has(label) and input[key] is Dictionary:
			result[label] = sanitize(input[key])
			if result.size() == MAX_CUSTOM_PROFILES:
				break
	return result


## Emits JSON-safe RGB triplets without the quantization of hexadecimal serialization.
static func to_data(value: Variant) -> Dictionary:
	var profile := sanitize(value)
	_colors_to_data(profile)
	return profile


static func _colors_to_data(values: Dictionary) -> void:
	for key: Variant in values:
		if values[key] is Color:
			values[key] = _rgb_data(values[key])
		elif values[key] is Dictionary:
			_colors_to_data(values[key])


static func _rgb_data(color: Color) -> Array:
	return [color.r, color.g, color.b]


static func encode_share(value: Variant) -> String:
	return _SHARE_PREFIX + Marshalls.utf8_to_base64(JSON.stringify(_share_numbers(to_data(value))))


# Fixed-point integers avoid floating-point parser differences across Godot builds.
const _SHARE_UNITS := 1000000.0


static func _share_numbers(value: Variant, unpack: bool = false) -> Variant:
	if value is Dictionary:
		var result := {}
		for key: Variant in value:
			result[key] = _share_numbers(value[key], unpack)
		return result
	if value is Array:
		return value.map(func(item: Variant) -> Variant: return _share_numbers(item, unpack))
	if value is float or value is int:
		return float(value) / _SHARE_UNITS if unpack else roundi(float(value) * _SHARE_UNITS)
	return value


## Rejects malformed or unknown-version codes without applying any defaults to the caller's state.
static func decode_share(code: String) -> Dictionary:
	if code.length() > _MAX_SHARE_LENGTH:
		return {}
	var cleaned := code.strip_edges()
	if not cleaned.begins_with(_SHARE_PREFIX):
		return {}
	var encoded := cleaned.substr(_SHARE_PREFIX.length())
	var grammar := RegEx.create_from_string("\\A(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?\\z")
	if encoded.is_empty() or grammar.search(encoded) == null:
		return {}
	var bytes := Marshalls.base64_to_raw(encoded)
	if bytes.is_empty() or Marshalls.raw_to_base64(bytes) != encoded:
		return {}
	var json := bytes.get_string_from_utf8()
	if json.to_utf8_buffer() != bytes:
		return {}
	var parser := JSON.new()
	if parser.parse(json) != OK or not parser.data is Dictionary:
		return {}
	# Every OSC1 writer emitted these sections; a code without them is not a profile.
	for section: String in _REQUIRED_SHARE_SECTIONS:
		if not parser.data.get(section) is Dictionary:
			return {}
	var profile := sanitize(_share_numbers(parser.data, true))
	var canonical := to_data(profile)
	_keep_supplied_fields(parser.data, canonical)
	_restore_retired_fields(parser.data, canonical)
	if _SHARE_PREFIX + Marshalls.utf8_to_base64(JSON.stringify(_share_numbers(canonical))) != cleaned:
		return {}
	return profile


# Retired fields are discarded from the profile, but echoing them keeps the
# byte-exact canonical check valid for codes written before their removal.
static func _restore_retired_fields(source: Dictionary, canonical: Dictionary) -> void:
	for section: String in _RETIRED_SHARE_KEYS:
		var supplied := _dictionary(source.get(section))
		if not canonical.has(section):
			continue
		for key: String in _RETIRED_SHARE_KEYS[section]:
			if supplied.has(key):
				canonical[section][key] = _share_numbers(supplied[key], true)


# Older OSC1 writers omit fields added later; every supplied value is still checked strictly.
static func _keep_supplied_fields(source: Dictionary, canonical: Dictionary) -> void:
	for key: Variant in canonical.keys():
		if not source.has(key):
			canonical.erase(key)
		elif canonical[key] is Dictionary and source[key] is Dictionary:
			_keep_supplied_fields(source[key], canonical[key])
