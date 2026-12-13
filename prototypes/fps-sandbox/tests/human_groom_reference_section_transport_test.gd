extends SceneTree
const Transport = preload("res://systems/character/groom/curves/reference_section_transport.gd")

class ReviewSurface extends RefCounted:
	var blocked: bool = false
	func prepare_contacts() -> bool:
		return true
	func segment_contact(a: Vector3,b: Vector3) -> Dictionary:
		if absf(a.z-b.z)>1.0:
			return {"point":Vector3(a.x,a.y,0.10)}
		return {"point":a.lerp(b,0.5)} if blocked else {}

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var rows: Array = []
	for i: int in 60:
		rows.append({"id":i,"u":0.040+0.040*pow(float(i)/59.0,2.0)})
	var offsets: Dictionary = Transport.rank_offsets(rows)
	_expect(not offsets.is_empty(),"Clustered section has a nonzero redistribution")
	var previous: float = -INF
	var bounded: bool = true
	for row: Dictionary in rows:
		var delta: float = offsets.get(row.id,0.0)
		var target: float = row.u+delta
		bounded=bounded and absf(delta)<=Transport.MAX_SHIFT and target>=previous and target>=0.04 and target<=0.080001
		previous=target
	_expect(bounded,"Monotone bounded targets within original envelope")
	_expect(not offsets.has(0) and not offsets.has(59),"Extreme fibres fixed")
	var reverse_rows: Array = rows.duplicate()
	reverse_rows.reverse()
	_expect(Transport.rank_offsets(reverse_rows)==offsets and reverse_rows[0].id==59,"Deterministic rank independent of input order without mutating input")
	_expect(Transport.rank_offsets(rows.slice(0,5)).is_empty(),"Sparse group untouched")
	var equal: Array = []
	for i: int in 20:
		equal.append({"id":i,"u":0.05})
	_expect(Transport.rank_offsets(equal).is_empty(),"No invented width for zero-width group")
	var line := PackedVector3Array([Vector3(0,0.3,0),Vector3(0,0.2,0),Vector3(0,0.1,0)])
	_expect(Transport.section(line,0.15).is_equal_approx(Vector3(0,0.15,0)),"Interpolated section")
	_expect(not Transport.section(line,0.0).is_finite(),"Missing section explicit")
	_test_batch()
	print("Human groom reference section transport: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)

func _test_batch() -> void:
	var positions := PackedVector3Array()
	for i: int in 768:
		positions.append(Vector3(0.10 if i%2==0 else -0.10,0.20 if i%3==0 else 0.0,0.07 if i%5==0 else -0.07))
	var curves: Dictionary = {}
	var parents: Dictionary = {}
	for i: int in 60:
		var x: float = 0.040+0.040*pow(float(i)/59.0,2.0)
		var line := PackedVector3Array()
		for j: int in 64:
			line.append(Vector3(x,0.14-j*0.010,0.16+0.02*float(i%7)/6.0))
		curves[i]=line
		parents[i]=i
	var source: Dictionary = {"curves":curves,"parents":parents,"width_scales":{},"attached":0,"omitted":0}
	var surface := ReviewSurface.new()
	var result: Dictionary = Transport.apply(source,{},positions,PackedVector3Array(),{},surface)
	if not _expect(not result.is_empty() and result.sheet_changed>0,"Full batch moves eligible daughter fibres"):
		return
	_expect(result.curves.size()==curves.size() and result.parents==parents,"Population and parent IDs preserved")
	_expect(result.sheet_sections_after[3].gap95_mm<result.sheet_sections_before[3].gap95_mm,"Upper-chest section gaps improve")
	var fixed: bool = true
	var protected: int = 0
	for id: int in curves:
		var a: PackedVector3Array = curves[id]
		var b: PackedVector3Array = result.curves[id]
		fixed=fixed and a[0]==b[0] and a[1]==b[1] and (a[-1]-a[-2]).is_equal_approx(b[-1]-b[-2])
		if id%7==6:
			protected+=1
			fixed=fixed and a==b
	_expect(fixed,"Root edge, released tail and leading profile layer unchanged")
	_expect(result.sheet_profile_protected>=protected and protected>0,"Protection covers the leading profile layer")
	surface.blocked=true
	var refused: Dictionary = Transport.apply(source,{},positions,PackedVector3Array(),{},surface)
	_expect(not refused.is_empty() and refused.sheet_changed==0 and refused.sheet_collision_refused>0 and refused.curves==curves,"Collision rejects whole candidate fibre")
	_expect(Transport.apply(source,{},positions,PackedVector3Array(),{},surface,NAN).is_empty(),"Nonfinite strength rejected")
	var malformed: Dictionary = source.duplicate()
	malformed.curves={0:PackedVector3Array([Vector3.ZERO,Vector3(NAN,0,0)])}
	_expect(Transport.apply(malformed,{},positions,PackedVector3Array(),{},surface).is_empty(),"Nonfinite geometry rejected before section analysis")

func _expect(ok: bool,message: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",message)
	return ok
