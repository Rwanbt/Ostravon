extends RefCounted
## Opt-in artistic RGB absorption and anisotropic R/TT/TRT-inspired lobes.
## Not calibrated spectral transport or a multiple-scattering model.
const SHADER = preload("res://systems/character/groom/rendering/hair_fiber_advanced.gdshader")
const DEFAULT_COLOR: Color = Color(0.35,0.22,0.13,1.0)
const DEFAULTS: Dictionary = {
	"color":DEFAULT_COLOR,"melanin":0.45,"redness":0.2,
	"primary_roughness":0.28,"secondary_roughness":0.46,
	"primary_shift":0.12,"secondary_shift":-0.22,
	"primary_strength":0.55,"secondary_strength":0.30,
	"transmission":0.22,"variation":0.65,
	"root_darkening":0.18,"tip_lightening":0.12,"ambient_fill":0.015}
const RANGES: Dictionary = {
	"melanin":[0.0,1.0],"redness":[0.0,1.0],
	"primary_roughness":[0.12,0.8],"secondary_roughness":[0.12,0.9],
	"primary_shift":[-0.45,0.45],"secondary_shift":[-0.45,0.45],
	"primary_strength":[0.0,1.0],"secondary_strength":[0.0,1.0],
	"transmission":[0.0,0.5],"variation":[0.0,1.0],
	"root_darkening":[0.0,0.5],"tip_lightening":[0.0,0.5],"ambient_fill":[0.0,0.08]}

static func create(color: Color) -> ShaderMaterial:
	if not _valid_color(color):
		return null
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var settings: Dictionary = DEFAULTS.duplicate()
	settings.color = color
	return material if configure(material,settings) else null

## Validate all parameters before writing any. Alpha is accepted for
## picker compatibility but deliberately not used to make hair transparent.
static func configure(material: ShaderMaterial, settings: Dictionary) -> bool:
	if not is_instance_valid(material) or material.shader!=SHADER or settings.size()>DEFAULTS.size():
		return false
	var normalized: Dictionary = {}
	for key: Variant in settings:
		if not (key is String or key is StringName):
			return false
		if key=="color":
			if not _valid_color(settings[key]):
				return false
			normalized[key] = settings[key]
		else:
			if not RANGES.has(key):
				return false
			var bounds: Array = RANGES[key]
			if not _number_in_range(settings[key],bounds[0],bounds[1]):
				return false
			normalized[key] = float(settings[key])
	for key: Variant in normalized:
		material.set_shader_parameter(key,normalized[key])
	return true

static func _valid_color(value: Variant) -> bool:
	return value is Color and _number_in_range(value.r,0.0,1.0) and _number_in_range(value.g,0.0,1.0) and _number_in_range(value.b,0.0,1.0) and _number_in_range(value.a,0.0,1.0)

static func _number_in_range(value: Variant, lower: float, upper: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value>=lower and value<=upper
