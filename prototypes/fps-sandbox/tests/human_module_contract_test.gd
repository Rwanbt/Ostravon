extends SceneTree

const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const GroomBackend = preload("res://systems/character/groom/groom_backend.gd")
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const LEGACY_LAB: PackedScene = preload("res://labs/character_lab/character_lab.tscn")
const PreviewStage = preload("res://labs/shared/human_preview_stage.gd")

class RecordingGroom extends GroomBackend:
	var applies: int = 0
	var frames: Array[PoseFrame] = []
	func bind(body: MeshInstance3D, surface: ShaderMaterial) -> bool:
		return body != null and surface != null
	func apply(document: GroomDocument, morphs: Dictionary) -> bool:
		applies+=1
		return document!=null and morphs.has("height")
	func publish_pose(frame: PoseFrame) -> void:
		frames.append(frame)

var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	_run.call_deferred()
func expect(condition: bool, message: String) -> void:
	checks+=1
	if not condition:
		failures+=1
		printerr("FAIL: ",message)

func _run() -> void:
	var identity: RefCounted = DNA.new()
	identity.hair.set_value("hair_density",0.42)
	identity.hair.add_stroke([17,0.03,0.01,0,0,0])
	var old: Dictionary = identity.to_dictionary()
	old["schema_version"]=7
	old["hair"]=identity.hair.to_dictionary()
	var migrated: RefCounted=DNA.from_dictionary(JSON.parse_string(JSON.stringify(old)))
	expect(migrated!=null and migrated.to_dictionary()==identity.to_dictionary(),"V7 data and strokes migrate losslessly into nested V8")
	var malformed: Dictionary=identity.to_dictionary()
	malformed["hair"]["format"]="unknown"
	expect(DNA.from_dictionary(malformed)==null,"Unknown groom format rejected")
	malformed=identity.to_dictionary()
	malformed["hair"]["schema_version"]=99
	expect(DNA.from_dictionary(malformed)==null,"Unknown groom schema rejected")
	var first: Node3D=MODEL.instantiate()
	var second: Node3D=MODEL.instantiate()
	root.add_child(first)
	root.add_child(second)
	first.position=Vector3(2,0,-1)
	first.rotation.y=0.63
	var backend:=RecordingGroom.new()
	var with_groom: RefCounted=Appearance.new(backend)
	var anatomy_only: RefCounted=Appearance.new()
	expect(with_groom.bind_model(first) and anatomy_only.bind_model(second),"Both compositions bind")
	expect(with_groom.apply(identity) and anatomy_only.apply(identity),"Same DNA works with or without backend")
	expect(backend.applies==1 and backend.frames.size()==1,"Backend invoked once")
	expect(anatomy_only.groom_backend()==null and second.find_child("Procedural_hair",true,false)==null,"No concrete hair nodes in animation composition")
	var original: PoseFrame=backend.frames[0]
	expect(original.rest.size()==53 and original.pose.size()==53,"Named pose and rest transforms")
	expect(original.body_world_transform.is_equal_approx(with_groom.body_mesh().global_transform),"World transform available for inertia")
	expect(original.skin_transform(&"head").is_equal_approx(Transform3D.IDENTITY),"Rest attachment identity")
	var skeleton: Skeleton3D=with_groom.adaptive_rig.skeleton
	var head: int=skeleton.find_bone("head")
	skeleton.set_bone_pose_rotation(head,skeleton.get_bone_pose_rotation(head)*Quaternion(Vector3.UP,0.3))
	skeleton.force_update_all_bone_transforms()
	with_groom.publish_pose(1.0/60.0)
	var next: PoseFrame=backend.frames.back()
	expect(is_equal_approx(next.delta_seconds,1.0/60.0),"Simulation delta forwarded")
	expect(not next.skin_transform(&"head").is_equal_approx(Transform3D.IDENTITY),"Animated head transform forwarded")
	expect(original.skin_transform(&"head").is_equal_approx(Transform3D.IDENTITY),"Prior frame is not overwritten")
	expect(backend.applies==1,"Pose updates do not rebuild groom")
	expect(anatomy_only.pose_frame().skin_transform(&"head").is_equal_approx(Transform3D.IDENTITY),"Second instance unaffected")
	identity.set_morph("height",0.3)
	expect(with_groom.apply_anatomy(identity) and backend.applies==1,"Anatomy can be refitted separately")
	first.queue_free()
	second.queue_free()
	# Reusable orbit is independent of model and identity.
	var column:=VBoxContainer.new()
	root.add_child(column)
	column.size=Vector2(800,600)
	var preview:=PreviewStage.new()
	preview.build(column)
	await process_frame
	var before: Transform3D=preview.pivot.transform
	var motion:=InputEventMouseMotion.new()
	motion.button_mask=MOUSE_BUTTON_MASK_RIGHT
	motion.relative=Vector2(100,300)
	expect(preview.handle_input(motion),"Right drag captured")
	expect(preview.pitch>1.0 and preview.yaw!=0.0,"Free vertical and horizontal orbit")
	preview.view("Top")
	expect(preview.camera.position.y>preview.target.y+preview.distance*0.99,"Top view")
	var wheel:=InputEventMouseButton.new()
	wheel.button_index=MOUSE_BUTTON_WHEEL_UP
	wheel.pressed=true
	var previous_distance: float=preview.distance
	expect(preview.handle_input(wheel) and preview.distance<previous_distance,"Wheel zoom")
	motion.button_mask=MOUSE_BUTTON_MASK_MIDDLE
	motion.relative=Vector2(15,20)
	var previous_target: Vector3=preview.target
	expect(preview.handle_input(motion) and preview.target!=previous_target,"Pan camera")
	expect(preview.pivot.transform==before,"Camera never rotates or moves the model")
	column.queue_free()
	# Preserve actual legacy attachment and preview behavior as integration coverage.
	var lab: Control=LEGACY_LAB.instantiate()
	root.add_child(lab)
	await process_frame
	lab.call("_select_group",13)
	lab.call("_change_style_value",0.25,"hair_density")
	lab.call("_refresh_hair")
	lab.call("_select_clip",2)
	lab.call("_scrub_clip",0.4)
	var appearance: RefCounted=lab.get("_appearance")
	var hair: RefCounted=appearance.groom_backend()
	var nodes: Array=hair.get("_nodes")
	expect(nodes[0].mesh!=null and nodes[0].transform.is_equal_approx(appearance.pose_frame().skin_transform(&"head")),"Legacy geometry follows contract")
	var retarget: RefCounted=lab.get("_retarget")
	(lab.get("_sliders")["height"] as HSlider).value=0.3
	lab.call("_refresh_hair")
	expect(is_equal_approx(retarget.time_seconds(),retarget.duration_seconds()*0.4),"Legacy lab preserves phase on refit")
	lab.call("_select_clip",0)
	expect(nodes[0].transform.is_equal_approx(Transform3D.IDENTITY),"Legacy hair returns to bind space")
	lab.queue_free()
	await process_frame
	print("Human module contract: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
