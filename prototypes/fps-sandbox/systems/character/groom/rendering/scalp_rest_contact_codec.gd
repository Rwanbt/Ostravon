extends RefCounted
## Fixed binary sparse rest-contact patch, no Variant/object decoding.
## The caller supplies the full solver/rest-anatomy dependency fingerprint.
## This codec also binds the exact ordered baseline curve bytes. It does not
## certify contact clearance or authorize reuse with a different rest body.
## A miss or invalid value returns an empty result without modifying inputs.
## Header: magic, key SHA-256, ordered baseline SHA-256, population, patches.
## Each patch: sample ID, knot count, float32 XYZ for knots after the anchors.
## Trailer: SHA-256 of header and records (integrity, not authentication).
const MAGIC := "OSTPAT01"
const HEADER := 80
const CHECKSUM := 32
const MAX_BYTES := 8 * 1024 * 1024
const MAX_CURVES := 49152
const MAX_KNOTS := 64
const MIN_EDGE := 0.000001
const EDGE_TOLERANCE := 0.000002

static func _sha(bytes: PackedByteArray) -> PackedByteArray:
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK or ctx.update(bytes) != OK:
		return PackedByteArray()
	return ctx.finish()

static func _key(key: String) -> PackedByteArray:
	var raw := key.to_utf8_buffer()
	return _sha(raw) if raw.size() > 0 and raw.size() <= 256 else PackedByteArray()

static func _valid(line: PackedVector3Array) -> bool:
	if line.size() < 4 or line.size() > MAX_KNOTS:
		return false
	var total := 0.0
	for i: int in line.size():
		if not line[i].is_finite():
			return false
		if i > 0:
			var edge := line[i].distance_to(line[i-1])
			if not is_finite(edge) or edge < MIN_EDGE:
				return false
			total += edge
	return total >= 0.001 and total <= 1.000002

static func _baseline(curves: Dictionary) -> PackedByteArray:
	if curves.is_empty() or curves.size() > MAX_CURVES:
		return PackedByteArray()
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return PackedByteArray()
	var expected := 0
	var frame := PackedByteArray()
	frame.resize(8)
	for id: Variant in curves:
		if not id is int or id != expected or not curves[id] is PackedVector3Array:
			return PackedByteArray()
		var line: PackedVector3Array = curves[id]
		if not _valid(line):
			return PackedByteArray()
		frame.encode_u32(0,id)
		frame.encode_u32(4,line.size())
		if ctx.update(frame) != OK or ctx.update(line.to_byte_array()) != OK:
			return PackedByteArray()
		expected += 1
	return ctx.finish()

static func _pair(a: PackedVector3Array,b: PackedVector3Array) -> bool:
	if a.size() != b.size() or not _valid(b) or a.slice(0,2).to_byte_array() != b.slice(0,2).to_byte_array():
		return false
	for i: int in range(1,a.size()):
		if absf(a[i].distance_to(a[i-1])-b[i].distance_to(b[i-1])) > EDGE_TOLERANCE:
			return false
	return true

static func encode(key: String,baseline: Dictionary,corrected: Dictionary) -> PackedByteArray:
	var key_hash := _key(key)
	var source_hash := _baseline(baseline)
	if key_hash.size() != 32 or source_hash.size() != 32 or corrected.size() != baseline.size():
		return PackedByteArray()
	var changed: Array[int] = []
	var expected := 0
	var size := HEADER + CHECKSUM
	for id: Variant in corrected:
		if not id is int or id != expected or not corrected[id] is PackedVector3Array:
			return PackedByteArray()
		var a: PackedVector3Array = baseline[id]
		var b: PackedVector3Array = corrected[id]
		if not _pair(a,b):
			return PackedByteArray()
		if a.to_byte_array() != b.to_byte_array():
			changed.append(id)
			size += 8 + (b.size()-2)*12
			if size > MAX_BYTES:
				return PackedByteArray()
		expected += 1
	var data := MAGIC.to_ascii_buffer()
	data.append_array(key_hash)
	data.append_array(source_hash)
	if data.resize(size) != OK:
		return PackedByteArray()
	data.encode_u32(72,baseline.size())
	data.encode_u32(76,changed.size())
	var at := HEADER
	for id: int in changed:
		var line: PackedVector3Array = corrected[id]
		data.encode_u32(at,id)
		data.encode_u32(at+4,line.size())
		at += 8
		for i: int in range(2,line.size()):
			var point := line[i]
			data.encode_float(at,point.x)
			data.encode_float(at+4,point.y)
			data.encode_float(at+8,point.z)
			at += 12
	var digest := _sha(data.slice(0,at))
	if digest.size() != CHECKSUM:
		return PackedByteArray()
	for i: int in CHECKSUM:
		data[at+i] = digest[i]
	# Refuse precision loss, including on a double-precision engine.
	var restored := decode(key,baseline,data)
	if restored.is_empty():
		return PackedByteArray()
	for id: int in changed:
		if restored.curves[id].to_byte_array() != corrected[id].to_byte_array():
			return PackedByteArray()
	return data

static func decode(key: String,baseline: Dictionary,data: PackedByteArray) -> Dictionary:
	if data.size() < HEADER+CHECKSUM or data.size() > MAX_BYTES:
		return {}
	var key_hash := _key(key)
	if key_hash.size() != 32 or data.slice(0,8).get_string_from_ascii() != MAGIC or data.slice(8,40) != key_hash:
		return {}
	var end := data.size()-CHECKSUM
	if _sha(data.slice(0,end)) != data.slice(end):
		return {}
	var count := data.decode_u32(72)
	var changes := data.decode_u32(76)
	if count < 1 or count > MAX_CURVES or count != baseline.size() or changes > count or changes > (end-HEADER)/32:
		return {}
	var source_hash := _baseline(baseline)
	if source_hash.size() != 32 or data.slice(40,72) != source_hash:
		return {}
	var out := baseline.duplicate()
	var at := HEADER
	var previous := -1
	for record: int in changes:
		if at+8 > end:
			return {}
		var id := data.decode_u32(at)
		var knots := data.decode_u32(at+4)
		at += 8
		if id <= previous or id >= count or knots < 4 or knots > MAX_KNOTS or at+(knots-2)*12 > end:
			return {}
		var a: PackedVector3Array = baseline[id]
		if a.size() != knots:
			return {}
		var b := a.duplicate()
		for i: int in range(2,knots):
			b[i] = Vector3(data.decode_float(at),data.decode_float(at+4),data.decode_float(at+8))
			at += 12
		if not _pair(a,b) or a.to_byte_array() == b.to_byte_array():
			return {}
		out[id] = b
		previous = id
	if at != end:
		return {}
	return {"curves":out,"changed":changes}
