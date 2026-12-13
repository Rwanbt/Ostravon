extends SceneTree

const Bridge = preload("res://systems/character/animation/human_live_pose_bridge.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const VISUAL: PackedScene = preload("res://player/character_visual.tscn")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var visual: CharacterVisual = VISUAL.instantiate()
	var model: Node3D = MODEL.instantiate()
	root.add_child(visual)
	root.add_child(model)
	var appearance = Appearance.new()
	var dna = DNA.new()
	dna.set_morph("height",0.35)
	if not expect(appearance.bind_model(model) and appearance.apply(dna),"Fit real human target"):
		quit(1)
		return
	var source: Skeleton3D = visual.get_skeleton()
	var target: Skeleton3D = appearance.adaptive_rig.skeleton
	var bridge = Bridge.new()
	if not expect(bridge.bind(source,target),"Bind complete human topology to actual CharacterVisual"):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var mesh: Mesh = body.mesh
	var skin: Skin = body.skin
	source.reset_bone_poses()
	expect(bridge.apply(),"Transfer donor rest (A/T alignment)")
	_verify_pose(source,target)
	var initial: Transform3D = target.get_bone_global_pose(target.find_bone("head"))
	for frame: int in 24:
		visual.present(CharacterVisual.Motion.GROUND,Vector3(0,0,-2.5),false,0.0,1.0/60.0)
		expect(bridge.apply(),"Transfer sampled blended locomotion")
		_verify_pose(source,target)
	expect(not target.get_bone_global_pose(target.find_bone("head")).is_equal_approx(initial),"Live motion changes target")
	visual.set_lean_pose(0.15,0.03)
	visual.present(CharacterVisual.Motion.GROUND,Vector3.ZERO,false,0.0,1.0/60.0)
	expect(bridge.apply(),"Transfer procedural lean pose")
	_verify_pose(source,target)
	expect(body.mesh==mesh and body.skin==skin,"Mesh and skin resources remain resident")
	var bad := Skeleton3D.new()
	bad.add_bone("pelvis")
	expect(not bridge.bind(source,bad),"Reject incomplete parent topology")
	bad.free()
	expect(bridge.apply(),"Failed bind preserves prior mapping")
	var pose: Transform3D = target.get_bone_pose(target.find_bone("pelvis"))
	var head: int = source.find_bone("Head")
	var previous_scale: Vector3 = source.get_bone_pose_scale(head)
	source.set_bone_pose_scale(head,Vector3.ZERO)
	expect(not bridge.apply(),"Reject singular donor pose")
	expect(target.get_bone_pose(target.find_bone("pelvis")).is_equal_approx(pose),"Failed apply preserves target")
	source.set_bone_pose_scale(head,previous_scale)
	expect(bridge.apply(),"Recover valid donor")
	model.free()
	visual.free()
	expect(not bridge.apply(),"Freed nodes fail closed")
	print("LIVE_POSE_BRIDGE_CPU checks=",checks," failures=",failures)
	print("%d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify_pose(source: Skeleton3D,target: Skeleton3D) -> void:
	var pelvis: int = target.find_bone("pelvis")
	for i: int in target.get_bone_count():
		var name: String = target.get_bone_name(i)
		var donor: int = source.find_bone("root" if name=="Root" else "Head" if name=="head" else name)
		var pose: Transform3D = target.get_bone_global_pose(i)
		expect(pose.is_finite() and absf(pose.basis.determinant()-1.0)<0.001,"Finite rigid target pose")
		if i!=pelvis:
			expect(target.get_bone_pose(i).origin.distance_to(target.get_bone_rest(i).origin)<0.0001,"Fitted joint offset retained")
		if target.get_bone_parent(i)>=0:
			expect(pose.basis.y.normalized().dot(source.get_bone_global_pose(donor).basis.y.normalized())>0.999,"Donor direction matches")
	var donor_pelvis: int = source.find_bone("pelvis")
	var donor_rest: Vector3 = source.get_bone_global_rest(donor_pelvis).origin
	var target_rest: Vector3 = target.get_bone_global_rest(pelvis).origin
	var expected: Vector3 = (source.get_bone_global_pose(donor_pelvis).origin-donor_rest)*target_rest.y/maxf(donor_rest.y,0.01)
	expect((target.get_bone_global_pose(pelvis).origin-target_rest).distance_to(expected)<0.0001,"Pelvis translation scaled")

func expect(condition: bool,message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
