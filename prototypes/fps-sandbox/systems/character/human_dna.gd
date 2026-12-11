extends RefCounted
## Versioned appearance data. Independent signed controls map to paired morphs.

const Catalog = preload("res://systems/character/anatomy/human_catalog.gd")
const FaceStyle = preload("res://systems/character/surface/human_face_style.gd")
const SkinStyle = preload("res://systems/character/surface/human_skin_style.gd")
const GroomDocument = preload("res://systems/character/groom/data/groom_document.gd")
const SCHEMA_VERSION: int = 8
const PARAMETERS: Array[String] = Catalog.PARAMETERS
const DEFAULT_SKIN: Color = Color("#b58d74")

var morphs: Dictionary[String, float] = {}
var skin: Color = DEFAULT_SKIN
var face: RefCounted = FaceStyle.new()
var surface: RefCounted = SkinStyle.new()
var groom: GroomDocument = GroomDocument.new()
## Compatibility accessor for the legacy lab. New code uses groom.
var hair: RefCounted:
	get:
		return groom.legacy_style
	set(value):
		groom.legacy_style = value


func _init() -> void:
	for parameter: String in PARAMETERS:
		morphs[parameter] = 0.0


func set_morph(parameter: String, value: float) -> bool:
	if not is_valid_morph(parameter, value):
		return false
	morphs[parameter] = value
	return true


static func is_valid_morph(parameter: String, value: float) -> bool:
	if not Catalog.META.has(parameter) or not is_finite(value) or absf(value) > 1.0:
		return false
	return value >= 0.0 or not Catalog.META[parameter]["one_sided"]


func to_dictionary() -> Dictionary:
	return {"schema_version": SCHEMA_VERSION, "morphs": morphs.duplicate(),
		"skin": skin.to_html(false), "face": face.to_dictionary(), "surface": surface.to_dictionary(),
		"hair": groom.to_dictionary()}


static func from_dictionary(data: Variant) -> RefCounted:
	if not data is Dictionary:
		return null
	var version: Variant = data.get("schema_version")
	if version != 1 and version != 2 and version != 3 and version != 4 and version != 5 and version != 6 and version != 7 and version != SCHEMA_VERSION:
		return null
	if data.size() != (6 if version >= 5 else int(version) + 1 if version >= 3 else 3):
		return null
	var values: Variant = data.get("morphs")
	var tint: Variant = data.get("skin")
	var expected: Array[String] = PARAMETERS
	if version == 1:
		expected = Catalog.V1_PARAMETERS
	elif version == 2:
		expected = Catalog.V2_PARAMETERS
	if not values is Dictionary or values.size() != expected.size():
		return null
	if not tint is String or tint.length() != 6 or not Color.html_is_valid(tint):
		return null
	var result: RefCounted = load("res://systems/character/human_dna.gd").new()
	for parameter: String in expected:
		var value: Variant = values.get(parameter)
		if not (value is float or value is int):
			return null
		if not result.set_morph(parameter, float(value)):
			return null
	result.skin = Color.html(tint)
	if version >= 3 and not result.face.read_dictionary(data.get("face")):
		return null
	if version >= 4 and not result.surface.read_dictionary(data.get("surface")):
		return null
	if version >= 5 and not result.groom.read_dictionary(data.get("hair"), int(version)):
		return null
	return result
