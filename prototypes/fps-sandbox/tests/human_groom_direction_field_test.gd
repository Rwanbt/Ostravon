extends SceneTree
const Field = preload("res://systems/character/groom/editing/guide_direction_field.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
var checks: int = 0
var failures: int = 0
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var p := PackedVector3Array([Vector3.ZERO,Vector3(0,0,0.0001),Vector3(0,0,-0.0001),Vector3(0,0,0.010),Vector3(0,0,-0.010),Vector3(0,0,0.100),Vector3(0,0.001,0.005)])
	var n := PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP,Vector3.DOWN])
	var part: Dictionary = Field.directions(p,n,Vector3.ZERO,Vector3.RIGHT,0.050,1,1.0)
	expect(not part.has(0) and not part.has(5) and not part.has(6),"Center, outside and opposite excluded")
	expect(part.has(1) and part.has(2) and part.has(3) and part.has(4),"Both sides represented")
	if part.has(3) and part.has(4):
		expect(part[3].direction.dot(Vector3.BACK)>0.99 and part[4].direction.dot(Vector3.FORWARD)>0.99,"Part points away")
		expect(part[1].weight<0.01 and part[2].weight<0.01,"Soft transition")
	var narrow: Dictionary = Field.directions(p,n,Vector3.ZERO,Vector3.RIGHT,0.050,1,1.0,true,0.001)
	expect(narrow[1].weight>part[1].weight,"Width controls transition")
	var cw: Dictionary = Field.directions(p,n,Vector3.ZERO,Vector3.RIGHT,0.050,2,1.0,true)
	var ccw: Dictionary = Field.directions(p,n,Vector3.ZERO,Vector3.RIGHT,0.050,2,1.0,false)
	expect(not cw.has(0) and cw[3].direction.x*ccw[3].direction.x<0.0,"Whorl handedness and singularity")
	expect(cw[1].weight<0.01,"Whorl center attenuation")
	var direct: Dictionary = Field.directions(p,n,Vector3.ZERO,Vector3.RIGHT,0.050,0,0.5)
	expect(direct[0].direction==Vector3.RIGHT and is_equal_approx(direct[0].weight,0.5),"Direct center")
	expect(Field.directions(p,n,Vector3.ZERO,Vector3.UP,0.050,0,1.0).is_empty(),"Reject degenerate axis")
	expect(Field.directions(p,n,Vector3.ZERO,Vector3.RIGHT,NAN,0,1.0).is_empty(),"Reject NaN")
	expect(Field.directions(p,n,Vector3.ZERO,Vector3.RIGHT,0.05,0,0.0).is_empty(),"Zero strength")
	_extremes()
	_anatomical()
	print("Human groom direction field: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _extremes() -> void:
	var normal := Vector3(1,1,1).normalized()
	var p := PackedVector3Array([Vector3.ZERO,Vector3(0,0,0.01)])
	var n := PackedVector3Array([normal,normal])
	for mode: int in 3:
		expect(Field.directions(p,n,Vector3.ZERO,Vector3(3e38,3e38,3e38),0.05,mode,1.0).is_empty(),"Reject overflowing projection")
		expect(Field.directions(p,n,Vector3.ZERO,Vector3(1e38,0,0),0.05,mode,1.0).is_empty(),"Reject overflowing tangent norm")
		expect(Field.directions(p,n,Vector3.ZERO,Vector3(NAN,0,0),0.05,mode,1.0).is_empty(),"Reject nonfinite axis")
	var flat := PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP])
	var boundary := PackedVector3Array([Vector3.ZERO,Vector3(0.048,0,0),Vector3(0.049,0,0),Vector3(0.05,0,0)])
	var field := Field.directions(boundary,flat,Vector3.ZERO,Vector3.RIGHT,0.05,0,1.0)
	expect(field.has(1) and field.has(2) and not field.has(3),"Compact support boundary")
	if field.has(1) and field.has(2):
		expect(field[1].weight>field[2].weight and field[2].weight<0.002,"Smooth decay at support edge")


func _anatomical() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	if not appearance.bind_model(model) or not appearance.apply_anatomy(DNA.new()):
		expect(false,"Canonical model")
		model.free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not canonical.load_canonical(body.mesh):
		expect(false,"Canonical roots")
		model.free()
		return
	var fitted: Dictionary = canonical.evaluate(body)
	var p: PackedVector3Array = fitted.positions
	var n: PackedVector3Array = fitted.normals
	expect(p.size()==768 and n.size()==768,"Real anatomical fixture")
	var total: int = 0
	var max_tangent_error: float = 0.0
	for center_id: int in [0,100,200,300,400,500,600,700]:
		for mode: int in 3:
			var field: Dictionary = Field.directions(p,n,p[center_id],fitted.frames[center_id].x,0.055,mode,0.8)
			expect(field.size()>10 and field.size()<768,"Nontrivial bounded anatomical support")
			for id: int in field:
				var entry: Dictionary = field[id]
				total += 1
				max_tangent_error = maxf(max_tangent_error,absf(entry.direction.dot(n[id])))
				expect(entry.direction.is_finite() and entry.direction.is_normalized(),"Anatomical direction finite/unit")
				expect(absf(entry.direction.dot(n[id]))<0.00001,"Anatomical tangency")
				expect(entry.weight>0.0 and entry.weight<=0.8 and p[id].distance_to(p[center_id])<0.055 and n[id].dot(n[center_id])>0.2,"Bounded support, no opposite surface")
	print("DIRECTION FIELD canonical roots=",p.size()," entries=",total," max tangent dot=",max_tangent_error)
	model.free()
