class_name ConstructionRadialMetadata
extends RefCounted

## Derives every radial V2 label and cache key from the profile itself.
##
## No second piece catalogue lives here: subcategories come from the optional
## `subcategory` profile field or fall back to the profile role; variant badges
## come from `variant`, the roof metadata and the profile geometry; resource
## costs use explicit overrides or the requirements from the construction contract.

const THUMBNAIL_KEY_VERSION := "radial-v2.1"
const COSTS_PLACEHOLDER := "Coûts : à définir"
const SUBJECT_LABELS: Dictionary = {
	"foundation": "Fondations",
	"floor": "Planchers",
	"small_floor": "Petits planchers",
	"floor_opening": "Ouvertures de plancher",
	"wall": "Murs",
	"half_wall": "Demi-murs",
	"post": "Poteaux",
	"beam": "Poutres",
	"workbench": "Mobilier",
	"door_frame": "Portes",
	"window_wall": "Fenêtres",
	"stair": "Escaliers",
	"roof_slope": "Pentes",
	"roof_overhang": "Débords",
	"roof_ridge": "Faîtières",
	"roof_gable": "Pignons",
	"roof_rafter": "Chevrons",
	"roof_ridge_beam": "Poutres faîtières",
}
const ROOF_KIND_LABELS: Dictionary = {
	"overhang": "débord",
	"ridge_cap": "faîtière",
	"gable": "pignon",
	"rafter": "chevron",
	"ridge_beam": "poutre faîtière",
}
const ROOF_ROLE_KIND_LABELS: Dictionary = {
	"roof_overhang": "débord",
	"roof_ridge": "faîtière",
	"roof_gable": "pignon",
	"roof_rafter": "chevron",
	"roof_ridge_beam": "poutre faîtière",
}
const ROOF_SLIM_WIDTH_METERS := 1.9
const ROOF_SLIM_RUN_METERS := 1.9
const DIMENSION_FORMAT := "%s × %s × %s m"
const THUMBNAIL_HASH_LENGTH := 16
const ROOF_HASH_KEYS: Array[String] = ["kind", "pitch_degrees", "width_m", "run_m",
	"rise_m", "thickness_m", "arm_run_m", "apex_y"]


static func subcategory_id(profile: Dictionary) -> String:
	var explicit := str(profile.get("subcategory", "")).strip_edges()
	if not explicit.is_empty():
		return explicit
	var role := str(profile.get("role", "")).strip_edges()
	if not role.is_empty():
		return role
	var category := str(profile.get("category", "")).strip_edges()
	if not category.is_empty():
		return category
	return "other"


static func subcategory_label(profile: Dictionary) -> String:
	var explicit_label := str(profile.get("subcategory_label", "")).strip_edges()
	if not explicit_label.is_empty():
		return explicit_label
	var identifier := subcategory_id(profile)
	if SUBJECT_LABELS.has(identifier):
		return str(SUBJECT_LABELS[identifier])
	if _looks_like_slug(identifier):
		var spaced := identifier.replace("_", " ")
		return spaced.substr(0, 1).to_upper() + spaced.substr(1)
	return identifier


static func dimensions_text(profile: Dictionary) -> String:
	var size := _vector3(profile.get("base_size", []))
	return DIMENSION_FORMAT % [_measure(size.x), _measure(size.y), _measure(size.z)]


static func pitch_text(profile: Dictionary) -> String:
	var roof := _roof_meta(profile)
	if roof.is_empty() or not _is_number(roof.get("pitch_degrees")):
		return ""
	var pitch := float(roof["pitch_degrees"])
	if is_equal_approx(pitch, round(pitch)):
		return "%d°" % int(round(pitch))
	return "%s°" % ("%.1f" % pitch).replace(".", ",")


static func variant_badge(profile: Dictionary) -> String:
	var parts: Array[String] = []
	var roof := _roof_meta(profile)
	if not roof.is_empty():
		var pitch := pitch_text(profile)
		if not pitch.is_empty():
			parts.append(pitch)
		var kind_label := _roof_kind_label(profile, roof)
		if not kind_label.is_empty():
			parts.append(kind_label)
	var variant := str(profile.get("variant", "")).strip_edges()
	if not variant.is_empty():
		var variant_label := _variant_label(variant)
		if not parts.has(variant_label):
			parts.append(variant_label)
	return " · ".join(parts)


static func _cost_rows(profile: Dictionary) -> Array:
	var rows: Variant = profile.get("resource_costs", profile.get("requirements", []))
	return rows if rows is Array else []


static func has_costs(profile: Dictionary) -> bool:
	return costs_text(profile) != COSTS_PLACEHOLDER


