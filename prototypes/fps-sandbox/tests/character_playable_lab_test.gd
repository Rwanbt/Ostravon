extends SceneTree

const LAB: PackedScene = preload("res://labs/character_lab/character_playable_lab.tscn")
const Profile = preload("res://systems/character/human_character_profile.gd")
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
	var profile := Profile.new()
	profile.dna.set_morph("height",0.15)
	var guides := GuideSet.new()
	var batch: Dictionary = {}
	for id: int in GuideSet.ROOT_COUNT:
		batch[id] = PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0.002,0.02,0),Vector3(0.005,0.03,0)])
	expect(guides.replace_batch(batch) and profile.import_groom(guides.to_dictionary()),"Advanced profile")
	var path: String = "user://playable-lab-test-"+str(Time.get_ticks_usec())+".json"
	expect(profile.save(path),"Save temporary profile")
	var lab = LAB.instantiate()
	lab.profile_path = path
	lab.capture_on_enter = false
	root.add_child(lab)
	current_scene = lab
	var deadline: int = Time.get_ticks_msec()+15000
	while lab.status().preparing_avatar and Time.get_ticks_msec()<deadline:
		await process_frame
	if expect(lab.status().shared_avatar,"Loaded saved shared avatar"):
		await _exercise(lab)
	expect(lab.return_to_workshop()==OK,"Return scene requested")
	await scene_changed
	await process_frame
	expect(current_scene.scene_file_path=="res://labs/character_lab/character_workshop.tscn","Return to workshop")
	expect(current_scene.profile_path==path and current_scene.profile.to_dictionary()==profile.to_dictionary(),"Saved profile restored on return")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var fallback = LAB.instantiate()
	fallback.profile_path = ""
	fallback.capture_on_enter = false
	root.add_child(fallback)
	expect(not fallback.status().shared_avatar and fallback.visual._full_mesh.layers!=0,"Missing profile preserves mannequin")
	fallback.free()
	print("Character playable lab: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _exercise(lab: Node) -> void:
	var avatar = lab.avatar
	var source: Skeleton3D = lab.visual.get_skeleton()
	var target: Skeleton3D = avatar.skeleton
	expect(avatar.get_parent()==lab.model_facing and avatar.transform==Transform3D.IDENTITY,"Shares model facing and roll pivot")
	var forward_source: Vector3 = _foot_forward(source)
	var forward_target: Vector3 = _foot_forward(target)
	print("Rest foot forward source=",forward_source," target=",forward_target," dot=",forward_source.dot(forward_target))
	expect(forward_source.dot(forward_target)>0.7,"Rest forward axes agree")
	expect(lab.visual._full_mesh.visible and lab.visual._full_mesh.layers==0 and lab.visual._full_mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and avatar.visible,"Suppress drawing and shadow without freezing animation")
	var backend = avatar.groom_backend
	var stats: Dictionary = backend.fiber_stats.duplicate(true)
	var token: int = backend._ribbon_source_token
	var mesh: Mesh = backend.fiber_node.mesh
	var ribbon: Node3D = backend._ribbon_node
	var start: Vector3 = lab.player.global_position
	var head_index: int = target.find_bone("head")
	var before: Transform3D = target.get_bone_global_pose(head_index)
	var updated: int = lab.status().pose_updates
	# GUI probes may run beside other labs and lose window focus. Test the
	# real input path headless, and the same controller with explicit intents
	# in the rendered probe without acquiring or stealing mouse focus.
	if DisplayServer.get_name()=="headless":
		lab.local_input.activate()
		lab.presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
		Input.action_press(&"move_forward")
		for tick: int in 60:
			await physics_frame
		Input.action_release(&"move_forward")
		lab.local_input.set_capture(false)
	else:
		root.size = Vector2i(1280,720)
		lab.local_input.set_physics_process(false)
		for tick: int in 60:
			lab.player.set_move_intent(Vector2(0,-1),false,false)
			await physics_frame
		lab.player.set_move_intent(Vector2.ZERO,false,false)
		var directory: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
		if not directory.is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			expect(img!=null and not img.is_empty() and img.save_png(directory.path_join("playable-tpv.png"))==OK,"Actual playable scene capture")
	print("Movement distance: ",lab.player.global_position.distance_to(start)," m, transferred poses: ",lab.status().pose_updates-updated)
	expect(lab.player.global_position.distance_to(start)>0.5,"Existing FPS controller moves")
	expect(lab.status().pose_updates>updated+20 and not target.get_bone_global_pose(head_index).is_equal_approx(before),"Live pose samples follow movement")
	expect(backend._ribbon_source_token==token and backend.fiber_node.mesh==mesh and backend._ribbon_node==ribbon and backend.fiber_stats==stats,"No hair rebuild during movement")
	lab.presentation.set_camera_view(FpsPresentation.CameraView.TRUE_FIRST_PERSON)
	await physics_frame
	await process_frame
	expect(not avatar.visible and lab.visual._full_mesh.layers!=0,"FPV restores mannequin draw masks")
	lab.presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await physics_frame
	await process_frame
	expect(avatar.visible and lab.visual._full_mesh.layers==0,"TPV restores avatar")
	expect(avatar.equipment_sockets.is_valid() and avatar.equipment_sockets.world_transform(&"hand_r").is_equal_approx(avatar.body.global_transform*avatar._frame.pose[&"hand_r"]),"Live equipment socket from final pose")
	lab._fpv_toggle.button_pressed = true
	if not expect(lab._fpv!=null and lab._fpv.node()!=null,"Explicit FPV geometry prepared"):
		return
	var legs: MeshInstance3D = lab._fpv.node()
	var derived: Mesh = legs.mesh
	lab.presentation.set_camera_view(FpsPresentation.CameraView.TRUE_FIRST_PERSON)
	lab.player.apply_look(0.0,-0.95)
	for i: int in 15:
		await physics_frame
		await process_frame
	print("FPV status: ",JSON.stringify(lab.status()))
	expect(lab.status().fpv_active and legs.is_visible_in_tree() and not avatar.body.visible,"Actual FPV camera shows only personalized legs")
	expect(lab.visual._lower_mesh.visible and lab.visual._lower_mesh.layers==0,"Donor keeps sampling but not drawing")
	var previous_poses: int = lab.status().pose_updates
	for i: int in 10:
		await physics_frame
	expect(lab.status().pose_updates>previous_poses and legs.mesh==derived and backend._ribbon_source_token==token,"FPV live pose without hair or geometry rebuild")
	var directory: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not directory.is_empty() and DisplayServer.get_name()!="headless":
		await process_frame
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(directory.path_join("playable-fpv.png"))==OK,"Actual personalized FPV capture")
	# Explicit torso candidate, unarmed upright only. Guard may reject
	# a real camera pose; the donor must then remain visible.
	var weapon: GunplayWeapon = lab.player.get_node_or_null("GunplayWeapon") as GunplayWeapon
	if is_instance_valid(weapon):
		weapon.set_equipped(false)
	lab._torso_toggle.button_pressed = true
	expect(lab._fpv!=null and lab._fpv.status().torso and lab._fpv.status().retained_triangles>6459,"Torso partition prepared")
	for i: int in 10:
		await physics_frame
		await process_frame
	var torso_active: bool = lab.status().fpv_active
	expect((torso_active and lab._fpv.node().is_visible_in_tree() and not avatar.body.visible) or (not torso_active and not avatar.visible and lab.visual._lower_mesh.layers!=0),"Torso camera guard and fallback agree")
	print("Torso actual camera: ",JSON.stringify(lab.status().fpv))
	if torso_active and not directory.is_empty() and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(directory.path_join("playable-fpv-torso.png"))==OK,"Actual torso capture")
	lab._arms_toggle.button_pressed = true
	expect(lab._fpv!=null and lab._fpv.status().arms and lab._fpv.status().retained_triangles>8246,"Body with arms candidate prepared")
	for i: int in 15:
		await physics_frame
		await process_frame
	var arms_active: bool = lab.status().fpv_active
	expect((arms_active and lab._fpv.node().is_visible_in_tree() and not avatar.body.visible) or (not arms_active and not avatar.visible and lab.visual._lower_mesh.layers!=0),"Arms camera guard and fallback agree")
	print("Arms actual camera: ",JSON.stringify(lab.status().fpv))
	if arms_active and not directory.is_empty() and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(directory.path_join("playable-fpv-arms.png"))==OK,"Actual unarmed arms capture")
	if is_instance_valid(weapon):
		weapon.set_equipped(true)
		await physics_frame
		await process_frame
		expect(not lab.status().fpv_active and not avatar.visible,"Equipped weapon forces personalized upper-body fallback")
	lab._torso_toggle.button_pressed = false
	legs = lab._fpv.node()
	lab.presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await physics_frame
	await process_frame
	expect(not legs.visible and avatar.body.visible and avatar.visible and not lab.status().fpv_active,"TPV restores full body and hides partition")
	lab.presentation.set_camera_view(FpsPresentation.CameraView.TRUE_FIRST_PERSON)
	await physics_frame
	await process_frame
	lab._fpv_toggle.button_pressed = false
	expect(not is_instance_valid(legs) and not avatar.visible and lab.visual._lower_mesh.layers!=0,"Disable restores standard FPV and releases derived mesh")
	lab.player.apply_look(0.0,0.95)
	lab.presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await physics_frame
	await process_frame
	expect(avatar.visible and avatar.body.visible,"Full body restored after disable")

func _foot_forward(skeleton: Skeleton3D) -> Vector3:
	var foot: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone("foot_l")).origin
	var ball: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone("ball_l")).origin
	var direction: Vector3 = skeleton.global_basis*(ball-foot)
	direction.y = 0.0
	return direction.normalized()
