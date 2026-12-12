extends RefCounted
## TFX v4 interchange: body-local meters, independent guides, two fixed root samples.
## The upstream loader reads strand UVs unconditionally and pads to the next group of 64.
const HEADER_BYTES: int = 160
const POINT_COUNTS: Array[int] = [4,8,16,32,64]
const MAX_STRANDS: int = 98304
const MAX_SOURCE_POINTS: int = 256
const MIN_SEGMENT_M: float = 0.0000001
const MAX_COORD_M: float = 100.0

## IDs are nonnegative integers. Optional UVs must cover every ID or be empty.
## The format has no source IDs: result.ids maps file indices to original IDs.
## Additional attachments are unsupported. Errors preserve any existing destination.
static func write(path: String, curves: Dictionary, points_per_strand: int = 16, pins: Dictionary = {}, root_uvs: Dictionary = {}) -> Dictionary:
	var validation: String = _validate(path,curves,points_per_strand,pins,root_uvs)
	if not validation.is_empty():
		return _failure(validation)
	var ids: Array = curves.keys()
	ids.sort()
	var target: String = ProjectSettings.globalize_path(path)
	var temporary: String = target+".tmp-"+str(OS.get_process_id())+"-"+str(Time.get_ticks_usec())
	if FileAccess.file_exists(temporary):
		return _failure("temporary_file_exists")
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if file == null:
		return _failure("open_failed: "+str(FileAccess.get_open_error()))
	var metrics: Dictionary = {"strands":ids.size(),"points_per_strand":points_per_strand,
		"loader_padded_strands":(ids.size() - ids.size()%64)+64,"root_uvs_supplied":not root_uvs.is_empty(),
		"source_length_m":0.0,"exported_length_m":0.0,"max_length_error_m":0.0,
		"max_relative_length_error":0.0,"max_arc_correspondence_error_m":0.0,
		"max_second_anchor_shift_m":0.0}
	var error: String = _write_payload(file,curves,ids,points_per_strand,root_uvs,metrics)
	file.flush()
	if file.get_error()!=OK and error.is_empty():
		error = "write_failed: "+str(file.get_error())
	file.close()
	if error.is_empty():
		var rename_error: Error = DirAccess.rename_absolute(temporary,target)
		if rename_error!=OK:
			error = "rename_failed: "+str(rename_error)
	if not error.is_empty():
		var remove_error: Error = DirAccess.remove_absolute(temporary)
		if remove_error!=OK:
			error += "; temporary_cleanup_failed: "+str(remove_error)
		return _failure(error)
	metrics["padding_strands"] = metrics.loader_padded_strands-ids.size()
	metrics["file_bytes"] = HEADER_BYTES+ids.size()*(points_per_strand*16+8)
	return {"ok":true,"error":"","metrics":metrics,"ids":ids}

static func _validate(path: String, curves: Dictionary, count: int, pins: Dictionary, uvs: Dictionary) -> String:
	if path.is_empty() or path.get_extension().to_lower()!="tfx" or not (path.is_absolute_path() or path.begins_with("user://") or path.begins_with("res://")):
		return "invalid_output_path"
	if count not in POINT_COUNTS or curves.is_empty() or curves.size()>MAX_STRANDS:
		return "invalid_strand_or_point_count"
	if not pins.is_empty():
		return "unsupported_pinned_or_attached_strands"
	if not uvs.is_empty() and uvs.size()!=curves.size():
		return "incomplete_root_uvs"
	for id: Variant in curves:
		if not id is int or id<0:
			return "invalid_source_id"
		var points: Variant = curves[id]
		if not points is PackedVector3Array or points.size()<2 or points.size()>MAX_SOURCE_POINTS:
			return "invalid_source_curve: "+str(id)
		if not uvs.is_empty():
			var uv: Variant = uvs.get(id)
			if not uv is Vector2 or not uv.is_finite() or uv.x<0.0 or uv.x>1.0 or uv.y<0.0 or uv.y>1.0:
				return "invalid_root_uv: "+str(id)
	return ""

