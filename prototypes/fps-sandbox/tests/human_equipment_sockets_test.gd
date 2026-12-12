extends SceneTree

const Sockets = preload("res://systems/character/animation/human_equipment_sockets.gd")
const Frame = preload("res://systems/character/human_pose_frame.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Retarget = preload("res://systems/character/animation/human_retarget.gd")
const Bridge = preload("res://systems/character/animation/human_live_pose_bridge.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const VISUAL: PackedScene = preload("res://player/character_visual.tscn")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP,0.6),Vector3(3,0.2,-2))
	var appearance = Appearance.new()
	var dna = DNA.new()
	dna.set_morph("height",0.6)
	dna.set_morph("weight",0.4)
	if not expect(appearance.bind_model(model) and appearance.apply(dna),"Fit actual foundation"):
		quit(1)
		return
	var sockets = Sockets.new()
	var other = Sockets.new()
	var frame: Frame = appearance.pose_frame()
	expect(not sockets.is_valid() and sockets.world_transform(&"head")==null,"No output before update")
	if not expect(sockets.update(frame) and other.update(frame),"All default sockets on actual fitted rest"):
		quit(1)
		return
	_verify(sockets,frame)
	var authored := Transform3D(Basis(Vector3.RIGHT,0.35),Vector3(0.03,0.04,-0.02))
	expect(sockets.set_offset(&"hand_r",authored) and not sockets.is_valid() and sockets.body_transform(&"hand_l")==null,"Offset edit invalidates all published values")
	expect(sockets.update(frame),"Update authored socket")
	_verify(sockets,frame)
	expect(other.offset(&"hand_r")==Transform3D.IDENTITY and other.body_transform(&"hand_r")==frame.pose[&"hand_r"],"Independent instance configuration")
	expect(sockets.body_transform(&"hand_r")!=other.body_transform(&"hand_r"),"Different authored transforms")
	var retarget = Retarget.new()
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	expect(retarget.bind(root,skeleton) and retarget.select_clip(&"Walk"),"Bind actual retarget clip")
	for phase: float in [0.0,0.25,0.5,0.75]:
		expect(retarget.sample(retarget.duration_seconds()*phase),"Sample retarget")
		frame = appearance.pose_frame()
		expect(sockets.update(frame),"Update retargeted frame")
		_verify(sockets,frame)
	var visual: CharacterVisual = VISUAL.instantiate()
	root.add_child(visual)
	var bridge = Bridge.new()
	expect(bridge.bind(visual.get_skeleton(),skeleton),"Bind live donor")
	visual.set_lean_pose(0.15,0.03)
	for index: int in 8:
		visual.present(CharacterVisual.Motion.GROUND,Vector3(0,0,-2.5),false,0.0,1.0/60.0)
		expect(bridge.apply(),"Transfer live blended pose")
		frame = appearance.pose_frame(1.0/60.0)
		expect(sockets.update(frame),"Update live frame")
		_verify(sockets,frame)
	_verify_rejection(sockets,frame,authored)
	visual.free()
	retarget.get("_donor").free()
	model.free()
	print("EQUIPMENT_SOCKETS_CPU checks=",checks," failures=",failures)
	print("Human equipment sockets: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify(sockets,frame: Frame) -> void:
	for name: StringName in sockets.names():
		var bone: StringName = sockets.bone(name)
		var expected: Transform3D = frame.pose[bone]*sockets.offset(name)
		var body: Variant = sockets.body_transform(name)
		var world: Variant = sockets.world_transform(name)
		expect(sockets.has_socket(name) and body is Transform3D and body.is_equal_approx(expected),"Final bone-local socket "+str(name))
		expect(world is Transform3D and world.is_equal_approx(frame.body_world_transform*expected),"World socket "+str(name))

func _verify_rejection(sockets,frame: Frame,authored: Transform3D) -> void:
	var prior: Transform3D = sockets.body_transform(&"hand_r")
	expect(not sockets.set_offset(&"missing",Transform3D.IDENTITY),"Reject unknown socket")
	expect(not sockets.set_offset(&"hand_r",Transform3D(Basis.from_scale(Vector3(2,1,1)),Vector3.ZERO)),"Reject scaled offset")
	expect(not sockets.set_offset(&"hand_r",Transform3D(Basis.from_scale(Vector3(-1,1,1)),Vector3.ZERO)),"Reject reflected offset")
	expect(not sockets.set_offset(&"hand_r",Transform3D(Basis.IDENTITY,Vector3(2,0,0))),"Reject excessive offset")
	expect(not sockets.set_offset(&"hand_r",Transform3D(Basis.IDENTITY,Vector3(NAN,0,0))),"Reject nonfinite offset")
	expect(sockets.offset(&"hand_r")==authored and sockets.body_transform(&"hand_r")==prior,"Invalid offset edits preserve prior output")
	expect(sockets.body_transform(&"missing")==null and sockets.world_transform(&"missing")==null,"Unknown socket returns null")
	var bad := Frame.new()
	bad.pose.assign(frame.pose)
	bad.body_world_transform = frame.body_world_transform
	bad.pose.erase(&"head")
	expect(not sockets.update(bad) and not sockets.is_valid() and sockets.body_transform(&"hand_r")==null,"Missing joint invalidates entire snapshot")
	expect(sockets.update(frame),"Recover after missing joint")
	bad.pose.assign(frame.pose)
	bad.pose[&"head"] = Transform3D(Basis.IDENTITY,Vector3(NAN,0,0))
	expect(not sockets.update(bad) and sockets.world_transform(&"pelvis")==null,"Nonfinite joint invalidates entire snapshot")
	bad.pose.assign(frame.pose)
	bad.body_world_transform = Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO)
	expect(not sockets.update(bad),"Reject singular world transform")
	expect(sockets.update(frame),"Recover after invalid world")
	var saved: Transform3D = sockets.body_transform(&"head")
	bad.pose.assign(frame.pose)
	bad.body_world_transform = frame.body_world_transform
	expect(sockets.update(bad),"Copy valid snapshot")
	bad.pose.clear()
	expect(sockets.body_transform(&"head")==saved,"No frame reference retained")
	expect(not sockets.update(null) and sockets.body_transform(&"head")==null,"Null frame invalidates")
	sockets.reset_offsets()
	expect(sockets.offset(&"hand_r")==Transform3D.IDENTITY and sockets.update(frame),"Reset offsets")
	sockets.clear()
	expect(not sockets.is_valid() and sockets.world_transform(&"head")==null,"Clear invalidates output")

func expect(condition: bool,message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
