extends SceneTree
## Exercise the same entry point as the exported client, preserving drafts
## when switching and avoiding changes to the standalone laboratories.
const MAIN: String = "res://ui/menus/main_menu.tscn"
const WORKSHOP: String = "res://labs/character_lab/character_workshop.tscn"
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
	create_timer(90.0).timeout.connect(func(): printerr("FAIL: Navigation timeout"); quit(1))
	root.size = Vector2i(1280,720)
	root.content_scale_size = Vector2i(1280,720)
	expect(change_scene_to_file(MAIN)==OK,"Menu loads")
	await scene_changed
	await process_frame
	var button: Button
	for child: Button in current_scene._buttons.get_children():
		if child.text=="Character Lab":
			button = child
	if not expect(is_instance_valid(button),"Character Lab reachable in the main menu"):
		quit(1)
		return
	await _capture("main-menu")
	button.pressed.emit()
	await scene_changed
	await process_frame
	var hub = current_scene
	if not expect(hub.scene_file_path==WORKSHOP and hub.active_index==0 and hub.workspaces.size()==1,"Identity workspace loads lazily"):
		quit(1)
		return
	var identity = hub.workspaces[0]
	expect(identity._appearance!=null and identity._status.text.begins_with("Ready"),"Identity preview bound")
	expect(identity._category.item_count>=16 and identity._clip_menu.item_count>1,"Body, face, hair and animation controls")
	identity._dna.set_morph("height",0.15)
	identity._refresh()
	var identity_data: Dictionary = identity._dna.to_dictionary()
	var viewport: SubViewport = identity._preview.viewport
	await _capture("identity")
	hub._buttons[1].pressed.emit()
	await process_frame
	if not expect(hub.active_index==1 and hub.workspaces.size()==2,"Groom Studio reachable"):
		quit(1)
		return
	var groom = hub.workspaces[1]
	expect(groom.ready_for_review and groom.identity.groom.curves.count()>0,"Advanced groom generated")
	expect(groom.identity.morphs==identity._dna.morphs,"Initial specialist anatomy copied")
	expect(groom.morph_menu.get_item_text(groom.morph_menu.selected)=="Identité importée","Imported anatomy correctly labeled")
	expect(not identity.visible and identity.process_mode==Node.PROCESS_MODE_DISABLED and viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Inactive editor and viewport suspended")
	var groom_data: Dictionary = groom.identity.groom.to_dictionary()
	await _capture("groom-studio")
	groom._impostor_busy = true
	expect(not hub.select_workspace(2) and hub.active_index==1,"Capture blocks workspace navigation")
	hub.request_exit()
	expect(not hub._confirm_exit.visible,"Capture blocks exit")
	groom._impostor_busy = false
	hub._buttons[2].pressed.emit()
	await process_frame
	if not expect(hub.active_index==2 and hub.workspaces.size()==3,"Animation Lab reachable"):
		quit(1)
		return
	var animation = hub.workspaces[2]
	expect(animation.ready_to_sample and animation.clip_menu.item_count>1,"Animation retarget initialized")
	expect(animation.identity.morphs==identity._dna.morphs,"Animation initialized from identity")
	expect(is_equal_approx(animation.morph_controls["height"].value,0.15),"Imported animation controls match anatomy")
	expect(not groom.visible and groom.preview.viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Inactive groom viewport suspended")
	await _capture("animation-lab")
	hub._buttons[0].pressed.emit()
	await process_frame
	expect(hub.workspaces[0]==identity and identity._dna.to_dictionary()==identity_data,"Identity draft preserved")
	expect(identity.visible and identity.process_mode==Node.PROCESS_MODE_INHERIT and viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"Identity viewport resumed")
	hub._buttons[1].pressed.emit()
	await process_frame
	expect(hub.workspaces[1]==groom and groom.identity.groom.to_dictionary()==groom_data,"Groom draft preserved")
	expect(groom.visible and groom.preview.viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS and not animation.visible,"Groom viewport resumed exclusively")
	hub.find_child("ReturnToMainMenu",true,false).pressed.emit()
	await process_frame
	expect(hub._confirm_exit.visible,"Exit confirmation protects draft")
	hub._confirm_exit.hide()
	expect(current_scene==hub,"Cancel leaves session intact")
	hub.request_exit()
	hub._confirm_exit.confirmed.emit()
	await scene_changed
	await process_frame
	expect(current_scene.scene_file_path==MAIN and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"Return to main menu")
	print("Character workshop navigation: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
