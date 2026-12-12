extends SceneTree
const Preview = preload("res://labs/character_lab/character_avatar_preview.tscn")
const Profile = preload("res://systems/character/human_character_profile.gd")
const Calibration = preload("res://systems/character/animation/human_equipment_calibration.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = Vector2i(1280,720)
	var p := Profile.new()
	p.dna.set_morph("height",0.15)
	p.dna.set_morph("shoulders",0.2)
	var view = Preview.instantiate()
	view.profile = p
	root.add_child(view)
	if not expect(is_instance_valid(view.avatar) and view.avatar.ready_to_sample,"Actual fitted avatar"):
		_finish(view)
		return
	var a = view.avatar
	var index: int = -1
	for i: int in view.clip_menu.item_count:
		if view.clip_menu.get_item_text(i)=="Pistol_Aim_Neutral":
			index = i
			break
	if not expect(index>0,"Existing authored clip"):
		_finish(view)
		return
	view.select_clip(index)
	var accepted: int = 0
	var refused: int = 0
	var max_contact: float = 0.0
	for gear: int in range(1,4):
		view._select_equipment(gear)
		var gear_accepted: int = 0
		expect(is_instance_valid(view.equipment.node) and view.equipment.node.visible,"Existing asset selected")
		for phase: float in [0.0,0.25,0.5,0.75]:
			view.equipment_ik.set_pressed_no_signal(false)
			view.scrub(phase)
			view._update_equipment()
			var before: Dictionary = view.equipment.report
			var before_left: Transform3D = a.equipment_sockets.world_transform(&"hand_l")
			var before_right: Transform3D = a.equipment_sockets.world_transform(&"hand_r")
			var token: int = a.status().source_token
			view.equipment_ik.button_pressed = true
			var after: Dictionary = view.equipment.report
			expect(not after.is_empty() and after.primary_error_m<0.0001 and after.primary_angle_rad<0.001,"Exact authored primary marker fit")
			expect(a.equipment_sockets.world_transform(&"hand_r").is_equal_approx(before_right) and a.status().source_token==token,"Support solver preserves primary and hair")
			if after.ik_applied:
				accepted += 1
				gear_accepted += 1
				max_contact = maxf(max_contact,after.support_error_m)
				expect(after.support_error_m<=0.001 and after.support_error_m<=before.support_error_m+0.00001,"Reachable support position")
			else:
				refused += 1
				expect(a.equipment_sockets.world_transform(&"hand_l").is_equal_approx(before_left),"Unreachable contact restores authored pose")
			view.equipment_ik.button_pressed = false
			expect(a.equipment_sockets.world_transform(&"hand_l").is_equal_approx(before_left),"Disabling IK restores authored pose")
		print("Equipment index ",gear," accepted ",gear_accepted,"/4")
	expect(accepted>0,"At least one real authored grip can be reached")
	print("EQUIPMENT_PREVIEW ",JSON.stringify({"accepted":accepted,"refused":refused,"max_contact_m":max_contact}))
	view._select_equipment(1)
	view.scrub(0.25)
	view.equipment_ik.button_pressed = true
	view.preview.frame(Vector3(0,1.3,0),1.5,true)
	view.preview.yaw = 0.6
	view.preview.frame(view.preview.target,view.preview.distance)
	var directory: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not directory.is_empty() and DisplayServer.get_name()!="headless":
		await process_frame
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(directory.path_join("equipment-preview.png"))==OK,"Actual equipment capture")
	view._select_equipment(0)
	expect(view.equipment.node==null and view.equipment_status.text.is_empty(),"Clear equipment preview")
	_finish(view)

func _finish(view: Node) -> void:
	if is_instance_valid(view):
		view.free()
	print("Avatar equipment preview: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
