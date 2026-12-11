extends SceneTree

const Direction = preload("res://systems/character/groom/editing/guide_direction_tools.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const LENGTH_TOLERANCE: float = 0.000002
var checks: int = 0
var failures: int = 0
var max_length_error: float = 0.0
var max_edge_turn: float = 0.0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _edge(points: PackedVector3Array, index: int) -> Vector3:
	return points[index]-points[index-1]

func _lateral(edge: Vector3) -> Vector3:
	return Vector3(edge.x,0.0,edge.z).normalized()

func _verify(source: PackedVector3Array, result: PackedVector3Array, label: String) -> bool:
	if not expect(Set.valid_curve(0,result) and result.size()==source.size(),label+" valid geometry"):
		return false
	expect(result[0]==source[0] and result[1]==source[1],label+" exact pins")
	for index: int in range(1,source.size()):
		var before: Vector3 = _edge(source,index)
		var after: Vector3 = _edge(result,index)
		var length_error: float = absf(before.length()-after.length())
		var turn: float = before.angle_to(after)
		max_length_error = maxf(max_length_error,length_error)
		max_edge_turn = maxf(max_edge_turn,turn)
		expect(length_error<=LENGTH_TOLERANCE,label+" rest length")
		expect(turn<=Direction.MAX_YAW+0.0001,label+" bounded edge rotation")
		expect(result[index].y==source[index].y,label+" exact local height")
	return true

func _straight() -> void:
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*0.005])
	for index: int in 20:
		points.append(points[-1]+Vector3(0.005,0.002,0))
	var target: Vector3 = Vector3.RIGHT.rotated(Vector3.UP,PI/4.0)
	var full: PackedVector3Array = Direction.orient(points,target,1.0)
	var half: PackedVector3Array = Direction.orient(points,target,0.5)
	if not _verify(points,full,"Straight") or not _verify(points,half,"Half"):
		return
	var last: int = points.size()-1
	expect(_lateral(_edge(full,last)).dot(target)>0.99999,"Full stroke aligns distal shaft")
	expect(absf(_lateral(_edge(half,last)).angle_to(Vector3.RIGHT)-PI/8.0)<0.00001,"Half stroke gives half rotation")
	var prior: float = 0.0
	for index: int in range(2,points.size()):
		var yaw: float = _lateral(_edge(full,index)).angle_to(Vector3.RIGHT)
		expect(yaw+0.00001>=prior and yaw-prior<0.2,"Progressive yaw without discontinuity")
		prior = yaw
	expect(Direction.orient(points,target,0.0)==points,"Zero influence identity")
	expect(Direction.orient(points,Vector3(1,100,0),1.0)==points,"Ignore normal component")
	var opposite: PackedVector3Array = Direction.orient(points,Vector3.LEFT,1.0)
	expect(opposite==points,"Exact antipode has no unambiguous turn")
	var left: PackedVector3Array = Direction.orient(points,Vector3.LEFT.rotated(Vector3.UP,0.0001),1.0)
	var right: PackedVector3Array = Direction.orient(points,Vector3.LEFT.rotated(Vector3.UP,-0.0001),1.0)
	if _verify(points,left,"Near antipode left") and _verify(points,right,"Near antipode right"):
		expect(left[-1].distance_to(right[-1])<0.000002,"Antipodal branch has no spatial jump")
	var steep: PackedVector3Array = Direction.orient(points,Vector3.RIGHT.rotated(Vector3.UP,deg_to_rad(120.0)),1.0)
	if _verify(points,steep,"Steep turn"):
		expect(absf(_lateral(_edge(steep,last)).angle_to(Vector3.RIGHT)-Direction.MAX_YAW)<0.00001,"Steep stroke capped")
	expect(Direction.orient(points,Vector3.LEFT,1.0)==opposite,"Antipode deterministic")
	var vertical := PackedVector3Array([Vector3.ZERO,Vector3.UP*0.005])
	for index: int in 8:
		vertical.append(vertical[-1]+Vector3(0.00001,0.005,0))
	expect(Direction.orient(vertical,Vector3.LEFT,1.0)==vertical,"Near vertical guide explicit no-op")
	expect(Direction.orient(points,Vector3.UP,1.0).is_empty(),"Reject direction without tangent")
	expect(Direction.orient(points,Vector3(NAN,0,1),1.0).is_empty(),"Reject nonfinite direction")
	expect(Direction.orient(points,target,NAN).is_empty() and Direction.orient(points,target,-0.1).is_empty() and Direction.orient(points,target,1.1).is_empty(),"Reject invalid weight")
	var invalid: PackedVector3Array = points.duplicate()
	invalid[3] = invalid[2]
	expect(Direction.orient(invalid,target,0.0).is_empty(),"Reject degenerate source even at zero weight")
	invalid[3] = Vector3(INF,0,0)
	expect(Direction.orient(invalid,target,1.0).is_empty(),"Reject nonfinite source")

