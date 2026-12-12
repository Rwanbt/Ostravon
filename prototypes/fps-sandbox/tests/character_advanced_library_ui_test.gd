extends SceneTree
const Creator = preload("res://labs/character_lab/player_character_creator.tscn")
const Profile = preload("res://systems/character/human_character_profile.gd")
const Recipes = preload("res://systems/character/groom/data/advanced_groom_recipes.gd")
const Presets = preload("res://systems/character/groom/legacy/human_groom_presets.gd")
const WORKSHOP = "res://labs/character_lab/character_workshop.tscn"
var checks: int = 0
var failures: int = 0
var slot: String = "user://advanced-library-ui-%d.json"%Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _wait(c: Node) -> bool:
	var deadline: int = Time.get_ticks_msec()+30000
	while not c.is_preview_current() and Time.get_ticks_msec()<deadline:
		await process_frame
	return c.is_preview_current()

func _select(c: Node,id: String,scale_percent: float) -> void:
	var index: int = c._advanced_ids.find(id)+1
	c._advanced_menu.select(index)
	c._advanced_menu.item_selected.emit(index)
	c._advanced_length.value = scale_percent

func _capture(c: Node,id: String, directory: String) -> void:
	if directory.is_empty() or DisplayServer.get_name()=="headless":
		return
	c.preview.frame(Vector3(0,1.58,0),0.90,true)
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = c.preview.viewport.get_texture().get_image()
	expect(img!=null and not img.is_empty() and img.save_png(directory.path_join(id+".png"))==OK,"Actual front render "+id)

func _run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = Vector2i(1280,720)
	var p := Profile.new()
	Presets.apply(p.dna.hair,"Hair","Bald")
	p.dna.set_morph("head_width",0.15)
	p.dna.face.colors["iris_l"] = Color("#386b99")
	p.dna.hair.colors["hair_color"] = Color("#594235")
	p.dna.hair.colors["hair_tip_color"] = Color("#594235")
	var c = Creator.instantiate()
	c.profile_path = slot
	c.profile = p
	root.add_child(c)
	if not expect(await _wait(c),"Initial classic profile ready"):
		_finish(c)
		return
	var initial: Dictionary = c.profile.to_dictionary()
	var recipes: Array[Dictionary] = Recipes.list_recipes()
	expect(c._advanced_menu.item_count==recipes.size()+1 and c._advanced_apply.disabled,"Advanced list is populated and starts unselected")
	var first: String = recipes[0].id
	_select(c,first,100.0)
	expect(c.profile.to_dictionary()==initial and not c._advanced_apply.disabled,"Selecting recipe is non-destructive")
	expect(c._advanced_thumbnail.visible and c._advanced_thumbnail.texture is AtlasTexture and c._advanced_thumbnail.texture.region==Rect2(0,0,192,192),"Actual thumbnail for selected recipe")
	c._advanced_apply.pressed.emit()
	if not expect(await _wait(c) and c.profile.advanced_groom!=null,"Advanced recipe publishes actual preview"):
		_finish(c)
		return
	var first_doc: Dictionary = c.profile.advanced_groom.to_dictionary()
	expect(c.avatar.identity.groom.to_dictionary()==first_doc and c.profile.advanced_groom.curves.count()==recipes[0].guide_count,"Real generated guides reach avatar")
	expect(c.profile.dna.to_dictionary()==initial.dna and c.profile.material_settings().color.is_equal_approx(Color("#594235")),"Recipe preserves anatomy, face and pigment")
	expect(c.avatar.status().source_count>0,"Rendered fibers exist")
	var directory: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	await _capture(c,first,directory)
	_select(c,first,125.0)
	c._advanced_apply.pressed.emit()
	expect(c._replace.visible and c.profile.advanced_groom.to_dictionary()==first_doc,"Length change requires confirmation before replacing authored guides")
	c._replace.canceled.emit()
	c._replace.hide()
	expect(c.profile.advanced_groom.to_dictionary()==first_doc,"Cancel preserves original document")
	c._advanced_apply.pressed.emit()
	c._replace.confirmed.emit()
	c._replace.hide()
	if not expect(await _wait(c) and c.profile.advanced_groom.to_dictionary()!=first_doc,"Confirmed length variation updates geometry"):
		_finish(c)
		return
	var longer: Dictionary = c.profile.advanced_groom.to_dictionary()
	var id: int = c.profile.advanced_groom.curves.ids()[0]
	var points: PackedVector3Array = c.profile.advanced_groom.curves.points(id)
	var length: float = 0.0
	for k: int in range(1,points.size()):
		length += points[k].distance_to(points[k-1])
	expect(absf(length-recipes[0].length_m*1.25)<0.00001,"Physical arc length follows recipe scaling")
	var saved_ok: bool = c.save_profile()
	var loaded: RefCounted = Profile.load_profile(slot)
	if not saved_ok or loaded==null:
		print("SAVE_DIAGNOSTIC current=",c.is_preview_current()," embedded=",c.embedded," path=",c.profile_path," expected=",slot," file=",FileAccess.file_exists(slot)," snapshot=",c.profile.snapshot()!=null," status=",c._status.text," user_dir=",OS.get_user_data_dir())
	if not expect(saved_ok and loaded!=null and loaded.advanced_groom!=null and loaded.advanced_groom.to_dictionary()==longer,"Generated curves persist"):
		_finish(c)
		return
	# GPU capture run exercises every recipe in the actual player path.
	if "--library-capture" in OS.get_cmdline_user_args():
		for recipe: Dictionary in recipes.slice(1):
			_select(c,recipe.id,100.0)
			c._advanced_apply.pressed.emit()
			c._replace.confirmed.emit()
			c._replace.hide()
			if not expect(await _wait(c) and c.profile.advanced_groom.curves.parameters().profile==recipe.profile and c.profile.advanced_groom.curves.count()==recipe.guide_count,"Actual recipe "+recipe.id):
				_finish(c)
				return
			print("LIBRARY_RENDER ",recipe.id," ",c.avatar.status().hair_mode," fibers=",c.avatar.status().source_count)
			await _capture(c,recipe.id,directory)
	c.free()
	var hub = load(WORKSHOP).instantiate()
	hub.profile_path = slot
	root.add_child(hub)
	var restored: Node = hub.workspaces[4]
	if not expect(await _wait(restored) and restored.profile.advanced_groom!=null and restored.profile.advanced_groom.to_dictionary()==longer,"Workshop automatically restores generated curves"):
		_finish(hub)
		return
	expect(hub.select_workspace(1),"Groom Studio opens library style")
	expect(hub.workspaces[1].identity.groom.to_dictionary()==longer,"Exact editable curves in specialist editor")
	expect(hub.select_workspace(4) and await _wait(restored) and restored.profile.advanced_groom!=null and restored.profile.advanced_groom.to_dictionary()==longer,"Roundtrip through editor preserves guide document")
	_finish(hub)

func _finish(node: Node) -> void:
	if is_instance_valid(node):
		node.free()
	if FileAccess.file_exists(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))
	print("Character advanced library UI: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
