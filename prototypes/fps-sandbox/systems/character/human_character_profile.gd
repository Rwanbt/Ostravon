extends RefCounted
## Versioned authoring profile: the DNA always serializes its legacy hair;
## advanced rest curves are independent. No derived meshes, pose, asset paths,
## resources or executable data are persisted.
const DNA = preload("res://systems/character/human_dna.gd")
const GroomDocument = preload("res://systems/character/groom/data/groom_document.gd")
const GuideSet = preload("res://systems/character/groom/data/guide_set.gd")
const HairAdvanced = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
const FORMAT: String = "ostravon_character_profile"
const SCHEMA_VERSION: int = 1
const MAX_BYTES: int = 8*1024*1024
const RENDER_RANGES: Dictionary = {
	"fiber_visual_scale":[1.0,4.0],"fibers_per_root":[1,128],
	"flow_strength":[0.0,1.0],"density_bias":[0.0,1.0],"regional_taper":[0.0,1.0],
	"clump_strength":[0.0,1.0],"flyaway":[0.0,1.0],"front_volume":[0.0,1.0],
	"scalp_coverage":[0.0,1.0],"hair_occlusion":[0.0,1.0],"clump_radius_m":[0.003,0.012]}
const RENDER_FLAGS: Array[String] = ["advanced_hair","hair_shader","scalp_detail","ribbon_shadows","ribbon_lod_coverage"]

var dna: RefCounted = DNA.new()
var advanced_groom: GroomDocument
var render_settings: Dictionary = {}

func to_dictionary() -> Dictionary:
	return {"format":FORMAT,"schema_version":SCHEMA_VERSION,"dna":dna.to_dictionary(),
		"advanced_groom":null if advanced_groom==null else advanced_groom.to_dictionary(),
		"render_settings":render_settings.duplicate(true)}

static func from_dictionary(data: Variant) -> RefCounted:
	var profile: RefCounted = load("res://systems/character/human_character_profile.gd").new()
	return profile if profile.read_dictionary(data) else null

func snapshot() -> RefCounted:
	return from_dictionary(to_dictionary())

