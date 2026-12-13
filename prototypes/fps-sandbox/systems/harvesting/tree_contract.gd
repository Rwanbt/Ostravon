class_name TreeContract
extends RefCounted

## Reader and validator for the `tree-v1` sidecar manifest.
##
## The contract carries geometry and topology only: where the wood is and how the
## trunk is built. Gameplay (resistance, yield, tool, effective mass, log lengths)
## stays in the game, so a new tree is added by dropping a GLB pair and a manifest
## next to it — no change to PhysicalTimber, TrunkDamageGrid or TimberSurface.
##
## Topology is a hard requirement, not documentation: TimberSurface rebuilds every
## cut mesh from the standing trunk's surface 0, so the trunk must be horizontal
## rings, all with the same sector count, root at the ground pivot.
##
## The chop band may overlap the crown skirt on the shipped pine: its historical
## 2.4 m band is kept as-is. New trees are expected to stop below their crown.

const DIRECTORY := "res://assets/environment/forestry/"
const CONTRACT_NAME := "tree-v1"
const SCHEMA_VERSION := 1


static func path_for(asset_id: String) -> String:
	return DIRECTORY + asset_id + ".manifest.json"


## `quiet` is for negative tests: a real misuse must still reach the log.
static func load_for(asset_id: String, quiet: bool = false) -> Dictionary:
	var path := path_for(asset_id)
	if not FileAccess.file_exists(path):
		if not quiet:
			push_error("Tree contract missing: " + path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		if not quiet:
			push_error("Tree contract is not a JSON object: " + path)
		return {}
	var data: Dictionary = parsed
	var problem := validate(data)
	if not problem.is_empty():
		if not quiet:
			push_error("Tree contract %s: %s" % [path, problem])
		return {}
	return data


## Empty string when the contract is usable, otherwise the first broken rule.
static func validate(data: Dictionary) -> String:
	if int(data.get("schema_version", 0)) != SCHEMA_VERSION:
		return "unsupported schema_version"
	if str(data.get("contract", "")) != CONTRACT_NAME:
		return "contract must be " + CONTRACT_NAME
	if str(data.get("asset_id", "")).is_empty():
		return "missing asset_id"
	if str(data.get("display_name", "")).is_empty():
		return "missing display_name"

	var models: Variant = data.get("models", {})
	if not models is Dictionary:
		return "models must be an object"
	for key in ["standing", "falling_reference"]:
		var path := str((models as Dictionary).get(key, ""))
		if not path.begins_with("res://") or not ResourceLoader.exists(path):
			return "model %s is not an existing res:// resource: %s" % [key, path]

	var nodes: Variant = data.get("nodes", {})
	if not nodes is Dictionary or str((nodes as Dictionary).get("standing_trunk", "")).is_empty():
		return "nodes.standing_trunk is required"

	var surfaces: Variant = data.get("surfaces", {})
	if not surfaces is Dictionary:
		return "surfaces must be an object"
	for key in ["bark", "end_grain", "long_grain"]:
		var index: Variant = (surfaces as Dictionary).get(key)
		if not (index is int or index is float) or int(index) < 0:
			return "surfaces.%s must be a non-negative index" % key

	var geometry: Variant = data.get("geometry", {})
	if not geometry is Dictionary:
		return "geometry must be an object"
	var height := float((geometry as Dictionary).get("height_m", 0.0))
	var radius := float((geometry as Dictionary).get("base_radius_m", 0.0))
	if height <= 0.0 or radius <= 0.0:
		return "geometry.height_m and base_radius_m must be positive"
	var zone: Variant = (geometry as Dictionary).get("chop_zone", {})
	if not zone is Dictionary:
		return "geometry.chop_zone must be an object"
	var top := float((zone as Dictionary).get("top_m", 0.0))
	if top <= 0.0 or top > height:
		return "chop_zone.top_m must sit inside the trunk"
	var hinge := float((geometry as Dictionary).get("hinge_z_m", 0.0))
	if hinge <= 0.0 or hinge >= top:
		return "hinge_z_m must sit below the chop zone top"
	var crown := float((geometry as Dictionary).get("crown_start_m", 0.0))
	if crown <= 0.0 or crown > height:
		return "crown_start_m must sit inside the trunk"
	if not _is_vector3((geometry as Dictionary).get("fall_body_offset_godot_m", [])):
		return "geometry.fall_body_offset_godot_m needs three numbers"
	if (geometry as Dictionary).has("aim_radius_m"):
		var aim := float((geometry as Dictionary).get("aim_radius_m", 0.0))
		if aim <= 0.0 or aim > radius * 2.0:
			return "aim_radius_m must be positive and plausible for the base radius"

	var topology: Variant = data.get("topology", {})
	if not topology is Dictionary:
		return "topology must be an object"
	if int((topology as Dictionary).get("trunk_rings", 0)) < 2:
		return "topology.trunk_rings must be at least 2"
	if int((topology as Dictionary).get("trunk_sectors", 0)) < 3:
		return "topology.trunk_sectors must be at least 3"
	return ""


static func vector3(values: Variant) -> Vector3:
	if not _is_vector3(values):
		return Vector3.ZERO
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


static func _is_vector3(values: Variant) -> bool:
	if not values is Array or (values as Array).size() != 3:
		return false
	for value: Variant in values:
		if not (value is int or value is float) or not is_finite(float(value)):
			return false
	return true
