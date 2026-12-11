extends SceneTree
const DNA = preload("res://systems/character/human_dna.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Frames = preload("res://systems/character/groom/curves/curve_frames.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	_run.call_deferred()
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
func _run() -> void:
	var dna: RefCounted = DNA.new()
	var legacy: Dictionary = dna.to_dictionary()
	var set := Set.new()
	for kind: int in NaturalTexture.NAMES.size():
		var p: PackedVector3Array = NaturalTexture.generate(0.12, kind, Vector3.DOWN, 42+kind)
		expect(Set.valid_curve(kind, p), "Valid natural texture "+NaturalTexture.NAMES[kind])
		expect(p == NaturalTexture.generate(0.12,kind,Vector3.DOWN,42+kind), "Deterministic texture")
		expect(set.replace(kind,p), "Insert guide")
		var g := Guide.new()
		expect(g.initialize(p) and absf(g.arc_length()-0.12)<0.000001, "True arc length")
		expect(p[0]==Vector3.ZERO and p[1].x==0.0 and p[1].z==0.0 and p[1].y>0.0,"Pinned outward root")
		expect(Frames.transport(p,Vector3.RIGHT).size()==p.size(),"Stable frames")
		if kind>0:
			expect(p != set.points(kind-1), "Distinct texture")
	expect(NaturalTexture.generate(0.4,9,Vector3.DOWN,42).is_empty(),"Reject under-resolved tight coils")
	dna.groom.curves = set
	var wire: Dictionary = dna.to_dictionary()
	var decoded: RefCounted = DNA.from_dictionary(JSON.parse_string(JSON.stringify(wire,"",true,true)))
	expect(decoded!=null and decoded.to_dictionary()==wire,"Full V8 identity exact roundtrip")
	expect(DNA.from_dictionary(legacy).to_dictionary()==legacy,"Preserve V7 nested format")
	var original: Dictionary = set.to_dictionary()
	for invalid: int in 6:
		var malformed: Dictionary = original.duplicate(true)
		match invalid:
			0: malformed.root_table_sha256="wrong"
			1: malformed.guides[0].root=-1
			2: malformed.guides[1].root=malformed.guides[0].root
			3: malformed.guides[0].points[0][0]=0.1
			4: malformed.guides[0].points[2][1]=NAN
			5: malformed.guides[0].points[1][1]=-0.1
		expect(not set.read_dictionary(malformed) and set.to_dictionary()==original,"Invalid document atomic rejection")
	var edit := Edit.new()
	edit.bind(set)
	var start: PackedVector3Array = set.points(0)
	var combed: PackedVector3Array = Edit.comb(start,Vector3.LEFT,0.8)
	expect(combed != start and combed[0]==start[0] and combed[1]==start[1],"Comb preserves pinned points")
	for i: int in range(1,start.size()):
		expect(absf(combed[i].distance_to(combed[i-1])-start[i].distance_to(start[i-1]))<0.000001,"Comb preserves each segment")
	expect(edit.begin() and edit.update({0:combed}),"Transactional comb")
	expect(not edit.update({0:start,1:PackedVector3Array()}) and set.points(0)==combed,"Reject whole invalid batch")
	expect(edit.commit() and edit.undo() and set.points(0)==start,"Undo exact")
	expect(edit.redo() and set.points(0)==combed,"Redo exact")
	expect(edit.begin() and edit.update({0:start}) and edit.cancel() and set.points(0)==combed,"Cancel exact")
	for target: float in [0.001,0.004,0.055,0.12,0.24,0.40,1.0]:
		var resized: PackedVector3Array = Edit.resize_length(combed,target)
		var guide:=Guide.new()
		expect(guide.initialize(resized) and absf(guide.arc_length()-target)<0.000002,"Cut/grow exact %.3f"%target)
	var text: String = set.encode()
	var copy := Set.new()
	expect(copy.decode(text) and copy.to_dictionary()==set.to_dictionary(),"Standalone saved groom roundtrip")
	print("Human groom document: %d passed, %d failed, %d bytes"%[checks-failures,failures,text.to_utf8_buffer().size()])
	quit(0 if failures==0 else 1)
