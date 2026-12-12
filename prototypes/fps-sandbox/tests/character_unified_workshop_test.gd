extends SceneTree
const Profile = preload("res://systems/character/human_character_profile.gd")
const Guides = preload("res://systems/character/groom/data/guide_set.gd")
const WORKSHOP: String = "res://labs/character_lab/character_workshop.tscn"
const MAIN: String = "res://ui/menus/main_menu.tscn"
const SLOT: String = "user://ostravon_character_profile_v1.json"
var checks: int = 0
var failures: int = 0
var owned_slot: bool = false

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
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
	if FileAccess.file_exists(SLOT):
		printerr("Run with isolated XDG_DATA_HOME: existing profile will not be overwritten.")
		_finish()
		return
	var initial := Profile.new()
	var guides := Guides.new()
	var batch: Dictionary = {}
	for id: int in Guides.ROOT_COUNT:
		batch[id] = PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0.002,0.02,0),Vector3(0.005,0.04,0)])
	if not expect(guides.replace_batch(batch) and initial.import_groom(guides.to_dictionary()) and initial.save(SLOT),"Isolated saved profile"):
		_finish()
		return
	owned_slot = true
	change_scene_to_file(MAIN)
	await scene_changed
	var menu: Node = current_scene
	var entries: Array = []
	for child: Button in menu._buttons.get_children():
		if child.text in ["Character Lab","Créer mon personnage"]:
			entries.append(child)
	if not expect(entries.size()==1 and entries[0].text=="Character Lab","Only one character entry"):
		_finish()
		return
	entries[0].pressed.emit()
	await scene_changed
	var hub: Node = current_scene
	if not expect(hub.scene_file_path==WORKSHOP and hub.active_index==4 and hub.workspaces.size()==1,"Unified lab opens creation"):
		_finish()
		return
	var c: Node = hub.workspaces[4]
	if not expect(await _wait(c) and c.profile.to_dictionary()==initial.to_dictionary(),"Saved character automatically displayed"):
		_finish()
		return
	expect(c.embedded and not c._save.visible and not c._play.visible,"No duplicate save/play buttons")
	var out: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not out.is_empty() and DisplayServer.get_name()!="headless":
		c.preview.frame(Vector3(0,1.58,0),1.0,true)
		await process_frame
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(out.path_join("unified-creation-before.png"))==OK,"Actual initial capture")
	c._sliders["height"].value = 0.30
	c._skin.color_changed.emit(Color("#9a755e"))
	c._pigment.color_changed.emit(Color("#76452d"))
	expect(not hub.save_profile() and Profile.load_profile(SLOT).to_dictionary()==initial.to_dictionary(),"Pending preview protects saved profile")
	if not expect(await _wait(c) and is_equal_approx(c.avatar.identity.morphs.height,0.3),"Slider automatically updates actual avatar"):
		_finish()
		return
	expect(c.avatar.identity.skin.is_equal_approx(Color("#9a755e")) and c.avatar.groom_backend.advanced_hair_material.get_shader_parameter("color").is_equal_approx(Color("#76452d")),"Skin and hair visible material updated")
	c._iris_left.color_changed.emit(Color("#476fa4"))
	c._link_irises.button_pressed = false
	c._iris_right.color_changed.emit(Color("#976436"))
	expect(c.is_preview_current() and c.avatar.appearance._face_materials._irises["l"].get_shader_parameter("iris_color").is_equal_approx(Color("#476fa4")) and c.avatar.appearance._face_materials._irises["r"].get_shader_parameter("iris_color").is_equal_approx(Color("#976436")),"Actual independent eye shader colors in unified creator")
	var original: Dictionary = c.profile.to_dictionary()
	expect(original.advanced_groom==initial.to_dictionary().advanced_groom,"Morph and color keep advanced document")
	if not out.is_empty() and DisplayServer.get_name()!="headless":
		c.preview.frame(Vector3(0,1.58,0),1.0,true)
		await process_frame
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(out.path_join("unified-creation.png"))==OK,"Actual unified creation capture")
	expect(hub.select_workspace(1),"Groom tab")
	var g: Node = hub.workspaces[1]
	expect(g.identity.groom.to_dictionary()==original.advanced_groom and g.identity.morphs==c.profile.dna.morphs,"Same hair and anatomy in Groom Studio")
	expect(g.backend.advanced_hair_material.get_shader_parameter("color").is_equal_approx(Color("#76452d")),"Creation pigment transferred")
	expect(hub.select_workspace(0),"Advanced identity tab")
	var advanced: Node = hub.workspaces[0]
	expect(is_equal_approx(advanced._sliders["height"].value,0.3),"Advanced controls reflect creation")
	expect(advanced._style_colors["iris_l"].color.is_equal_approx(Color("#476fa4")) and advanced._style_colors["iris_r"].color.is_equal_approx(Color("#976436")),"Eye colors sync to advanced identity")
	advanced._style_colors["iris_l"].color_changed.emit(Color("#527448"))
	advanced._sliders["height"].value = 0.45
	expect(hub.select_workspace(4) and await _wait(c),"Return to synchronized creation")
	expect(is_equal_approx(c.avatar.identity.morphs.height,0.45) and is_equal_approx(c._sliders["height"].value,0.45),"Advanced edit automatically displayed")
	expect(not c._link_irises.button_pressed and c._iris_left.color.is_equal_approx(Color("#527448")) and c.avatar.appearance._face_materials._irises["l"].get_shader_parameter("iris_color").is_equal_approx(Color("#527448")),"Advanced eye edit returns to creation")
	# Color-only edit must update an already existing Groom Studio.
	c._pigment.color_changed.emit(Color("#45301f"))
	expect(hub.select_workspace(1),"Navigate during pending preview")
	expect(g==hub.workspaces[1] and g.backend.advanced_hair_material.get_shader_parameter("color").is_equal_approx(Color("#45301f")) and not is_instance_valid(c._pending),"Material sync and suspended preview")
	expect(hub.select_workspace(4) and await _wait(c),"Resume latest profile")
	expect(hub.save_profile(),"Shared save")
	var saved: RefCounted = Profile.load_profile(SLOT)
	# Godot's JSON parser can change the final binary digit of a double.
	# Require all keys/structure/curve IDs/strings exactly, numeric tolerance
	# far below the UI step or float32 geometry resolution.
	expect(_same_serialized(saved.to_dictionary(),c.profile.to_dictionary()),"Shared profile roundtrip at numeric precision")
	c._hair_selected(1)
	c._replace.confirmed.emit()
	c._replace.hide()
	expect(await _wait(c) and c.profile.advanced_groom==null and c.avatar.identity.groom.legacy_style.values.hair_density==0.0,"Explicit classic replacement previews automatically")
	expect(hub.select_workspace(0) and advanced._dna.hair.values.hair_density==0.0,"Legacy hair-only edit reaches advanced identity")
	expect(hub.select_workspace(4) and await _wait(c),"Return to classic profile")
	# Reopening the authoring workspace may generate its default starting
	# groom, but must never resurrect the discarded old document.
	expect(hub.select_workspace(1) and hub.workspaces[1]!=g,"Discarded groom editor cannot overwrite replacement")
	expect(hub.select_workspace(4) and await _wait(c),"Latest groom synchronized")
	# Test actual saved profile roundtrip through game without alternate menu.
	hub._open_playable()
	await scene_changed
	var lab: Node = current_scene
	var deadline: int = Time.get_ticks_msec()+20000
	while lab.status().preparing_avatar and Time.get_ticks_msec()<deadline:
		await process_frame
	expect(lab.scene_file_path=="res://labs/character_lab/character_playable_lab.tscn" and lab.status().shared_avatar,"Game uses current saved profile")
	expect(lab.profile.dna.face.colors["iris_l"].is_equal_approx(Color("#527448")) and lab.profile.dna.face.colors["iris_r"].is_equal_approx(Color("#976436")),"Saved eye colors reach playable character")
	var latest: Dictionary = lab.profile.to_dictionary()
	expect(lab.return_to_workshop()==OK,"Return requested")
	await scene_changed
	await process_frame
	hub = current_scene
	expect(hub.scene_file_path==WORKSHOP and hub.active_index==4 and hub.profile.to_dictionary()==latest,"Returns to same unified creation with exact profile")
	_finish()

func _same_serialized(a: Variant,b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a)-float(b))<=0.000000000001
	if a is Dictionary and b is Dictionary:
		if a.size()!=b.size():
			return false
		for key: Variant in a:
			if not b.has(key) or not _same_serialized(a[key],b[key]):
				return false
		return true
	if a is Array and b is Array:
		if a.size()!=b.size():
			return false
		for i: int in a.size():
			if not _same_serialized(a[i],b[i]):
				return false
		return true
	return a==b

func _finish() -> void:
	if owned_slot and FileAccess.file_exists(SLOT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT))
	print("Unified character workshop: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 and owned_slot else 1)
