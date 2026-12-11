extends RefCounted
## Nested formats evolve independently of HumanDNA. V7 stays byte-compatible;
## the new follicle table is deliberately NOT a migration of V7 root indices.
const LegacyStyle = preload("res://systems/character/groom/data/human_hair_style.gd")
const GuideSet = preload("res://systems/character/groom/data/guide_set.gd")
const SCHEMA_VERSION: int = 1
const FORMAT: String = "legacy_v7"
const CURVE_SCHEMA: int = GuideSet.DATA_SCHEMA
const CURVE_FORMAT: String = "rooted_curves_v4"
const CURVE_FORMATS: Dictionary = {2:"rooted_curves_v1",3:"rooted_curves_v2",4:"rooted_curves_v3",5:CURVE_FORMAT}
var legacy_style: RefCounted = LegacyStyle.new()
var curves: GuideSet

func uses_curves() -> bool:
	return curves != null

func to_dictionary() -> Dictionary:
	if uses_curves():
		return {"schema_version": CURVE_SCHEMA, "format": CURVE_FORMAT, "data": curves.to_dictionary()}
	return {"schema_version": SCHEMA_VERSION, "format": FORMAT, "data": legacy_style.to_dictionary()}

func read_dictionary(data: Variant, identity_version: int) -> bool:
	var candidate: RefCounted = LegacyStyle.new()
	if identity_version < 8:
		if not candidate.read_dictionary(data, identity_version):
			return false
	else:
		if not data is Dictionary or data.size() != 3:
			return false
		var schema: Variant = data.get("schema_version")
		if (schema is int or schema is float) and is_finite(float(schema)) and schema>=2 and schema<=CURVE_SCHEMA and schema==floorf(schema) and data.get("format")==CURVE_FORMATS[int(schema)]:
			var new_curves := GuideSet.new()
			if not new_curves.read_dictionary(data.get("data"), int(schema)):
				return false
			curves = new_curves
			legacy_style = candidate
			return true
		if data.get("schema_version") != SCHEMA_VERSION or data.get("format") != FORMAT:
			return false
		if not candidate.read_dictionary(data.get("data"), 7):
			return false
	legacy_style = candidate
	curves = null
	return true
