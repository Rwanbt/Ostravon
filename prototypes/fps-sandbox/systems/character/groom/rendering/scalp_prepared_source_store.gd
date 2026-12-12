extends RefCounted
## Local disposable cache of complete, unattached preview sources. Fixed
## binary schema, no Variant/object deserialization. One slot per caller
## path; source key includes generator ABI and actual mesh inputs.
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const GuideSet = preload("res://systems/character/groom/data/guide_set.gd")
const MAGIC: String = "OSTSRC01"
const ABI: String = "scalp-source-v1"
const MAX_ROOTS: int = 6144
const MAX_BYTES: int = 8*1024*1024
const HEADER: int = 80
const RECORD: int = 40
const CHECKSUM: int = 32

static func _sha(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256)!=OK or context.update(bytes)!=OK:
		return PackedByteArray()
	return context.finish()

static func key_for(mesh: ArrayMesh, morphs: PackedFloat32Array, inputs: PackedByteArray) -> PackedByteArray:
	if mesh==null or inputs.is_empty() or mesh.get_surface_count()!=1 or morphs.size()!=mesh.get_blend_shape_count():
		return PackedByteArray()
	var fingerprint: String = Roots.fingerprint(mesh)
	if fingerprint!=GuideSet.MESH_SHA256:
		return PackedByteArray()
	var active: Array = []
	for i: int in morphs.size():
		if not is_finite(morphs[i]):
			return PackedByteArray()
		if morphs[i]!=0.0:
			active.append({"index":i})
	if not active.is_empty():
		var shapes: Array = mesh.surface_get_blend_shape_arrays(0)
		if shapes.size()!=morphs.size():
			return PackedByteArray()
		for row: Dictionary in active:
			row.target = shapes[row.index][Mesh.ARRAY_VERTEX]
	return key_from_snapshot(fingerprint,mesh.get_blend_shape_mode(),morphs,inputs,active)

## Value-only equivalent of key_for(). Input arrays are captured from the
## verified canonical mesh on the main thread; hash calculation may run off it.
static func key_from_snapshot(fingerprint: String, mode: int, morphs: PackedFloat32Array, inputs: PackedByteArray, active: Array) -> PackedByteArray:
	if fingerprint!=GuideSet.MESH_SHA256 or inputs.is_empty():
		return PackedByteArray()
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256)!=OK:
		return PackedByteArray()
	context.update(var_to_bytes([ABI,Engine.get_version_info().string,fingerprint,mode,morphs]))
	context.update(inputs)
	var cursor: int = 0
	for i: int in morphs.size():
		if not is_finite(morphs[i]):
			return PackedByteArray()
		if morphs[i]==0.0:
			continue
		if cursor>=active.size() or active[cursor].index!=i or not active[cursor].target is PackedVector3Array:
			return PackedByteArray()
		var points: PackedVector3Array = active[cursor].target
		context.update(var_to_bytes([i,points.size()]))
		context.update(points.to_byte_array())
		cursor += 1
	return context.finish() if cursor==active.size() else PackedByteArray()

static func _put_vec(data: PackedByteArray, at: int, v: Vector3) -> void:
	# Packed arrays are shared across function calls in Godot until duplicated.
	data.encode_float(at,v.x)
	data.encode_float(at+4,v.y)
	data.encode_float(at+8,v.z)

static func _vec(data: PackedByteArray, at: int) -> Vector3:
	return Vector3(data.decode_float(at),data.decode_float(at+4),data.decode_float(at+8))

static func encode(key: PackedByteArray, source: Dictionary, meta: Dictionary) -> PackedByteArray:
	if key.size()!=32 or not Lod._valid_source(source) or not source.pin_fractions.is_empty():
		return PackedByteArray()
	var count: int = source.curves.size()
	if count<1 or count>MAX_ROOTS or meta.get("surface_omitted",-1)!=0 or meta.get("surface_samples")!=count or source.width_scales.size()!=count:
		return PackedByteArray()
	if not source.get("root_positions") is PackedVector3Array or not source.get("root_normals") is PackedVector3Array or source.root_positions.size()!=count or source.root_normals.size()!=count:
		return PackedByteArray()
	if not Lod._range(source.get("radius"),0.00001,0.00015) or not Lod._range(source.get("visual_scale"),1.0,4.0):
		return PackedByteArray()
	var size: int = HEADER+CHECKSUM+count*RECORD
	for id: int in count:
		if not source.curves.has(id):
			return PackedByteArray()
		size += source.curves[id].size()*12
	if size>MAX_BYTES:
		return PackedByteArray()
	var data := PackedByteArray()
	if data.resize(size)!=OK:
		return PackedByteArray()
	var magic: PackedByteArray = MAGIC.to_ascii_buffer()
	for i: int in 8:
		data[i] = magic[i]
	for i: int in 32:
		data[8+i] = key[i]
	data.encode_u32(40,count)
	data.encode_double(44,source.radius)
	data.encode_double(52,source.visual_scale)
	data.encode_u32(60,meta.get("surface_anterior_samples",0))
	data.encode_u32(64,meta.get("surface_front_dense_count",0))
	data.encode_u32(68,meta.get("surface_hairline_shortened",0))
	data.encode_double(72,meta.get("surface_spacing_m",0.0))
	var at: int = HEADER
	for id: int in count:
		var line: PackedVector3Array = source.curves[id]
		data.encode_u32(at,source.parents[id])
		data.encode_u32(at+4,line.size())
		data.encode_double(at+8,source.width_scales[id])
		_put_vec(data,at+16,source.root_positions[id])
		_put_vec(data,at+28,source.root_normals[id])
		at += RECORD
		for point: Vector3 in line:
			_put_vec(data,at,point)
			at += 12
	var digest: PackedByteArray = _sha(data.slice(0,at))
	if digest.size()!=CHECKSUM:
		return PackedByteArray()
	for i: int in CHECKSUM:
		data[at+i] = digest[i]
	# Refuse a write that cannot pass the same reader as a cold load.
	return data if not decode(key,data).is_empty() else PackedByteArray()

