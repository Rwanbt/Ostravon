extends RefCounted
## Nested format is owned by grooming, independently of the identity envelope.
## Legacy data remains readable, even when no visual backend is installed.
const LegacyStyle = preload("res://systems/character/groom/data/human_hair_style.gd")
const SCHEMA_VERSION: int = 1
const FORMAT: String = "legacy_v7"
var legacy_style: RefCounted = LegacyStyle.new()

func to_dictionary() -> Dictionary:
	return {"schema_version": SCHEMA_VERSION, "format": FORMAT, "data": legacy_style.to_dictionary()}

func read_dictionary(data: Variant, identity_version: int) -> bool:
	var candidate: RefCounted = LegacyStyle.new()
	if identity_version < 8:
		if not candidate.read_dictionary(data, identity_version):
			return false
	else:
		if not data is Dictionary or data.size()!=3 or data.get("schema_version")!=SCHEMA_VERSION or data.get("format")!=FORMAT:
			return false
		if not candidate.read_dictionary(data.get("data"),7):
			return false
	legacy_style = candidate
	return true