static func costs_text(profile: Dictionary) -> String:
	var parts: Array[String] = []
	for raw: Variant in _cost_rows(profile):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var item_id := str(entry.get("item_id", entry.get("id", ""))).strip_edges()
		if item_id.is_empty() or not _is_number(entry.get("quantity")):
			continue
		var label := str({"lab_wood": "Bois", "primitive_bench": "Établi rudimentaire"}.get(item_id, item_id))
		parts.append("%s ×%s" % [label, _format_quantity(float(entry["quantity"]))])
	if parts.is_empty():
		return COSTS_PLACEHOLDER
	return "Coûts : " + " · ".join(parts)


static func thumbnail_descriptor(profile: Dictionary) -> String:
	var roof := _roof_meta(profile)
	var roof_parts: Array[String] = []
	for key: String in ROOF_HASH_KEYS:
		if roof.has(key):
			roof_parts.append("%s=%s" % [key, str(roof[key])])
	return "|".join([
		THUMBNAIL_KEY_VERSION,
		str(profile.get("id", "")),
		str(profile.get("model", "")),
		str(profile.get("role", "")),
		str(profile.get("category", "")),
		_vector_text(profile.get("base_size", [])),
		str(profile.get("color", "")),
		str(profile.get("variant", "")),
		",".join(roof_parts),
	])


static func thumbnail_hash(profile: Dictionary) -> String:
	return thumbnail_descriptor(profile).sha256_text().substr(0, THUMBNAIL_HASH_LENGTH)


static func thumbnail_file_name(profile: Dictionary) -> String:
	var safe_id := str(profile.get("id", "profile"))
	return "%s_%s.png" % [safe_id, thumbnail_hash(profile)]


static func build_info(profile: Dictionary) -> Dictionary:
	var costs := costs_text(profile)
	return {
		"id": str(profile.get("id", "")),
		"label": str(profile.get("display_name", profile.get("id", ""))),
		"category_id": str(profile.get("category", "")),
		"role": str(profile.get("role", "")),
		"subcategory_id": subcategory_id(profile),
		"subcategory_label": subcategory_label(profile),
		"dimensions": dimensions_text(profile),
		"pitch": pitch_text(profile),
		"badge": variant_badge(profile),
		"costs_text": costs,
		"costs_placeholder": not has_costs(profile),
		"thumbnail_key": thumbnail_hash(profile),
	}


static func _roof_kind_label(profile: Dictionary, roof: Dictionary) -> String:
	var kind := str(roof.get("kind", ""))
	if ROOF_KIND_LABELS.has(kind):
		return str(ROOF_KIND_LABELS[kind])
	var role := str(profile.get("role", ""))
	if ROOF_ROLE_KIND_LABELS.has(role):
		return str(ROOF_ROLE_KIND_LABELS[role])
	if kind == "slope" or role == "roof_slope":
		var width := float(roof.get("width_m", _vector3(profile.get("base_size", [])).x))
		var run := float(roof.get("run_m", _vector3(profile.get("base_size", [])).z))
		var slim_width := width < ROOF_SLIM_WIDTH_METERS
		var slim_run := run < ROOF_SLIM_RUN_METERS
		if slim_width and slim_run:
			return "demi-largeur · demi-portée"
		if slim_width:
			return "demi-largeur"
		if slim_run:
			return "demi-portée"
	return ""


static func _variant_label(variant: String) -> String:
	if variant.length() == 1:
		return "Variante %s" % variant.to_upper()
	if variant.to_lower().begins_with("variant"):
		return variant.capitalize()
	return "Variante %s" % variant


static func _roof_meta(profile: Dictionary) -> Dictionary:
	var raw: Variant = profile.get("roof", null)
	if raw is Dictionary:
		return raw
	return {}


static func _looks_like_slug(text: String) -> bool:
	if text.is_empty():
		return false
	for character: String in text:
		if not "abcdefghijklmnopqrstuvwxyz0123456789_".contains(character):
			return false
	return true


static func _format_quantity(quantity: float) -> String:
	if is_equal_approx(quantity, round(quantity)):
		return "%d" % int(round(quantity))
	return _measure(quantity)


static func _measure(value: float) -> String:
	return ("%.2f" % value).replace(".", ",")


static func _vector3(value: Variant) -> Vector3:
	if not value is Array or (value as Array).size() != 3:
		return Vector3.ONE
	var values: Array = value
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


static func _vector_text(value: Variant) -> String:
	var vector := _vector3(value)
	return "%.4f,%.4f,%.4f" % [vector.x, vector.y, vector.z]


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
