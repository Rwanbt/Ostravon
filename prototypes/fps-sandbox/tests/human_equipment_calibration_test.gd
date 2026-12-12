extends SceneTree

const Calibration = preload("res://systems/character/animation/human_equipment_calibration.gd")
const Sockets = preload("res://systems/character/animation/human_equipment_sockets.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Bridge = preload("res://systems/character/animation/human_live_pose_bridge.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const VISUAL: PackedScene = preload("res://player/character_visual.tscn")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	var visual: CharacterVisual = VISUAL.instantiate()
	root.add_child(model)
	root.add_child(visual)
	model.transform = Transform3D(Basis(Vector3.UP,0.6),Vector3(3,0.2,-2))
	var appearance = Appearance.new()
	var dna = DNA.new()
	dna.set_morph("height",0.6)
	dna.set_morph("weight",0.4)
	if not expect(appearance.bind_model(model) and appearance.apply(dna),"Actual fitted human"):
		quit(1)
		return
	var sockets = Sockets.new()
	var bridge = Bridge.new()
	expect(bridge.bind(visual.get_skeleton(),appearance.adaptive_rig.skeleton),"Actual live donor")
	# Generic virtual prop with independently authored nested marker transforms.
	var prop := Node3D.new()
	root.add_child(prop)
	prop.transform = Transform3D(Basis(Vector3.UP,0.3),Vector3(2,1,-1))
	var group := Node3D.new()
	prop.add_child(group)
	group.transform = Transform3D(Basis(Vector3.FORWARD,0.2),Vector3(0.01,0.02,0.03))
	var primary := Marker3D.new()
	var secondary := Marker3D.new()
	group.add_child(primary)
	group.add_child(secondary)
	primary.transform = Transform3D(Basis(Vector3.RIGHT,0.4),Vector3(0.02,0.03,0.01))
	secondary.transform = Transform3D(Basis(Vector3.UP,-0.2),Vector3(-0.02,0.15,0.01))
	var a: Variant = Calibration.anchor_from_marker(prop,primary)
	var b: Variant = Calibration.anchor_from_marker(prop,secondary)
	if not expect(a is Transform3D and b is Transform3D,"Extract nested authored anchors"):
		quit(1)
		return
	expect(a.is_equal_approx(group.transform*primary.transform),"Nested marker transform exact")
	var frame = appearance.pose_frame()
	expect(sockets.update(frame),"Rest sockets")
	# Known reference placement: round-trip the measured offset, not a guessed
	# anatomical grip. The synthetic prop is placed by the test only.
	var bone: Transform3D = frame.pose[&"hand_r"]
	var reference: Transform3D = bone*Transform3D(Basis(Vector3.UP,0.2),Vector3(0.02,0.03,0.01))*a.affine_inverse()
	var offset: Variant = Calibration.derive_socket_offset(bone,reference,a)
	expect(offset is Transform3D and sockets.set_offset(&"hand_r",offset),"Calibrate measured bone-local offset")
	expect(sockets.update(frame),"Publish calibrated socket")
	var recovered: Dictionary = Calibration.fit(sockets.body_transform(&"hand_r"),a)
	expect(not recovered.is_empty() and recovered.asset_transform.is_equal_approx(reference),"Recover known placement")
	for i: int in 8:
		visual.present(CharacterVisual.Motion.GROUND,Vector3(0,0,-2.5),false,0.0,1.0/60.0)
		expect(bridge.apply(),"Live pose")
		frame = appearance.pose_frame()
		expect(sockets.update(frame),"Final socket frame")
		var pose_before: Transform3D = frame.pose[&"hand_r"]
		var body: Dictionary = Calibration.fit(sockets.body_transform(&"hand_r"),a,b,sockets.body_transform(&"hand_l"))
		var world: Dictionary = Calibration.fit(sockets.world_transform(&"hand_r"),a,b,sockets.world_transform(&"hand_l"))
		if expect(not body.is_empty() and not world.is_empty(),"Fit in both coordinate spaces"):
			expect(body.primary_position_error_m<0.00001 and body.primary_angle_error_rad<0.00001,"Exact primary fit")
			expect(body.secondary_target.is_equal_approx(body.asset_transform*b),"Secondary target follows rigid prop")
			expect(world.asset_transform.is_equal_approx(frame.body_world_transform*body.asset_transform),"World/body parity")
			expect(is_equal_approx(world.secondary_position_error_m,body.secondary_position_error_m),"Residual frame invariant")
			var matching: Dictionary = Calibration.fit(sockets.body_transform(&"hand_r"),a,b,body.secondary_target)
			expect(matching.secondary_matches,"Matching secondary accepted")
			expect(not body.secondary_matches,"Incompatible secondary reported, no compromise to primary")
		expect(appearance.pose_frame().pose[&"hand_r"].is_equal_approx(pose_before),"No IK or skeleton mutation")
	_verify_invalid(prop,primary,a,b)
	prop.free()
	visual.free()
	model.free()
	print("EQUIPMENT_CALIBRATION_CPU checks=",checks," failures=",failures)
	print("Equipment calibration: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify_invalid(prop: Node3D,primary: Marker3D,a: Transform3D,b: Transform3D) -> void:
	for bad: Variant in [null,Transform3D(Basis.from_scale(Vector3(2,1,1)),Vector3.ZERO),Transform3D(Basis.from_scale(Vector3(-1,1,1)),Vector3.ZERO),Transform3D(Basis.IDENTITY,Vector3(NAN,0,0)),Transform3D(Basis(Vector3.RIGHT,Vector3(0.1,1,0),Vector3.BACK),Vector3.ZERO)]:
		expect(Calibration.fit(bad,a).is_empty() and Calibration.fit(a,bad).is_empty(),"Reject invalid primary transform")
		expect(Calibration.derive_socket_offset(bad,a,b)==null,"Reject invalid calibration input")
	expect(Calibration.fit(a,b,null,a).is_empty(),"Reject secondary socket without anchor")
	expect(Calibration.fit(a,b,a,"bad").is_empty(),"Reject wrong secondary type")
	var target: Dictionary = Calibration.fit(a,b,a)
	expect(not target.is_empty() and target.has_secondary and not target.secondary_compared and not target.has("secondary_matches"),"Optional secondary target without comparison")
	prop.scale = Vector3(2,1,1)
	expect(Calibration.anchor_from_marker(prop,primary)==null,"Reject scaled asset marker space")

func expect(condition: bool,message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
