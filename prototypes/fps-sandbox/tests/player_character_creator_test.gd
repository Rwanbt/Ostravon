extends SceneTree
const Creator = preload("res://labs/character_lab/player_character_creator.tscn")
const Profile = preload("res://systems/character/human_character_profile.gd")
const Guides = preload("res://systems/character/groom/data/guide_set.gd")
var checks: int = 0
var failures: int = 0
var path: String = "user://creator-test-%d.json"%Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _wait(c: Node) -> bool:
	var deadline: int = Time.get_ticks_msec()+20000
	while not c.is_preview_current() and Time.get_ticks_msec()<deadline:
		await process_frame
	return c.is_preview_current()

func _run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = Vector2i(1280,720)
	var p := Profile.new()
	var guides := Guides.new()
	var curves: Dictionary = {}
	for id: int in Guides.ROOT_COUNT:
		curves[id] = PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0.002,0.02,0),Vector3(0.005,0.04,0)])
	expect(guides.replace_batch(curves) and p.import_groom(guides.to_dictionary()),"Advanced fixture")
	expect(p.save(path),"Existing profile")
	var original: Dictionary = p.to_dictionary()
	var c = Creator.instantiate()
	c.profile_path = path
	root.add_child(c)
	if not expect(await _wait(c),"Existing advanced avatar preview"):
		_finish(c)
		return
	expect(c.profile.to_dictionary()==original and c.avatar.ready_to_sample,"Profile restored without conversion")
	var eye_avatar: Node = c.avatar
	var eye_source: int = c.avatar.status().source_token
	expect(c._link_irises.button_pressed and not c._iris_right.get_parent().visible,"Equal saved eyes start linked")
	c._iris_left.color_changed.emit(Color("#315e9e"))
	expect(c.is_preview_current() and c.avatar==eye_avatar and c.avatar.status().source_token==eye_source,"Linked iris change is immediate without hair reconstruction")
	expect(_iris_matches(c,"l",Color("#315e9e")) and _iris_matches(c,"r",Color("#315e9e")),"Both actual iris materials update")
	c._link_irises.button_pressed = false
	expect(c._iris_right.get_parent().visible and not c._iris_right.disabled,"Independent iris picker enabled")
	c._iris_right.color_changed.emit(Color("#9e6731"))
	expect(c.is_preview_current() and c.avatar==eye_avatar and _iris_matches(c,"l",Color("#315e9e")) and _iris_matches(c,"r",Color("#9e6731")),"Heterochromia updates only selected shader")
	c._link_irises.button_pressed = true
	expect(_iris_matches(c,"l",Color("#315e9e")) and _iris_matches(c,"r",Color("#315e9e")),"Relinking uses left color")
	c._link_irises.button_pressed = false
	c._iris_right.color_changed.emit(Color("#9e6731"))
	c._sliders["height"].value = 0.21
	expect(is_equal_approx(c.profile.dna.morphs.height,0.21) and c._save.disabled and c._play.disabled,"Draft edits disable stale save/test")
	expect(not c.save_profile() and Profile.load_profile(path).to_dictionary()==original,"Stale preview cannot overwrite saved profile")
	c._pigment.color_changed.emit(Color("#9b664b"))
	c._skin.color_changed.emit(Color("#b98c73"))
	expect(c.profile.advanced_groom.to_dictionary()==original.advanced_groom,"Pigment change preserves authored curves")
	c._hair.select(2)
	c._hair.item_selected.emit(2)
	expect(c.profile.advanced_groom!=null and c._replace.visible,"Advanced replacement confirmation")
	c._replace.canceled.emit()
	c._replace.hide()
	expect(c.profile.advanced_groom!=null and c._choice==-1,"Cancel retains advanced style")
	var prior: Node = c.avatar
	var pending_deadline: int = Time.get_ticks_msec()+20000
	while not is_instance_valid(c._pending) and not c.is_preview_current() and Time.get_ticks_msec()<pending_deadline:
		await process_frame
	if is_instance_valid(c._pending):
		var stale: Dictionary = c._pending_profile.to_dictionary()
		c._sliders["height"].value = 0.32
		c._sliders["height"].value = 0.36
		c._pigment.color_changed.emit(Color("#704a39"))
		c._iris_right.color_changed.emit(Color("#547d45"))
		expect(c.avatar==prior and not c.is_preview_current() and c._pending_profile.to_dictionary()==stale,"Rapid edits retain prior display and in-flight snapshot")
		var no_stale: bool = true
		while not c.is_preview_current() and Time.get_ticks_msec()<pending_deadline:
			no_stale = no_stale and c._shown!=stale
			await process_frame
		expect(no_stale,"Stale async result never displayed")
	else:
		c._sliders["height"].value = 0.36
		c._pigment.color_changed.emit(Color("#704a39"))
		c._iris_right.color_changed.emit(Color("#547d45"))
	expect(await _wait(c),"Updated latest morph and pigment preview automatically")
	expect(is_equal_approx(c.avatar.identity.morphs.height,0.36) and c._shown==c.profile.to_dictionary(),"Latest fitted avatar identity")
	expect(c.preview_ready_cached() and is_equal_approx(c.avatar.body.get_blend_shape_value(c.avatar.body.find_blend_shape_by_name("height_max")),0.36),"Latest visible body blend weight and cached readiness")
	expect(c.avatar.identity.skin.is_equal_approx(Color("#b98c73")),"Latest skin applied to avatar identity")
	expect(c.avatar.groom_backend.advanced_hair_material.get_shader_parameter("color").is_equal_approx(Color("#704a39")),"Latest advanced pigment applied to material")
	expect(_iris_matches(c,"l",Color("#315e9e")) and _iris_matches(c,"r",Color("#547d45")),"Latest eye edit survives geometry staging")
	expect(c.save_profile() and _same_profile(Profile.load_profile(path),c.profile),"Validated save roundtrip")
	var saved: Dictionary = Profile.load_profile(path).to_dictionary()
	var out: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not out.is_empty() and DisplayServer.get_name()!="headless":
		c.preview.frame(Vector3(0,1.58,0),0.72,true)
		await process_frame
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(out.path_join("creator-advanced.png"))==OK,"Actual creator capture")
	c._hair.select(1)
	c._hair.item_selected.emit(1)
	c._replace.confirmed.emit()
	c._replace.hide()
	expect(c.profile.advanced_groom==null and c.profile.dna.hair.values.hair_density==0.0,"Explicit replacement uses classic preset")
	expect(Profile.load_profile(path).to_dictionary()==saved,"Confirmation edits draft only")
	expect(await _wait(c),"Classic preview automatically")
	expect(c.save_profile() and Profile.load_profile(path).advanced_groom==null,"Classic profile saved")
	c.free()
	c = Creator.instantiate()
	c.profile_path = path
	root.add_child(c)
	expect(await _wait(c) and is_equal_approx(c.profile.dna.morphs.height,0.36),"Reopen retains saved identity")
	expect(not c._link_irises.button_pressed and c._iris_right.get_parent().visible and _iris_matches(c,"l",Color("#315e9e")) and _iris_matches(c,"r",Color("#547d45")),"Independent eye colors restored after save and reopen")
	c._sliders["height"].value = 0.3
	c.request_exit()
	expect(c._exit.visible,"Unsaved exit confirmation")
	# Navigation is covered by the unified workshop integration test.
	# This component probe covers isolated embedded draft ownership.
	c.free()
	c = Creator.instantiate()
	c.embedded = true
	c.profile = p
	c.profile_path = path
	c.suspend_preview()
	root.add_child(c)
	expect(c.profile.to_dictionary()==original and c.profile!=p and not c._save.visible and not c._play.visible,"Embedded snapshot and hidden duplicate actions")
	expect(not c.is_preview_current() and not is_instance_valid(c._pending),"Initial suspended tab launches no job")
	c._sliders["height"].value = 0.44
	expect(p.to_dictionary()==original and not c.save_profile(),"Embedded edits local; persistence owned by workshop")
	c.resume_preview()
	expect(await _wait(c),"Resume prepares latest draft")
	var replacement: RefCounted = p.snapshot()
	replacement.dna.set_morph("height",0.51)
	expect(c.set_profile(replacement),"Reentry sync")
	pending_deadline = Time.get_ticks_msec()+20000
	while not is_instance_valid(c._pending) and not c.is_preview_current() and Time.get_ticks_msec()<pending_deadline:
		await process_frame
	c.suspend_preview()
	expect(not is_instance_valid(c._pending) and c._preview_due_ms<0,"Suspend clears pending job and deadline")
	replacement.dna.set_morph("height",0.61)
	expect(c.set_profile(replacement) and c._preview_due_ms<0,"Sync while suspended does not launch")
	c.resume_preview()
	expect(await _wait(c) and is_equal_approx(c.avatar.identity.morphs.height,0.61),"Resume publishes latest synchronized identity")
	_finish(c)

func _same_profile(a: RefCounted,b: RefCounted) -> bool:
	if a==null or b==null:
		return false
	var first: Dictionary = a.to_dictionary()
	var second: Dictionary = b.to_dictionary()
	var first_color: Color = a.material_settings().get("color",Color.BLACK)
	var second_color: Color = b.material_settings().get("color",Color.BLACK)
	first.render_settings.erase("color")
	second.render_settings.erase("color")
	return first==second and first_color.is_equal_approx(second_color)

func _iris_matches(c: Node,side: String,color: Color) -> bool:
	return c.profile.dna.face.colors["iris_"+side].is_equal_approx(color) and c.avatar.identity.face.colors["iris_"+side].is_equal_approx(color) and c.avatar.appearance._face_materials._irises[side].get_shader_parameter("iris_color").is_equal_approx(color)

func _finish(c: Node) -> void:
	if is_instance_valid(c):
		c.free()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Player character creator: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
