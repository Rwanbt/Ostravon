extends SceneTree
const WORKSHOP: String = "res://labs/character_lab/character_workshop.tscn"
const Profile = preload("res://systems/character/human_character_profile.gd")
const TEST_PATH: String = "user://__character_profile_workshop_test.json"
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL: ",message)
	return value

func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless":
		return
	var directory: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if directory.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	expect(img!=null and not img.is_empty() and img.save_png(directory.path_join(name+".png"))==OK,"Capture "+name)

func _run() -> void:
	create_timer(110.0).timeout.connect(func(): printerr("FAIL: profile workshop timeout"); quit(1))
	root.size = Vector2i(1280,720)
	root.content_scale_size = Vector2i(1280,720)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	expect(change_scene_to_file(WORKSHOP)==OK,"Workshop opens")
	await scene_changed
	await process_frame
	var hub = current_scene
	hub.profile_path = TEST_PATH
	var identity = hub.workspaces[0]
	identity._dna.set_morph("height",0.15)
	identity._dna.set_morph("head_width",0.12)
	identity._dna.skin = Color("#b6947e")
	identity._refresh()
	expect(hub.select_workspace(1),"Groom workspace from custom identity")
	var groom = hub.workspaces[1]
	if not expect(groom.ready_for_review and groom.identity.groom.curves.count()>0,"Initial editable groom"):
		quit(1)
		return
	expect(groom.identity.morphs==identity._dna.morphs and groom.identity.skin==identity._dna.skin,"Initial anatomy/skin transferred")
	# Preserve a real document edit and material across anatomy changes.
	var guides = groom.identity.groom.curves
	var parameters: Dictionary = guides.parameters()
	parameters.fiber_radius_m = 0.000035
	expect(guides.set_parameters(parameters),"Edit actual groom parameters")
	groom.backend.set_hair_settings({"color":Color("#4b3023"),"melanin":0.65})
	groom.backend.set_advanced_hair_settings({"root_darkening":0.22})
	var groom_doc: Dictionary = groom.identity.groom.to_dictionary()
	expect(hub.select_workspace(0),"Switch back to identity")
	identity._dna.set_morph("head_width",0.25)
	identity._refresh()
	expect(hub.select_workspace(1),"Refit existing groom on changed anatomy")
	expect(groom.identity.groom.curves==guides and groom.identity.groom.to_dictionary()==groom_doc,"Existing guide object and document retained")
	expect(is_equal_approx(groom.identity.morphs.head_width,0.25),"Refitted head width")
	expect(hub.select_workspace(2),"Animation lab opens")
	var animation = hub.workspaces[2]
	expect(is_equal_approx(animation.identity.morphs.head_width,0.25),"Shared identity in animation lab")
	animation._change_morph(0.20,"height")
	expect(hub.select_workspace(0),"Publish animation morphology back to identity")
	expect(is_equal_approx(identity._dna.morphs.height,0.20) and identity._dna.skin==Color("#b6947e"),"Animation edit changes anatomy only")
	expect(hub.profile.advanced_groom.to_dictionary()==groom_doc,"Groom persists through animation editor")
	expect(hub.save_profile(),"Save complete profile")
	var saved: RefCounted = Profile.load_profile(TEST_PATH)
	if not expect(saved!=null and saved.advanced_groom!=null,"Read saved identity plus groom"):
		quit(1)
		return
	expect(saved.to_dictionary()==hub.profile.to_dictionary(),"Exact profile round trip")
	expect(is_equal_approx(saved.render_settings.melanin,0.65) and is_equal_approx(saved.render_settings.root_darkening,0.22),"Advanced material persisted")
	expect(hub.select_workspace(3),"Combined animated avatar opens")
	var panel = hub.workspaces[3]
	var avatar = panel.avatar
	if not expect(is_instance_valid(avatar) and avatar.ready_to_sample and avatar.hair_mode in ["gpu_ribbon_rigid","cpu_fibers_rigid"],"Actual prepared advanced groom on animated rig"):
		quit(1)
		return
	expect(avatar.identity.groom.to_dictionary()==groom_doc,"Same advanced guide document as author")
	expect(is_equal_approx(avatar.identity.morphs.height,0.20),"Avatar uses updated identity")
	expect(is_equal_approx(avatar.groom_backend.advanced_hair_material.get_shader_parameter("melanin"),0.65),"Avatar material loaded")
	var token: int = avatar.groom_backend._ribbon_source_token
	var node: Node3D = avatar.groom_backend.fiber_node
	var mesh: Mesh = avatar.groom_backend.fiber_node.mesh
	var ribbon: Node3D = avatar.groom_backend._ribbon_node
	var first: Transform3D = avatar.scalp_anchor(0)
	var clip_index: int = -1
	for i: int in panel.clip_menu.item_count:
		if panel.clip_menu.get_item_text(i)=="Walk":
			clip_index = i
	if not expect(clip_index>0,"Walk available"):
		quit(1)
		return
	panel.select_clip(clip_index)
	var moved: bool = false
	for i: int in 60:
		expect(avatar.sample(float(i)/59.0*avatar.retarget.duration_seconds()),"Pose %d"%i)
		moved = moved or not avatar.scalp_anchor(0).is_equal_approx(first)
	expect(moved and avatar.groom_backend.fiber_node==node and avatar.groom_backend.fiber_node.mesh==mesh and avatar.groom_backend._ribbon_node==ribbon and avatar.groom_backend._ribbon_source_token==token,"60 poses move anchors without geometry rebuild")
	panel.preview.frame(Vector3(0,1.58,0),0.72,true)
	await _capture("animated-profile-head")
	panel.preview.frame(Vector3(0,0.9,0),3.2,true)
	await _capture("animated-profile-body")
	expect(hub.select_workspace(0) and hub.select_workspace(3) and panel.avatar==avatar,"Unchanged profile reuses prepared avatar")
	expect(hub.load_profile(),"Reload saved profile into new editor session")
	await process_frame
	expect(hub.workspaces[0]._dna.to_dictionary()==saved.dna.to_dictionary(),"Identity restored")
	expect(hub.select_workspace(1),"Reload advanced groom editor")
	var restored = hub.workspaces[1]
	expect(restored.identity.groom.to_dictionary()==groom_doc,"Saved groom loaded without regeneration")
	expect(is_equal_approx(restored.backend.advanced_hair_material.get_shader_parameter("melanin"),0.65),"Saved material restored")
	expect(hub.select_workspace(3),"Reload animated avatar")
	expect(hub.workspaces[3].avatar.identity.groom.to_dictionary()==groom_doc,"Reloaded avatar uses saved groom")
	# Invalid file must not discard live drafts.
	var corrupt := FileAccess.open(TEST_PATH,FileAccess.WRITE)
	corrupt.store_string("invalid json")
	corrupt.close()
	var previous: Dictionary = hub.profile.to_dictionary()
	expect(not hub.load_profile() and hub.profile.to_dictionary()==previous and hub.active_index==3,"Invalid profile leaves current workspaces intact")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	print("Character profile workshop: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