## Native profile loader is intentionally strict. Legacy migration is explicit.
func read_dictionary(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=5 or data.get("format")!=FORMAT or data.get("schema_version")!=SCHEMA_VERSION:
		return false
	for key: String in ["dna","advanced_groom","render_settings"]:
		if not data.has(key):
			return false
	var raw_dna: Variant = data.dna
	if not raw_dna is Dictionary or raw_dna.get("schema_version")!=DNA.SCHEMA_VERSION:
		return false
	var candidate: RefCounted = DNA.from_dictionary(raw_dna)
	if candidate==null or candidate.groom.uses_curves():
		return false
	var groom: GroomDocument
	if data.advanced_groom!=null:
		groom = GroomDocument.new()
		if not groom.read_dictionary(data.advanced_groom,8) or not groom.uses_curves():
			return false
	var settings: Variant = _normalize_settings(data.render_settings)
	if settings==null:
		return false
	dna = candidate
	advanced_groom = groom
	render_settings = settings
	return true

## Legacy identity import preserves the separate groom unless an embedded
## advanced groom explicitly replaces it. Schema8 advanced identities do not
## contain the legacy style, so retain the current legacy style in that case.
func import_legacy_identity(data: Variant) -> bool:
	var candidate: RefCounted = DNA.from_dictionary(data)
	if candidate==null:
		return false
	if candidate.groom.uses_curves():
		var legacy: GroomDocument = GroomDocument.new()
		if not legacy.read_dictionary({"schema_version":1,"format":"legacy_v7","data":dna.groom.legacy_style.to_dictionary()},8):
			return false
		advanced_groom = candidate.groom
		candidate.groom = legacy
	dna = candidate
	return true

## Accept the standalone nested groom wire format or a raw GuideSet document
## (including its legacy schema2 variant). Never replace the identity.
func import_groom(data: Variant) -> bool:
	var candidate := GroomDocument.new()
	if data is Dictionary and data.has("format"):
		if not candidate.read_dictionary(data,8) or not candidate.uses_curves():
			return false
	else:
		var curves := GuideSet.new()
		if not curves.read_dictionary(data):
			return false
		candidate.curves = curves
	advanced_groom = candidate
	return true

## Isolated copy for the groom or animation workspace; no alias to live data.
func identity_for_groom() -> RefCounted:
	var candidate: RefCounted = DNA.from_dictionary(dna.to_dictionary())
	if candidate==null:
		return null
	if advanced_groom!=null:
		var groom := GroomDocument.new()
		if not groom.read_dictionary(advanced_groom.to_dictionary(),8) or not groom.uses_curves():
			return null
		groom.legacy_style = candidate.groom.legacy_style
		candidate.groom = groom
	return candidate

func set_render_settings(settings: Dictionary) -> bool:
	var normalized: Variant = _normalize_settings(settings)
	if normalized==null:
		return false
	render_settings = normalized
	return true

func material_settings() -> Dictionary:
	var result: Dictionary = {}
	for key: String in render_settings:
		if key=="color":
			var c: Array = render_settings[key]
			result[key] = Color(c[0],c[1],c[2],c[3])
		elif HairAdvanced.RANGES.has(key):
			result[key] = render_settings[key]
	return result

static func _normalize_settings(settings: Variant) -> Variant:
	if not settings is Dictionary or settings.size()>HairAdvanced.RANGES.size()+RENDER_RANGES.size()+RENDER_FLAGS.size()+1:
		return null
	var result: Dictionary = {}
	for key: Variant in settings:
		if not key is String:
			return null
		var value: Variant = settings[key]
		if key=="color":
			if value is Color:
				value = [value.r,value.g,value.b,value.a]
			if not value is Array or value.size()!=4:
				return null
			var channels: Array = []
			for channel: Variant in value:
				if not _number(channel,0.0,1.0):
					return null
				channels.append(float(channel))
			result[key] = channels
		elif key in RENDER_FLAGS:
			if not value is bool:
				return null
			result[key] = value
		else:
			var limits: Array = HairAdvanced.RANGES.get(key,RENDER_RANGES.get(key,[]))
			if limits.is_empty() or not _number(value,limits[0],limits[1]):
				return null
			if key=="fibers_per_root" and value!=floorf(value):
				return null
			result[key] = int(value) if key=="fibers_per_root" else float(value)
	return result

static func _number(value: Variant,lo: float,hi: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=lo and value<=hi

## Same-directory temporary file, validate before write, replace only after a
## complete flush. No automatic directories, no load of referenced resources.
func save(path: String) -> bool:
	if path.is_empty() or dna==null or dna.groom.uses_curves():
		return false
	var candidate: RefCounted = from_dictionary(to_dictionary())
	if candidate==null:
		return false
	var payload: PackedByteArray = JSON.stringify(candidate.to_dictionary(),"",true,true).to_utf8_buffer()
	if payload.is_empty() or payload.size()>MAX_BYTES:
		return false
	var destination: String = ProjectSettings.globalize_path(path)
	if not destination.is_absolute_path() or DirAccess.dir_exists_absolute(destination):
		return false
	var temporary: String = destination+".tmp-%d-%d"%[Time.get_ticks_usec(),randi()]
	if FileAccess.file_exists(temporary):
		return false
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:
		return false
	file.store_buffer(payload)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error!=OK or DirAccess.rename_absolute(temporary,destination)!=OK:
		DirAccess.remove_absolute(temporary)
		return false
	return true

static func load_profile(path: String) -> RefCounted:
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null:
		return null
	var length: int = file.get_length()
	if length<=0 or length>MAX_BYTES:
		file.close()
		return null
	var bytes: PackedByteArray = file.get_buffer(length)
	file.close()
	if bytes.size()!=length:
		return null
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_utf8())!=OK:
		return null
	return from_dictionary(parser.data)
