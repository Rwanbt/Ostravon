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
	while is_instance_valid(c._pending) and Time.get_ticks_msec()<deadline:
		await process_frame
	return is_instance_valid(c.avatar) and not is_instance_valid(c._pending) and c._shown==c.profile.to_dictionary()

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
	c._sliders["height"].value = 0.21
	expect(is_equal_approx(c.profile.dna.morphs.height,0.21) and c._save.disabled and c._play.disabled,"Draft edits disable stale save/test")
	expect(not c.save_profile() and Profile.load_profile(path).to_dictionary()==original,"Stale preview cannot overwrite saved profile")
	c._pigment.color_changed.emit(Color("#9b664b"))
	expect(c.profile.advanced_groom.to_dictionary()==original.advanced_groom,"Pigment change preserves authored curves")
	c._hair_selected(2)
	expect(c.profile.advanced_groom!=null and c._replace.visible,"Advanced replacement confirmation")
	c._replace.canceled.emit()
	c._replace.hide()
	expect(c.profile.advanced_groom!=null and c._choice==-1,"Cancel retains advanced style")
	expect(c.refresh_preview() and await _wait(c),"Updated morph and pigment preview")
	expect(c.save_profile() and Profile.load_profile(path).to_dictionary()==c.profile.to_dictionary(),"Validated save roundtrip")
	var saved: Dictionary = c.profile.to_dictionary()
	var out: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not out.is_empty() and DisplayServer.get_name()!="headless":
		c.preview.frame(Vector3(0,1.58,0),0.72,true)
		await process_frame
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(out.path_join("creator-advanced.png"))==OK,"Actual creator capture")
	c._hair_selected(1)
	c._replace.confirmed.emit()
	c._replace.hide()
	expect(c.profile.advanced_groom==null and c.profile.dna.hair.values.hair_density==0.0,"Explicit replacement uses classic preset")
	expect(Profile.load_profile(path).to_dictionary()==saved,"Confirmation edits draft only")
	expect(c.refresh_preview() and await _wait(c),"Classic preview")
	expect(c.save_profile() and Profile.load_profile(path).advanced_groom==null,"Classic profile saved")
	c.free()
	c = Creator.instantiate()
	c.profile_path = path
	root.add_child(c)
	expect(await _wait(c) and is_equal_approx(c.profile.dna.morphs.height,0.21),"Reopen retains saved identity")
	c._sliders["height"].value = 0.3
	c.request_exit()
	expect(c._exit.visible,"Unsaved exit confirmation")
	# The real menu -> creator -> playable -> creator path uses the normal
	# save slot. Never overwrite an existing user file in this probe.
	c.free()
	c = null
	var normal: String = "user://ostravon_character_profile_v1.json"
	if not FileAccess.file_exists(normal):
		var expected: RefCounted = Profile.load_profile(path)
		expect(expected.save(normal),"Prepare isolated normal profile slot")
		change_scene_to_file("res://ui/menus/main_menu.tscn")
		await scene_changed
		var menu: Node = current_scene
		var entry: Button
		for button: Button in menu._buttons.get_children():
			if button.text=="Créer mon personnage":
				entry = button
				break
		if expect(is_instance_valid(entry),"Real player creation entry"):
			entry.pressed.emit()
			await scene_changed
			var creator: Node = current_scene
			if expect(creator.scene_file_path=="res://labs/character_lab/player_character_creator.tscn" and await _wait(creator),"Menu opens saved character"):
				if expect(creator.test_game(),"Save and launch game"):
					await scene_changed
					await process_frame
					var lab: Node = current_scene
					if expect(lab.scene_file_path=="res://labs/character_lab/character_playable_lab.tscn" and lab.return_scene=="res://labs/character_lab/player_character_creator.tscn","Playable returns to player creator"):
						expect(lab.status().shared_avatar and lab.profile.to_dictionary()==expected.to_dictionary(),"Playable receives saved identity")
						var weapon: GunplayWeapon = lab.player.get_node("GunplayWeapon") as GunplayWeapon
						var resources_ok: bool = weapon._configs.size()==3 and weapon._magazines.size()==3
						for slot: int in weapon._configs.size():
							resources_ok = resources_ok and weapon.config_for(slot).projectile_profile!=null
						expect(resources_ok,"All carried virtual equipment resources initialized")
						expect(lab.return_to_workshop()==OK,"Return requested")
						await scene_changed
						expect(current_scene.scene_file_path=="res://labs/character_lab/player_character_creator.tscn" and current_scene.profile.to_dictionary()==expected.to_dictionary(),"Creator restored on return")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(normal))
	else:
		print("Normal profile slot already exists; skip destructive navigation fixture.")
	_finish(null)

func _finish(c: Node) -> void:
	if is_instance_valid(c):
		c.free()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Player character creator: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
