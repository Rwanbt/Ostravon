extends RefCounted
## Versioned explicit follicle-local rest curves. Metres, +Y = outward normal.
## No current pose, GPU resources or V7 follicle indices are serialized.
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const DATA_SCHEMA: int = 5
const MAX_GROUP_ID: int = 2147483647
const MAX_GROUP_NAME_LENGTH: int = 64
const MAX_ACCESSORIES: int = 64
const MAX_ACCESSORY_ID: int = 2147483647
const MAX_ACCESSORY_MEMBERS: int = 24
const ROOT_COUNT: int = 768
const TABLE_SHA256: String = "61df8310e33917aa711a14afa3ad20cb675d0c30d75abe2651d0f4757229ae9a"
const MESH_SHA256: String = "63bda3a074218063f9e5649c798d3547c08046778352427a736bedb21455a8ce"
const MIN_LENGTH: float = 0.001
const MAX_LENGTH: float = 1.0
const MAX_POINTS: int = 64
const MAX_BYTES: int = 4194304
const DEFAULT_PARAMETERS: Dictionary = {"profile":0, "fiber_radius_m":0.00004, "relative_weight":1.0, "gravity_scale":1.0, "stiffness":0.5}
const PARAMETER_RANGES: Dictionary = {"profile":[0,9], "fiber_radius_m":[0.00001,0.00015], "relative_weight":[0.1,2.0], "gravity_scale":[0.0,2.0], "stiffness":[0.0,1.0]}
var _curves: Dictionary[int, PackedVector3Array] = {}
var _profiles: Dictionary[int, int] = {}
var _groups: Dictionary = {}
var _membership: Dictionary[int,int] = {}
var _accessories: Dictionary = {}
var _parameters: Dictionary = DEFAULT_PARAMETERS.duplicate()

func parameters() -> Dictionary:
	return _parameters.duplicate()

func set_parameters(values: Variant) -> bool:
	var candidate: Dictionary = _validated_parameters(values)
	if candidate.is_empty():
		return false
	_parameters = candidate
	return true

static func _validated_parameters(values: Variant) -> Dictionary:
	if not values is Dictionary or values.size() != PARAMETER_RANGES.size():
		return {}
	var candidate: Dictionary = {}
	for key: String in PARAMETER_RANGES:
		var value: Variant = values.get(key)
		var limits: Array = PARAMETER_RANGES[key]
		if not (value is float or value is int) or not is_finite(float(value)) or float(value)<limits[0] or float(value)>limits[1]:
			return {}
		if key == "profile" and value != floorf(value):
			return {}
		candidate[key] = int(value) if key == "profile" else float(value)
	return candidate

func ids() -> Array[int]:
	var result: Array[int] = []
	result.assign(_curves.keys())
	result.sort()
	return result

func points(id: int) -> PackedVector3Array:
	return _curves.get(id, PackedVector3Array()).duplicate()

func count() -> int:
	return _curves.size()

func profile_for(id: int) -> int:
	return _profiles.get(id, -1)

func groups() -> Dictionary:
	return _groups.duplicate(true)

func accessories() -> Dictionary:
	return _accessories.duplicate(true)

func group_of(id: int) -> int:
	return _membership.get(id,-1)

func replace_groups(values: Dictionary) -> bool:
	return replace_batch({}, {}, values)

## Validate and normalize before touching any live state. The candidate
## guide dictionary includes new roots from an atomic geometry batch.
static func _validated_groups(values: Variant, roots: Dictionary) -> Dictionary:
	if not values is Dictionary or values.size()>ROOT_COUNT:
		return {}
	var normalized: Dictionary = {}
	var membership: Dictionary[int,int] = {}
	for id: Variant in values:
		if not id is int or id<0 or id>MAX_GROUP_ID:
			return {}
		var entry: Variant = values[id]
		if not entry is Dictionary or entry.size()!=2:
			return {}
		var name: Variant = entry.get("name")
		var members: Variant = entry.get("members")
		if not name is String or name.strip_edges().is_empty() or name.length()>MAX_GROUP_NAME_LENGTH:
			return {}
		for character: int in name.length():
			if name.unicode_at(character)<32 or name.unicode_at(character)==127:
				return {}
		if not members is Array or members.size()>ROOT_COUNT:
			return {}
		var sorted: Array[int] = []
		for root: Variant in members:
			if not root is int or not roots.has(root) or membership.has(root):
				return {}
			membership[root] = id
			sorted.append(root)
		sorted.sort()
		normalized[id] = {"name":name,"members":sorted}
	return {"groups":normalized,"membership":membership}

