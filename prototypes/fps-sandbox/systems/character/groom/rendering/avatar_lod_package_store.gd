extends RefCounted
## Disposable CPU-only slot. Stores source IDs and exact source knot indices,
## never geometry copies or GPU resources. Single writer per slot.
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
const MAGIC: String = "OSTLOD01"
const ABI: String = "avatar-ribbon-spatial-rdp-v1-native-vector-bytes"
const MAX_FIBERS: int = 6144
const MAX_BYTES: int = 16*1024*1024
const HEADER: int = 48
const CHECKSUM: int = 32

static func _sha(bytes: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish()

static func key_for(source: Dictionary) -> PackedByteArray:
	if not source.get("curves") is Dictionary or source.curves.size()>MAX_FIBERS or not Lod._valid_source(source) or not source.pin_fractions.is_empty() or not Lod._range(source.get("radius"),0.00001,0.00015) or not Lod._range(source.get("visual_scale"),1.0,4.0):
		return PackedByteArray()
	var ids: Array = source.curves.keys()
	ids.sort()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(ABI.to_utf8_buffer())
	var header := PackedByteArray()
	header.resize(20)
	header.encode_u32(0,ids.size())
	header.encode_double(4,float(source.radius))
	header.encode_double(12,float(source.visual_scale))
	hash.update(header)
	for id: int in ids:
		var line: PackedVector3Array = source.curves[id]
		var record := PackedByteArray()
		record.resize(19)
		record.encode_u32(0,id)
		record.encode_u32(4,source.parents[id])
		record[8] = int(source.width_scales.has(id))
		record.encode_double(9,float(source.width_scales.get(id,1.0)))
		record[17] = line.size()
		# Exact native Vector3 bytes, no quantization. Precision/architecture
		# changes may invalidate this disposable local package.
		var geometry: PackedByteArray = line.to_byte_array()
		record[18] = geometry.size()/line.size()
		if record[18] not in [12,24]:
			return PackedByteArray()
		hash.update(record)
		hash.update(geometry)
	return hash.finish()

## Validate the exact deterministic density membership without running the
## recursive geometric simplifier. Parent protection is part of the ABI.
static func _expected(source: Dictionary) -> Dictionary:
	var ids: Array[int] = []
	ids.assign(source.curves.keys())
	ids.sort()
	var order: Array[int] = Lod._spatial_order(ids,source.curves)
	var mandatory: Dictionary = Lod._mandatory(order,source.parents,source.pin_fractions)
	var result: Dictionary = {"mandatory":mandatory.size(),"source_points":0}
	for id: int in ids:
		result.source_points += source.curves[id].size()
	for level: int in [Lod.MID,Lod.FAR]:
		var budget: int = ceili(float(ids.size())/(2.0 if level==Lod.MID else 4.0))
		var chosen: Dictionary = mandatory.duplicate()
		for id: int in order:
			if chosen.size()>=maxi(budget,mandatory.size()):
				break
			chosen[id] = true
		var selected: Array = chosen.keys()
		selected.sort()
		result[level] = PackedInt32Array(selected)
	return result

static func _knot_indices(original: PackedVector3Array, reduced: PackedVector3Array) -> PackedByteArray:
	var result := PackedByteArray()
	if original==reduced:
		for i: int in original.size():
			result.append(i)
		return result
	if reduced.size()<4 or reduced.size()>=original.size() or reduced[0]!=original[0] or reduced[1]!=original[1] or reduced[-2]!=original[-2] or reduced[-1]!=original[-1]:
		return result
	result.append(0)
	result.append(1)
	var cursor: int = 2
	for i: int in range(2,reduced.size()-2):
		var point: Vector3 = reduced[i]
		while cursor<original.size()-2 and original[cursor]!=point:
			cursor += 1
		if cursor>=original.size()-2:
			return PackedByteArray()
		result.append(cursor)
		cursor += 1
	result.append(original.size()-2)
	result.append(original.size()-1)
	return result

## Validate knots without recomputing RDP. Retain endpoint tangents, every
## protected sharp turn, and the original selector's chord/arc limits.
static func _validate_knots(line: PackedVector3Array, knots: PackedByteArray, level: int) -> Dictionary:
	var n: int = line.size()
	var count: int = knots.size()
	if count<2 or count>n or knots[0]!=0 or knots[count-1]!=n-1:
		return {}
	var cap: int = 24 if level==Lod.MID else 12
	if count<n and (count>cap or n<=cap or count<4 or knots[1]!=1 or knots[count-2]!=n-2):
		return {}
	var reduced := PackedVector3Array()
	var previous: int = -1
	var included: Dictionary = {}
	var error: float = 0.0
	for index: int in knots:
		if index<=previous or index>=n:
			return {}
		if previous>=0 and index>previous+1:
			error = maxf(error,Lod._farthest(line,previous,index).error)
		reduced.append(line[index])
		included[index] = true
		previous = index
	if count==n:
		return {"line":line,"error":0.0,"length_error":0.0,"unsafe":n>cap}
	for i: int in range(2,n-2):
		if not included.has(i) and (line[i]-line[i-1]).normalized().dot((line[i+1]-line[i]).normalized())<0.5:
			return {}
	var length_error: float = maxf(0.0,1.0-Lod._length(reduced)/Lod._length(line))
	if error>(0.00035 if level==Lod.MID else 0.0007) or length_error>(0.01 if level==Lod.MID else 0.02) or not Lod._valid_line(reduced):
		return {}
	return {"line":reduced,"error":error,"length_error":length_error,"unsafe":false}

static func encode(source: Dictionary, mid: Dictionary, far: Dictionary) -> PackedByteArray:
	var key: PackedByteArray = key_for(source)
	if key.is_empty():
		return PackedByteArray()
	var expected: Dictionary = _expected(source)
	var data := PackedByteArray()
	data.resize(HEADER)
	for i: int in 8:
		data[i] = MAGIC.unicode_at(i)
	for i: int in 32:
		data[8+i] = key[i]
	data.encode_u32(40,expected[Lod.MID].size())
	data.encode_u32(44,expected[Lod.FAR].size())
	for level: int in [Lod.MID,Lod.FAR]:
		var selection: Dictionary = mid if level==Lod.MID else far
		var ids: PackedInt32Array = expected[level]
		if selection.get("level")!=level or selection.get("ids")!=ids or not selection.get("curves") is Dictionary or selection.curves.size()!=ids.size() or not selection.get("parents") is Dictionary or selection.parents.size()!=ids.size() or not selection.get("width_scales") is Dictionary or not selection.get("pin_fractions") is Dictionary or not selection.pin_fractions.is_empty():
			return PackedByteArray()
		var width_count: int = 0
		for id: int in ids:
			if not selection.curves.get(id) is PackedVector3Array or selection.parents.get(id)!=source.parents[id] or selection.width_scales.has(id)!=source.width_scales.has(id) or selection.width_scales.get(id)!=source.width_scales.get(id):
				return PackedByteArray()
			width_count += int(source.width_scales.has(id))
			var knots: PackedByteArray = _knot_indices(source.curves[id],selection.curves[id])
			if _validate_knots(source.curves[id],knots,level).is_empty():
				return PackedByteArray()
			var at: int = data.size()
			data.resize(at+5)
			data.encode_u32(at,id)
			data[at+4] = knots.size()
			data.append_array(knots)
		if selection.width_scales.size()!=width_count:
			return PackedByteArray()
	if data.size()+CHECKSUM>MAX_BYTES:
		return PackedByteArray()
	data.append_array(_sha(data))
	return data

static func decode(source: Dictionary, data: PackedByteArray) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	if data.size()<HEADER+CHECKSUM or data.size()>MAX_BYTES or data.slice(0,8).get_string_from_ascii()!=MAGIC:
		return {}
	var key: PackedByteArray = key_for(source)
	if key.is_empty() or key!=data.slice(8,40):
		return {}
	var end: int = data.size()-CHECKSUM
	if _sha(data.slice(0,end))!=data.slice(end):
		return {}
	var expected: Dictionary = _expected(source)
	var cursor: int = HEADER
	var result: Dictionary = {}
	for level: int in [Lod.MID,Lod.FAR]:
		var ids: PackedInt32Array = expected[level]
		if data.decode_u32(40 if level==Lod.MID else 44)!=ids.size():
			return {}
		var selection: Dictionary = {"curves":{},"width_scales":{},"pin_fractions":{},"parents":{},
			"ids":PackedInt32Array(),"level":level,"source_fibers":source.curves.size(),"fibers":ids.size(),
			"budget":ceili(float(source.curves.size())/(2.0 if level==Lod.MID else 4.0)),"mandatory":expected.mandatory,
			"source_points":expected.source_points,"selected_source_points":0,"points":0,"max_error_m":0.0,
			"max_relative_length_error":0.0,"coarsened_fibers":0,"unsafe_fibers":0,"pinned_fibers":0}
		for id: int in ids:
			if cursor+5>end or data.decode_u32(cursor)!=id:
				return {}
			var count: int = data[cursor+4]
			cursor += 5
			if count<2 or count>Lod.MAX_POINTS or cursor+count>end:
				return {}
			var reduced: Dictionary = _validate_knots(source.curves[id],data.slice(cursor,cursor+count),level)
			if reduced.is_empty():
				return {}
			cursor += count
			Lod._store(selection,id,reduced,source.curves[id].size(),source.parents[id],source.width_scales,source.pin_fractions,false)
		selection.density = float(selection.fibers)/selection.source_fibers
		selection.select_ms = (Time.get_ticks_usec()-started)/1000.0
		result[level] = selection
	return result if cursor==end else {}

static func load_slot(path: String, source: Dictionary) -> Dictionary:
	if path.is_empty():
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
	return decode(source,data) if data.size()==length else {}

static func save_slot(path: String, source: Dictionary, mid: Dictionary, far: Dictionary) -> bool:
	var data: PackedByteArray = encode(source,mid,far)
	if path.is_empty() or data.is_empty():
		return false
	var absolute: String = ProjectSettings.globalize_path(path)
	if not absolute.is_absolute_path() or DirAccess.dir_exists_absolute(absolute):
		return false
	var temporary: String = absolute+".tmp-%d-%d"%[Time.get_ticks_usec(),randi()]
	if FileAccess.file_exists(temporary):
		return false
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:
		return false
	file.store_buffer(data)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error!=OK or DirAccess.rename_absolute(temporary,absolute)!=OK:
		DirAccess.remove_absolute(temporary)
		return false
	return true
