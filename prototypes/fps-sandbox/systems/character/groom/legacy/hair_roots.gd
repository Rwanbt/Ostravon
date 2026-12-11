extends RefCounted
## Shared, compact morph data. Decompress only active anatomical targets.

const PATH = "res://assets/characters/human/hair/hair_roots.bin"
const META_PATH = "res://assets/characters/human/hair/hair_roots.json"
const FOUNDATION_PATH = "res://assets/characters/human/human_foundation.json"
const COUNTS: Array[int] = [2200, 1000, 360]
const COUNT: int = 3560
const STRIDE: int = 10
static var _shared: RefCounted

var base_positions: PackedVector3Array
var base_normals: PackedVector3Array
var margins: PackedFloat32Array
var randoms: PackedVector3Array
var blocks: Dictionary[String, PackedByteArray] = {}


static func shared() -> RefCounted:
	if _shared != null:
		return _shared
	var candidate: RefCounted = load("res://systems/character/groom/legacy/hair_roots.gd").new()
	if not candidate._read():
		return null
	_shared = candidate
	return _shared


func _read() -> bool:
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
	var foundation: Variant = JSON.parse_string(FileAccess.get_file_as_string(FOUNDATION_PATH))
	if not meta is Dictionary or not foundation is Dictionary:
		return false
	if meta.get("foundation_glb_sha256") != foundation.get("glb_sha256") or (
			meta.get("binary_sha256") != FileAccess.get_sha256(PATH)):
		return false
	var names: Array = meta.get("morph_names", [])
	if names != foundation.get("morph_names"):
		return false
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null or file.get_buffer(4).get_string_from_ascii() != "OHR1":
		return false
	for count: int in COUNTS:
		if file.get_32() != count:
			return false
	if file.get_32() != STRIDE or file.get_32() != names.size():
		return false
	if file.get_32() != COUNT * STRIDE * 4:
		return false
	base_positions.resize(COUNT)
	base_normals.resize(COUNT)
	margins.resize(COUNT)
	randoms.resize(COUNT)
	for i: int in COUNT:
		base_positions[i] = Vector3(file.get_float(), file.get_float(), file.get_float())
		base_normals[i] = Vector3(file.get_float(), file.get_float(), file.get_float())
		margins[i] = file.get_float()
		randoms[i] = Vector3(file.get_float(), file.get_float(), file.get_float())
	for name: String in names:
		var size: int = file.get_32()
		if size <= 0 or size > file.get_length() - file.get_position():
			return false
		blocks[name] = file.get_buffer(size)
	return file.get_position() == file.get_length()


func deform(morphs: Dictionary) -> Dictionary:
	var positions: PackedVector3Array = base_positions.duplicate()
	var normals: PackedVector3Array = base_normals.duplicate()
	for parameter: String in morphs:
		var weight: float = morphs[parameter]
		if is_zero_approx(weight):
			continue
		var name: String = parameter + ("_min" if weight < 0 else "_max")
		if not blocks.has(name):
			return {}
		var bytes: PackedByteArray = blocks[name].decompress(COUNT * 12, FileAccess.COMPRESSION_DEFLATE)
		if bytes.size() != COUNT * 12:
			return {}
		var position_scale: float = absf(weight) / 20000.0
		var normal_scale: float = absf(weight) / 10000.0
		for i: int in COUNT:
			var o: int = i * 12
			positions[i] += Vector3(bytes.decode_s16(o), bytes.decode_s16(o+2),
				bytes.decode_s16(o+4)) * position_scale
			normals[i] += Vector3(bytes.decode_s16(o+6), bytes.decode_s16(o+8),
				bytes.decode_s16(o+10)) * normal_scale
	for i: int in COUNT:
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 0.001 else base_normals[i]
	return {"positions": positions, "normals": normals}
