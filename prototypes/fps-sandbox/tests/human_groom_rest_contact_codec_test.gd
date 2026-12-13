extends SceneTree
const Codec = preload("res://systems/character/groom/rendering/scalp_rest_contact_codec.gd")
const KEY := "fixture-dependency-key-v1"
var checks := 0
var failures := 0

func expect(ok: bool,label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",label)
	return ok

func line(x: float,turned: bool = false) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x,0,0),Vector3(x,0.01,0),Vector3(x+0.01,0.01,0) if turned else Vector3(x,0.02,0),Vector3(x+0.01,0.02,0) if turned else Vector3(x,0.03,0)])

func resign(data: PackedByteArray) -> PackedByteArray:
	var end := data.size()-32
	var digest := Codec._sha(data.slice(0,end))
	for i: int in 32:
		data[end+i] = digest[i]
	return data

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := {0:line(0),1:line(0.1),2:line(0.2)}
	var b := {0:line(0,true),1:line(0.1),2:line(0.2,true)}
	var data := Codec.encode(KEY,a,b)
	expect(data.size()==176,"two sparse records, fixed size")
	var decoded := Codec.decode(KEY,a,data)
	expect(not decoded.is_empty() and decoded.get("changed")==2 and decoded.get("curves")==b,"exact roundtrip")
	var bit_exact := not decoded.is_empty()
	if bit_exact:
		for id: int in b:
			bit_exact = bit_exact and decoded.curves[id].to_byte_array()==b[id].to_byte_array()
	expect(bit_exact,"every packed point byte exact")
	expect(Codec.encode(KEY,a,b)==data,"deterministic bytes")
	expect(a[0]==line(0) and a[2]==line(0.2),"baseline immutable")
	expect(Codec.decode(KEY,a,Codec.encode(KEY,a,a)).get("changed")==0,"zero changes supported")
	expect(Codec.decode("wrong-key",a,data).is_empty(),"wrong key")
	expect(Codec.encode("",a,b).is_empty(),"empty key")
	expect(Codec.decode(KEY,a,data.slice(0,data.size()-1)).is_empty(),"truncated checksum")
	var shortened := data.slice(0,111)
	shortened.append_array(PackedByteArray(data.slice(data.size()-32)))
	expect(Codec.decode(KEY,a,resign(shortened)).is_empty(),"truncated records with valid checksum")
	var bad := data.duplicate()
	bad[90] ^= 1
	expect(Codec.decode(KEY,a,bad).is_empty(),"checksum rejects corruption")
	bad = data.duplicate()
	bad.encode_u32(112,0)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"duplicate record id with valid checksum")
	bad = data.duplicate()
	bad.encode_u32(112,3)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"out-of-range record id")
	bad = data.duplicate()
	bad.encode_u32(80,2)
	bad.encode_u32(112,0)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"out-of-order records")
	bad = data.duplicate()
	bad.encode_u32(84,65)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"invalid knot count")
	bad = data.duplicate()
	bad.encode_u32(84,5)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"mismatched knot count")
	bad = data.duplicate()
	bad.encode_float(88,NAN)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"NaN with valid checksum")
	bad = data.duplicate()
	bad.encode_float(88,INF)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"infinity with valid checksum")
	bad = data.duplicate()
	bad.encode_float(88,0.5)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"changed edge length")
	bad = data.duplicate()
	bad.encode_u32(72,2)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"wrong population")
	bad = data.duplicate()
	bad.encode_u32(76,1)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"trailing record")
	bad = data.duplicate()
	bad.encode_u32(76,3)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"missing record")
	expect(Codec.decode(KEY,{1:a[1],0:a[0],2:a[2]},data).is_empty(),"wrong baseline iteration order")
	expect(Codec.decode(KEY,{0:a[0],1:a[1],2:line(0.21)},data).is_empty(),"wrong baseline even with matching key")
	expect(Codec.encode(KEY,a,{2:b[2],0:b[0],1:b[1]}).is_empty(),"wrong corrected iteration order")
	var invalid := b.duplicate(true)
	var shifted: PackedVector3Array = invalid[0].duplicate()
	shifted[0] = Vector3(0,0,0.0001)
	invalid[0] = shifted
	expect(Codec.encode(KEY,a,invalid).is_empty(),"root moved")
	shifted = b[0].duplicate()
	shifted[1] = Vector3(0,0.01,0.0001)
	invalid[0] = shifted
	expect(Codec.encode(KEY,a,invalid).is_empty(),"first edge moved")
	shifted = b[0].duplicate()
	shifted[2] = Vector3(NAN,0,0)
	invalid[0] = shifted
	expect(Codec.encode(KEY,a,invalid).is_empty(),"invalid corrected value")
	expect(Codec.encode(KEY,a,{0:b[0],1:b[1]}).is_empty(),"missing corrected strand")
	bad = data.duplicate()
	bad.encode_float(88,0.0)
	bad.encode_float(92,0.02)
	bad.encode_float(96,0.0)
	bad.encode_float(100,0.0)
	bad.encode_float(104,0.03)
	bad.encode_float(108,0.0)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"redundant unchanged record")
	var oversized := PackedByteArray()
	oversized.resize(Codec.MAX_BYTES+1)
	expect(Codec.decode(KEY,a,oversized).is_empty(),"oversized payload")
	_boundaries(a,b,data)
	print("Human groom rest contact codec: %d passed, %d failed (%d bytes)"%[checks-failures,failures,data.size()])
	quit(0 if failures==0 else 1)