## Accessories reference stable root IDs, independently of named groups.
## Axis is a unit vector in the rest body frame, not follicle-local space.
static func _validated_accessories(values: Variant, roots: Dictionary) -> Dictionary:
	if not values is Dictionary or values.size()>MAX_ACCESSORIES:
		return {}
	var normalized: Dictionary = {}
	var membership: Dictionary = {}
	var ids: Array[int] = []
	for id: Variant in values:
		if not id is int or id<0 or id>MAX_ACCESSORY_ID:
			return {}
		ids.append(id)
	ids.sort()
	for id: int in ids:
		var entry: Dictionary = _accessory_record(values[id])
		if entry.is_empty():
			return {}
		var members: Array[int] = []
		for root: Variant in entry.members:
			if not root is int or not roots.has(root) or membership.has(root):
				return {}
			membership[root] = id
			members.append(root)
		members.sort()
		entry.members = members
		normalized[id] = entry
	return {"accessories":normalized}


static func _accessory_record(entry: Variant) -> Dictionary:
	if not entry is Dictionary or entry.size()!=7:
		return {}
	var name: Variant = entry.get("name")
	var kind: Variant = entry.get("kind")
	var members: Variant = entry.get("members")
	var fraction: Variant = entry.get("fraction")
	var radius: Variant = entry.get("radius_m")
	var axis: Variant = entry.get("axis")
	var color: Variant = entry.get("color")
	if not name is String or name.strip_edges().is_empty() or name.length()>MAX_GROUP_NAME_LENGTH:
		return {}
	for character: int in name.length():
		if name.unicode_at(character)<32 or name.unicode_at(character)==127:
			return {}
	if not kind is int or kind<0 or kind>2 or not members is Array or members.size()<2 or members.size()>MAX_ACCESSORY_MEMBERS:
		return {}
	if not _number_in_range(fraction,0.25,0.9) or not _number_in_range(radius,0.0005,0.05):
		return {}
	if not axis is Vector3 or not axis.is_finite() or not axis.is_normalized():
		return {}
	if not color is Color or not _number_in_range(color.r,0.0,1.0) or not _number_in_range(color.g,0.0,1.0) or not _number_in_range(color.b,0.0,1.0) or not _number_in_range(color.a,0.0,1.0):
		return {}
	return {"name":name,"kind":kind,"members":members,"fraction":float(fraction),"radius_m":float(radius),"axis":axis,"color":color}


