extends SceneTree

const Avatar = preload("res://systems/character/human_preview_avatar.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const GuideSet = preload("res://systems/character/groom/data/guide_set.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _run() -> void:
	var dna := DNA.new()
	var guides := GuideSet.new()
	var batch: Dictionary = {}
	for id: int in GuideSet.ROOT_COUNT:
		batch[id] = PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0.002,0.02,0),Vector3(0.005,0.03,0)])
	expect(guides.replace_batch(batch),"Canonical curve fixture")
	dna.groom.curves = guides
	var saved: Dictionary = dna.to_dictionary()
	var avatar := Avatar.new()
	root.add_child(avatar)
	expect(not avatar.initialize(dna,9),"Reject unbounded density")
	if expect(avatar.initialize(dna,4,true,false),"Initialize real foundation and curve groom"):
		_check_resident(avatar)
		expect(dna.to_dictionary()==saved and avatar.identity!=dna,"Caller DNA unchanged, owned snapshot")
	avatar.clear()
	expect(not avatar.ready_to_sample and avatar.get_child_count()==0,"Clear model and donor")
	if expect(avatar.initialize(dna,4,false,false),"Explicit CPU fiber path"):
		expect(avatar.hair_mode=="cpu_fibers_rigid" and avatar.groom_backend.fiber_node.mesh!=null,"Resident CPU geometry")
		_check_resident(avatar)
	var empty := DNA.new()
	empty.groom.curves = GuideSet.new()
	if expect(avatar.initialize(empty,4,true,true),"Empty curve document permits anatomy fallback"):
		expect(avatar.hair_mode=="anatomy" and not avatar.fallback_reason.is_empty() and avatar.groom_backend==null,"Explicit anatomy-only fallback")
		expect(avatar.select_clip(&"Walk"),"Anatomy fallback remains animatable")
	var legacy := DNA.new()
	if expect(avatar.initialize(legacy,4,false,false),"Legacy DNA path"):
		expect(avatar.hair_mode=="legacy" and avatar.skeleton.get_bone_count()==53,"Legacy backend and full rig")
		expect(avatar.select_clip(&"Walk") and avatar.advance(0.1),"Legacy animation")
	avatar.free()
	print("Human preview avatar: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _check_resident(avatar: Avatar) -> void:
	var backend = avatar.groom_backend
	var container: MeshInstance3D = backend.fiber_node
	var mesh: Mesh = container.mesh
	var ribbon: Node3D = backend._ribbon_node
	var stats: Dictionary = backend.fiber_stats.duplicate(true)
	var token: int = backend._ribbon_source_token
	var reference: Transform3D = container.transform
	var anchor: Transform3D = avatar.scalp_anchor(0)
	expect(backend.rigid_avatar_only and backend.colliders.is_empty(),"Rigid avatar skips unused collision fit")
	expect(avatar.equipment_sockets.is_valid() and avatar.equipment_sockets.names().size()==12,"Avatar exposes 12 fitted sockets")
	var offset := Transform3D(Basis(Vector3.RIGHT,0.2),Vector3(0.03,0.01,0.0))
	expect(avatar.equipment_sockets.set_offset(&"hand_r",offset),"Configure equipment socket")
	expect(avatar.hair_mode in ["gpu_ribbon_rigid","cpu_fibers_rigid"] and stats.fibers==3072 and container.visible,"Bounded prepared full source")
	expect(avatar.skeleton.get_bone_count()==53 and avatar.clips().has("Walk"),"Shared rig and donor clips")
	expect(avatar.select_clip(&"Walk"),"Retarget clip")
	var moved: bool = false
	var exact: bool = true
	for i: int in 10:
		exact = exact and avatar.sample(float(i)/10.0*avatar.retarget.duration_seconds())
		var delta: Transform3D = avatar._frame.skin_transform(&"head")*avatar._reference_head.affine_inverse()
		exact = exact and avatar.equipment_sockets.body_transform(&"hand_r").is_equal_approx(avatar._frame.pose[&"hand_r"]*offset)
		exact = exact and container.transform.is_equal_approx(delta*reference)
		exact = exact and avatar.scalp_anchor(0).is_equal_approx(delta*anchor)
		moved = moved or not container.transform.is_equal_approx(reference)
	expect(exact and moved,"Head transforms and scalp anchors follow sampled poses")
	expect(container.mesh==mesh and backend._ribbon_node==ribbon and backend._ribbon_source_token==token and backend.fiber_stats==stats,"No geometry/token/stats rebuild across poses")
	expect(avatar.rest() and container.transform.is_equal_approx(reference) and avatar.scalp_anchor(0).is_equal_approx(anchor),"Rest roundtrip")
	avatar.position = Vector3(1,2,3)
	expect(avatar.publish_pose() and avatar.scalp_anchor_world(0).origin.is_equal_approx(avatar.body.to_global(anchor.origin)),"World-space anchor follows avatar")
	expect(avatar.equipment_sockets.world_transform(&"hand_r").is_equal_approx(avatar.body.global_transform*avatar._frame.pose[&"hand_r"]*offset),"World equipment socket follows avatar")
	expect(not avatar.select_clip(&"missing_clip") and not avatar.advance(-0.1),"Invalid clip and timestep rejected")
	print("Avatar status: ",JSON.stringify(avatar.status()))