func _boundaries(a: Dictionary,b: Dictionary,data: PackedByteArray) -> void:
	var bad: PackedByteArray = data.duplicate()
	bad[0] = 0
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"wrong format magic")
	bad = data.duplicate()
	bad.encode_u32(72,Codec.MAX_CURVES+1)
	expect(Codec.decode(KEY,a,resign(bad)).is_empty(),"population cap")
	expect(Codec.encode(KEY,{},{}).is_empty(),"empty population")
	expect(Codec.encode(KEY,{0:a[0],2:a[2]},{0:b[0],2:b[2]}).is_empty(),"noncontiguous sample IDs")
	expect(Codec.encode(KEY,{0:[Vector3.ZERO]},{0:[Vector3.ZERO]}).is_empty(),"nonpacked curves rejected")
	expect(Codec.encode("x".repeat(257),a,b).is_empty(),"key byte cap")
	expect(not Codec.encode("x".repeat(256),a,b).is_empty(),"maximum key length accepted")
	var full := PackedVector3Array()
	for i: int in 64:
		full.append(Vector3(0,float(i)*0.01,0))
	var turned: PackedVector3Array = full.duplicate()
	for i: int in range(2,64):
		turned[i] = Vector3(float(i-1)*0.01,0.01,0)
	var typed_baseline: Dictionary[int,PackedVector3Array] = {0:full}
	var typed_corrected: Dictionary[int,PackedVector3Array] = {0:turned}
	typed_baseline.make_read_only()
	typed_corrected.make_read_only()
	var boundary: PackedByteArray = Codec.encode(KEY,typed_baseline,typed_corrected)
	var restored: Dictionary = Codec.decode(KEY,typed_baseline,boundary)
	expect(boundary.size()==Codec.HEADER+8+62*12+Codec.CHECKSUM and not restored.is_empty() and restored.curves[0].to_byte_array()==turned.to_byte_array(),"64 knots and read-only typed source")
	var too_many: PackedVector3Array = full.duplicate()
	too_many.append(Vector3(0,0.64,0))
	expect(Codec.encode(KEY,{0:too_many},{0:too_many}).is_empty(),"65 knots rejected")
	var too_few: PackedVector3Array = full.slice(0,3)
	expect(Codec.encode(KEY,{0:too_few},{0:too_few}).is_empty(),"three knots rejected")
	var short := PackedVector3Array([Vector3.ZERO,Vector3(0,0.0001,0),Vector3(0,0.0002,0),Vector3(0,0.0003,0)])
	expect(Codec.encode(KEY,{0:short},{0:short}).is_empty(),"arc below one millimeter rejected")
	var long := PackedVector3Array([Vector3.ZERO,Vector3(0,0.4,0),Vector3(0,0.8,0),Vector3(0,1.2,0)])
	expect(Codec.encode(KEY,{0:long},{0:long}).is_empty(),"arc above one meter rejected")
	var zero_edge: PackedVector3Array = a[0].duplicate()
	zero_edge[2] = zero_edge[1]
	expect(Codec.encode(KEY,{0:zero_edge},{0:zero_edge}).is_empty(),"zero length edge rejected")
	var almost: PackedVector3Array = b[0].duplicate()
	almost[2].x += 0.0000015
	expect(not Codec.encode(KEY,{0:a[0]},{0:almost}).is_empty(),"sub-tolerance edge change accepted")
	almost[2].x += 0.000002
	expect(Codec.encode(KEY,{0:a[0]},{0:almost}).is_empty(),"above-tolerance edge change rejected")
