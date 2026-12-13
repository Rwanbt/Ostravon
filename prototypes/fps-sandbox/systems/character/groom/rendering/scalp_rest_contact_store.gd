extends RefCounted
## Opt-in, local authoring-only rest-contact slot. Never a pose certificate.
const Codec = preload("res://systems/character/groom/rendering/scalp_rest_contact_codec.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const DenseContact = preload("res://systems/character/groom/rendering/scalp_dense_contact.gd")
const MAGIC: String = "OSTCACH1"
const HEADER: int = 20
const CHECKSUM: int = 32
const MAX_BYTES: int = Codec.MAX_BYTES+HEADER+CHECKSUM
const DEPENDENCIES: Array[String] = [
	"res://systems/character/groom/anatomy/body_pick_surface.gd",
	"res://systems/character/groom/anatomy/body_skin_surface.gd",
	"res://systems/character/groom/curves/anatomical_groom_clearance.gd",
	"res://systems/character/groom/curves/guide_curve.gd",
	"res://systems/character/groom/data/guide_set.gd",
	"res://systems/character/groom/rendering/scalp_dense_contact.gd",
	"res://systems/character/groom/rendering/scalp_strand_preview.gd",
	"res://systems/character/groom/rendering/scalp_rest_contact_codec.gd",
	"res://systems/character/groom/rendering/scalp_rest_contact_store.gd"
]

static func key_for(surface: Surface,head: Transform3D,request: PackedByteArray) -> String:
	if surface==null or request.is_empty():
		return ""
	var geometry: String = surface.rest_contact_fingerprint()
	if geometry.is_empty():
		return ""
	var versions: Array[String] = []
	for path: String in DEPENDENCIES:
		var digest: String = FileAccess.get_sha256(path)
		if digest.length()!=64:
			return ""
		versions.append(digest)
	var data: PackedByteArray = var_to_bytes(["offline-contact-v1",geometry,head,request,versions,Engine.get_version_info(),OS.get_name(),Engine.get_architecture_name()])
	return Codec._sha(data).hex_encode()

static func _path(path: String) -> String:
	if path.is_empty() or path.begins_with("res://"):
		return ""
	var absolute: String = ProjectSettings.globalize_path(path)
	return absolute if absolute.is_absolute_path() and not DirAccess.dir_exists_absolute(absolute) else ""

static func load_slot(path: String,key: String,baseline: Dictionary) -> Dictionary:
	var absolute: String = _path(path)
	if absolute.is_empty() or key.is_empty() or not FileAccess.file_exists(absolute):
		return {}
	var file := FileAccess.open(absolute,FileAccess.READ)
	if file==null:
		return {}
	var length: int = file.get_length()
	if length<HEADER+CHECKSUM or length>MAX_BYTES:
		file.close()
		return {}
	var data: PackedByteArray = file.get_buffer(length)
	file.close()
	if data.size()!=length or data.slice(0,8).get_string_from_ascii()!=MAGIC:
		return {}
	var end: int = length-CHECKSUM
	if Codec._sha(data.slice(0,end))!=data.slice(end):
		return {}
	var edges: int = data.decode_u32(8)
	var cells: int = data.decode_u32(12)
	var size: int = data.decode_u32(16)
	if edges>baseline.size()*63 or cells>DenseContact.MAX_GRID_CELLS or size!=end-HEADER:
		return {}
	var restored: Dictionary = Codec.decode(key,baseline,data.slice(HEADER,end))
	if restored.is_empty():
		return {}
	restored.corrected_edges = edges
	restored.grid_cells = cells
	return restored

static func save_slot(path: String,key: String,baseline: Dictionary,corrected: Dictionary,edges: int,cells: int) -> bool:
	var absolute: String = _path(path)
	if absolute.is_empty() or key.is_empty() or edges<0 or edges>baseline.size()*63 or cells<0 or cells>DenseContact.MAX_GRID_CELLS:
		return false
	var payload: PackedByteArray = Codec.encode(key,baseline,corrected)
	if payload.is_empty():
		return false
	var data: PackedByteArray = MAGIC.to_ascii_buffer()
	if data.resize(HEADER)!=OK:
		return false
	data.encode_u32(8,edges)
	data.encode_u32(12,cells)
	data.encode_u32(16,payload.size())
	data.append_array(payload)
	data.append_array(Codec._sha(data))
	var temp: String = absolute+".tmp-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	if FileAccess.file_exists(temp):
		return false
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file==null:
		return false
	file.store_buffer(data)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error!=OK or DirAccess.rename_absolute(temp,absolute)!=OK:
		DirAccess.remove_absolute(temp)
		return false
	return true