static func _write_payload(file: FileAccess, curves: Dictionary, ids: Array, count: int, uvs: Dictionary, metrics: Dictionary) -> String:
	file.big_endian = false
	file.store_float(4.0)
	for field: int in [ids.size(),count,HEADER_BYTES,HEADER_BYTES+ids.size()*count*16]:
		file.store_32(field)
	for index: int in 35:
		file.store_32(0)
	for id: int in ids:
		var source: PackedVector3Array = curves[id]
		var arc: PackedFloat64Array = _arc(source)
		if arc.is_empty():
			return "invalid_source_geometry: "+str(id)
		var sampled: PackedVector3Array = _resample(source,arc,count)
		var sampled_arc: PackedFloat64Array = _arc(sampled)
		if sampled_arc.is_empty():
			return "degenerate_resampled_geometry: "+str(id)
		_measure(source,arc,sampled,sampled_arc,metrics)
		var payload := PackedFloat32Array()
		payload.resize(count*4)
		for index: int in count:
			var point: Vector3 = sampled[index]
			payload[index*4] = point.x
			payload[index*4+1] = point.y
			payload[index*4+2] = point.z
			payload[index*4+3] = 0.0 if index<2 else 1.0
		if not file.store_buffer(payload.to_byte_array()):
			return "position_write_failed"
	var uv_payload := PackedFloat32Array()
	uv_payload.resize(ids.size()*2)
	if not uvs.is_empty():
		for index: int in ids.size():
			var uv: Vector2 = uvs[ids[index]]
			uv_payload[index*2] = uv.x
			uv_payload[index*2+1] = uv.y
	return "" if file.store_buffer(uv_payload.to_byte_array()) else "uv_write_failed"

static func _arc(points: PackedVector3Array) -> PackedFloat64Array:
	var arc := PackedFloat64Array([0.0])
	for index: int in points.size():
		var point: Vector3 = points[index]
		if not point.is_finite() or point.abs().length()>MAX_COORD_M:
			return PackedFloat64Array()
		if index>0:
			var distance: float = point.distance_to(points[index-1])
			if distance<MIN_SEGMENT_M:
				return PackedFloat64Array()
			arc.append(arc[-1]+distance)
	return arc

static func _resample(points: PackedVector3Array, arc: PackedFloat64Array, count: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(count)
	result[0] = points[0]
	result[-1] = points[-1]
	var segment: int = 1
	for index: int in range(1,count-1):
		var distance: float = arc[-1]*float(index)/float(count-1)
		while segment<arc.size()-1 and arc[segment]<distance:
			segment += 1
		var fraction: float = (distance-arc[segment-1])/(arc[segment]-arc[segment-1])
		result[index] = points[segment-1].lerp(points[segment],fraction)
	return result

static func _measure(source: PackedVector3Array, arc: PackedFloat64Array, sampled: PackedVector3Array, sampled_arc: PackedFloat64Array, metrics: Dictionary) -> void:
	var error: float = absf(sampled_arc[-1]-arc[-1])
	metrics.source_length_m += arc[-1]
	metrics.exported_length_m += sampled_arc[-1]
	metrics.max_length_error_m = maxf(metrics.max_length_error_m,error)
	metrics.max_relative_length_error = maxf(metrics.max_relative_length_error,error/arc[-1])
	metrics.max_second_anchor_shift_m = maxf(metrics.max_second_anchor_shift_m,source[1].distance_to(sampled[1]))
	# Piecewise-linear curves: the maximum correspondence deviation occurs at
	# a breakpoint. Export breakpoints lie on the source, so source vertices suffice.
	for index: int in source.size():
		var scaled: float = arc[index]/arc[-1]*float(sampled.size()-1)
		var lower: int = mini(floori(scaled),sampled.size()-2)
		var approximation: Vector3 = sampled[lower].lerp(sampled[lower+1],clampf(scaled-lower,0.0,1.0))
		metrics.max_arc_correspondence_error_m = maxf(metrics.max_arc_correspondence_error_m,source[index].distance_to(approximation))

static func _failure(reason: String) -> Dictionary:
	return {"ok":false,"error":reason,"metrics":{},"ids":[]}