static func decode(key: PackedByteArray, data: PackedByteArray) -> Dictionary:
	if key.size()!=32 or data.size()<HEADER+RECORD+24+CHECKSUM or data.size()>MAX_BYTES:
		return {}
	if data.slice(0,8).get_string_from_ascii()!=MAGIC or data.slice(8,40)!=key:
		return {}
	var end: int = data.size()-CHECKSUM
	if _sha(data.slice(0,end))!=data.slice(end):
		return {}
	var count: int = data.decode_u32(40)
	var radius: float = data.decode_double(44)
	var scale: float = data.decode_double(52)
	var anterior: int = data.decode_u32(60)
	var dense: int = data.decode_u32(64)
	var shortened: int = data.decode_u32(68)
	var spacing: float = data.decode_double(72)
	if count<1 or count>MAX_ROOTS or end<HEADER+count*(RECORD+24) or not Lod._range(radius,0.00001,0.00015) or not Lod._range(scale,1.0,4.0) or anterior>count or dense>count or shortened>count or not Lod._range(spacing,0.0,1.0):
		return {}
	var curves: Dictionary[int,PackedVector3Array] = {}
	var widths: Dictionary = {}
	var parents: Dictionary = {}
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var at: int = HEADER
	for id: int in count:
		if at+RECORD>end:
			return {}
		var parent: int = data.decode_u32(at)
		var n: int = data.decode_u32(at+4)
		var width: float = data.decode_double(at+8)
		var pos: Vector3 = _vec(data,at+16)
		var normal: Vector3 = _vec(data,at+28)
		at += RECORD
		if parent>=768 or n<2 or n>64 or at+n*12>end or not Lod._range(width,0.25,1.0) or not pos.is_finite() or not normal.is_finite() or absf(normal.length()-1.0)>0.001:
			return {}
		var line := PackedVector3Array()
		for i: int in n:
			line.append(_vec(data,at))
			at += 12
		if not Lod._valid_line(line) or line[0].distance_to(pos)>0.00001:
			return {}
		curves[id] = line
		widths[id] = width
		parents[id] = parent
		positions.append(pos)
		normals.append(normal)
	if at!=end:
		return {}
	return {"source":{"curves":curves,"parents":parents,"width_scales":widths,"pin_fractions":{},"root_positions":positions,"root_normals":normals,"radius":radius,"visual_scale":scale},"meta":{"surface_samples":count,"surface_anterior_samples":anterior,"surface_front_dense_count":dense,"surface_hairline_shortened":shortened,"surface_spacing_m":spacing,"surface_omitted":0,"surface_attached":0,"surface_omitted_reasons":{},"surface_pin_error_m":0.0}}

static func load_slot(path: String, key: PackedByteArray) -> Dictionary:
	if path.is_empty() or key.size()!=32 or not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null:
		return {}
	var length: int = file.get_length()
	if length<HEADER+CHECKSUM or length>MAX_BYTES:
		file.close()
		return {}
	var data: PackedByteArray = file.get_buffer(length)
	file.close()
	return decode(key,data) if data.size()==length else {}

static func save_slot(path: String, key: PackedByteArray, source: Dictionary, meta: Dictionary) -> bool:
	var data: PackedByteArray = encode(key,source,meta)
	if path.is_empty() or data.is_empty():
		return false
	var absolute: String = ProjectSettings.globalize_path(path)
	if not absolute.is_absolute_path() or DirAccess.dir_exists_absolute(absolute):
		return false
	var temp: String = absolute+".tmp-%d-%d"%[Time.get_ticks_usec(),randi()]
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