static func _number_in_range(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=minimum and value<=maximum

static func valid_profile(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= 9 and value == floorf(value)

static func valid_curve(id: int, source: PackedVector3Array) -> bool:
	if id < 0 or id >= ROOT_COUNT or source.size() < 4 or source.size() > MAX_POINTS:
		return false
	if source[0] != Vector3.ZERO or source[1].y <= 0.0:
		return false
	var guide := Guide.new()
	if not guide.initialize(source):
		return false
	var length: float = guide.arc_length()
	return is_finite(length) and length >= MIN_LENGTH - 0.0000001 and length <= MAX_LENGTH + 0.0000001

func replace(id: int, source: PackedVector3Array, profile: int = -1) -> bool:
	if not valid_curve(id, source) or (profile != -1 and not valid_profile(profile)):
		return false
	_curves[id] = source.duplicate()
	_profiles[id] = profile if profile != -1 else int(_profiles.get(id,_parameters.profile))
	return true

func replace_batch(changes: Dictionary, profiles: Dictionary = {}, group_values: Variant = null, accessory_values: Variant = null) -> bool:
	for id: Variant in changes:
		if not id is int or not changes[id] is PackedVector3Array or not valid_curve(id, changes[id]):
			return false
	for id: Variant in profiles:
		if not id is int or (not _curves.has(id) and not changes.has(id)) or not valid_profile(profiles[id]):
			return false
	var group_candidate: Dictionary = {}
	var accessory_candidate: Dictionary = {}
	var roots: Dictionary = {}
	if group_values!=null or accessory_values!=null:
		roots = _curves.duplicate()
		roots.merge(changes,true)
	if group_values != null:
		group_candidate = _validated_groups(group_values,roots)
		if group_candidate.is_empty():
			return false
	if accessory_values != null:
		accessory_candidate = _validated_accessories(accessory_values,roots)
		if accessory_candidate.is_empty():
			return false
	for id: int in changes:
		_curves[id] = changes[id].duplicate()
		if not _profiles.has(id):
			_profiles[id] = _parameters.profile
	for id: int in profiles:
		_profiles[id] = int(profiles[id])
	if group_values != null:
		_groups = group_candidate.groups
		_membership.assign(group_candidate.membership)
	if accessory_values != null:
		_accessories = accessory_candidate.accessories
	return true

func to_dictionary() -> Dictionary:
	var entries: Array = []
	for id: int in ids():
		var encoded: Array = []
		for p: Vector3 in _curves[id]:
			encoded.append([p.x, p.y, p.z])
		entries.append({"root": id, "points": encoded, "profile":_profiles[id]})
	var group_entries: Array = []
	var group_ids: Array = _groups.keys()
	group_ids.sort()
	for id: int in group_ids:
		group_entries.append({"id":id,"name":_groups[id].name,"members":_groups[id].members.duplicate()})
	var accessory_entries: Array = []
	for id: int in _accessories:
		var entry: Dictionary = _accessories[id].duplicate(true)
		var axis: Vector3 = entry.axis
		var color: Color = entry.color
		entry["id"] = id
		entry.axis = [axis.x,axis.y,axis.z]
		entry.color = [color.r,color.g,color.b,color.a]
		accessory_entries.append(entry)
	return {"schema_version":DATA_SCHEMA, "root_table_sha256": TABLE_SHA256, "mesh_sha256": MESH_SHA256, "parameters": _parameters.duplicate(), "guides": entries,"groups":group_entries,"accessories":accessory_entries}

## Standalone schema2 had no version field. Nested documents supply the
## expected version explicitly so a mixed or mislabeled payload is rejected.
func read_dictionary(data: Variant, expected_schema: int = 0) -> bool:
	if not data is Dictionary or data.get("root_table_sha256") != TABLE_SHA256 or data.get("mesh_sha256") != MESH_SHA256:
		return false
	var legacy: bool = not data.has("schema_version")
	var raw_schema: Variant = data.get("schema_version",2)
	if not legacy and (not _wire_id(raw_schema,DATA_SCHEMA) or raw_schema<3):
		return false
	var schema: int = int(raw_schema)
	if (expected_schema != 0 and expected_schema != schema) or data.size() != schema+2 or (schema>=4 and not data.has("groups")) or (schema>=5 and not data.has("accessories")):
		return false
	var parameter_candidate: Dictionary = _validated_parameters(data.get("parameters"))
	if parameter_candidate.is_empty():
		return false
	var entries: Variant = data.get("guides")
	if not entries is Array or entries.size() > ROOT_COUNT:
		return false
	var candidate: Dictionary[int, PackedVector3Array] = {}
	var candidate_profiles: Dictionary[int,int] = {}
	for entry: Variant in entries:
		if not entry is Dictionary or entry.size() != (2 if legacy else 3):
			return false
		var profile: Variant = parameter_candidate.profile if legacy else entry.get("profile")
		if not valid_profile(profile):
			return false
		var raw_id: Variant = entry.get("root")
		if not (raw_id is int or raw_id is float) or not is_finite(float(raw_id)) or raw_id < 0 or raw_id >= ROOT_COUNT or raw_id != floorf(raw_id):
			return false
		var id: int = int(raw_id)
		var values: Variant = entry.get("points")
		if candidate.has(id) or not values is Array or values.size() < 4 or values.size() > MAX_POINTS:
			return false
		var decoded := PackedVector3Array()
		for value: Variant in values:
			if not value is Array or value.size() != 3:
				return false
			for axis: Variant in value:
				if not (axis is float or axis is int) or not is_finite(float(axis)) or absf(float(axis)) > MAX_LENGTH:
					return false
			decoded.append(Vector3(value[0], value[1], value[2]))
		if not valid_curve(id, decoded):
			return false
		candidate[id] = decoded
		candidate_profiles[id] = int(profile)
	var group_candidate: Dictionary = _decode_groups(data.get("groups",[]) if schema>=4 else [],candidate)
	var accessory_candidate: Dictionary = _decode_accessories(data.get("accessories",[]) if schema>=5 else [],candidate)
	if group_candidate.is_empty() or accessory_candidate.is_empty():
		return false
	_parameters = parameter_candidate
	_curves = candidate
	_profiles = candidate_profiles
	_groups = group_candidate.groups
	_membership.assign(group_candidate.membership)
	_accessories = accessory_candidate.accessories
	return true

## JSON numbers may be floats. Normalize integral IDs only at the wire
## boundary; runtime edits use integer keys and members exclusively.
static func _decode_groups(entries: Variant, roots: Dictionary) -> Dictionary:
	if not entries is Array or entries.size()>ROOT_COUNT:
		return {}
	var decoded: Dictionary = {}
	for entry: Variant in entries:
		if not entry is Dictionary or entry.size()!=3:
			return {}
		var raw_id: Variant = entry.get("id")
		if not _wire_id(raw_id,MAX_GROUP_ID):
			return {}
		var id: int = int(raw_id)
		var members: Variant = entry.get("members")
		if decoded.has(id) or not members is Array or members.size()>ROOT_COUNT:
			return {}
		var normalized: Array[int] = []
		for root: Variant in members:
			if not _wire_id(root,ROOT_COUNT-1):
				return {}
			normalized.append(int(root))
		decoded[id] = {"name":entry.get("name"),"members":normalized}
	return _validated_groups(decoded,roots)

static func _wire_id(value: Variant, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=0 and value<=maximum and value==floorf(value)

static func _decode_accessories(entries: Variant, roots: Dictionary) -> Dictionary:
	if not entries is Array or entries.size()>MAX_ACCESSORIES:
		return {}
	var decoded: Dictionary = {}
	for entry: Variant in entries:
		if not entry is Dictionary or entry.size()!=8:
			return {}
		var raw_id: Variant = entry.get("id")
		var kind: Variant = entry.get("kind")
		if not _wire_id(raw_id,MAX_ACCESSORY_ID) or not _wire_id(kind,2) or decoded.has(int(raw_id)):
			return {}
		var members: Variant = entry.get("members")
		var axis: Variant = entry.get("axis")
		var color: Variant = entry.get("color")
		if not members is Array or members.size()<2 or members.size()>MAX_ACCESSORY_MEMBERS:
			return {}
		if not _wire_vector(axis,3,-1.0,1.0) or not _wire_vector(color,4,0.0,1.0):
			return {}
		var normalized: Array[int] = []
		for root: Variant in members:
			if not _wire_id(root,ROOT_COUNT-1):
				return {}
			normalized.append(int(root))
		decoded[int(raw_id)] = {"name":entry.get("name"),"kind":int(kind),"members":normalized,
			"fraction":entry.get("fraction"),"radius_m":entry.get("radius_m"),
			"axis":Vector3(axis[0],axis[1],axis[2]),"color":Color(color[0],color[1],color[2],color[3])}
	return _validated_accessories(decoded,roots)


static func _wire_vector(value: Variant, size: int, minimum: float, maximum: float) -> bool:
	if not value is Array or value.size()!=size:
		return false
	for component: Variant in value:
		if not _number_in_range(component,minimum,maximum):
			return false
	return true

func encode() -> String:
	return JSON.stringify(to_dictionary(), "", true, true)

func decode(encoded: String) -> bool:
	if encoded.to_utf8_buffer().size() > MAX_BYTES:
		return false
	return read_dictionary(JSON.parse_string(encoded))