func _textures() -> void:
	for profile: int in NaturalTexture.NAMES.size():
		var source: PackedVector3Array = NaturalTexture.generate(0.12,profile,Vector3.RIGHT,73)
		var result: PackedVector3Array = Direction.orient(source,Vector3.BACK,1.0)
		if not _verify(source,result,"Texture "+str(profile)):
			continue
		expect(result==Direction.orient(source,Vector3.BACK,1.0),"Deterministic texture")
		for index: int in range(ceili(float(source.size())*0.65),source.size()):
			var original: Vector3 = _edge(source,index).normalized()
			var previous: Vector3 = _edge(source,index-1).normalized()
			var edited: Vector3 = _edge(result,index).normalized()
			var edited_previous: Vector3 = _edge(result,index-1).normalized()
			expect(absf(original.dot(previous)-edited.dot(edited_previous))<0.00003,"Distal curl angle retained")

func _canonical() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(DNA.new()),"Canonical model anatomy"):
		model.free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Canonical roots loaded"):
		model.free()
		return
	var fitted: Dictionary = canonical.evaluate(body)
	if not expect(fitted.get("frames",[]).size()==Roots.CANONICAL_COUNT,"Canonical follicle frames"):
		model.free()
		return
	var document := Set.new()
	var changed: int = 0
	var improved: int = 0
	var total: int = 0
	for id: int in range(0,Roots.CANONICAL_COUNT,8):
		var frame: Basis = fitted.frames[id]
		# Same initial profile, local gravity and seed as Groom Studio.
		var source: PackedVector3Array = NaturalTexture.generate(0.12,0,frame.inverse()*Vector3.DOWN,id+31891)
		if not expect(document.replace(id,source),"Canonical authored source"):
			continue
		total += 1
		var reference: Vector3 = _lateral(source[ceili(float(source.size()-2)*0.45)+1]-source[1])
		if reference.length_squared()<0.5:
			continue
		var target: Vector3 = reference.rotated(Vector3.UP,PI/4.0)
		var result: PackedVector3Array = Direction.orient(document.points(id),target,1.0)
		if not _verify(source,result,"Canonical "+str(id)):
			continue
		expect(document.replace(id,result),"Canonical edited guide accepted by document")
		if result!=source:
			changed += 1
			var last: int = source.size()-1
			var before: Vector3 = _lateral(_edge(source,last))
			var after: Vector3 = _lateral(_edge(result,last))
			if after.dot(target)>before.dot(target)+0.01:
				improved += 1
	expect(total==96 and changed>total/2,"Visible orientation across actual canonical guide fixture")
	expect(improved>=changed*0.9,"Distal alignment improves for at least 90 percent of changed canonical guides")
	print("Canonical direction guides: ",total," changed=",changed," improved=",improved)
	model.free()

func _run() -> void:
	_straight()
	_textures()
	_canonical()
	print("Max length error (um)=",max_length_error*1000000.0," max edge turn (deg)=",rad_to_deg(max_edge_turn))
	print("Human groom direction tools: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
