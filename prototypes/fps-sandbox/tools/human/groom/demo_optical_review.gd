extends SceneTree
## Same geometry and camera for every material / light / pigment comparison.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Coverage = preload("res://tools/human/groom/scalp_coverage_probe.gd")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
var lab: Control
var output: String
var records: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.size = Vector2i(1600,1000)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.START)
	lab.groom_start_menu.select(1)
	lab.groom_start_menu.item_selected.emit(1)
	lab.groom_guide_density.select(1)
	lab.groom_hairline_flow.value = 50
	if not lab.generate_groom():
		quit(1)
		return
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.micro_strength.value = 50
	lab.micro_flyaway.value = 35
	lab.fiber_count_menu.select(4)
	lab.fiber_width_menu.select(0)
	lab.fiber_filter_menu.select(2)
	lab.fiber_toggle.button_pressed = true
	if not lab.backend.fiber_node.visible:
		quit(1)
		return
	var mesh: Mesh = lab.backend.fiber_node.mesh
	var doc: Dictionary = lab.identity.groom.to_dictionary()
	var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
	var points: PackedVector3Array = lab.backend.fitted.positions
	var bounds := AABB(points[0],Vector3.ZERO)
	for p: Vector3 in points:
		bounds = bounds.expand(p)
	lab.preview.frame(lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0)),0.43,false)
	lab.preview.view("Front")
	var view_masks: Dictionary = {}
	var skin: Material = lab.backend.body.material_override
	var mask_material: ShaderMaterial = Coverage.material()
	for view: String in ["Front","Top","Left"]:
		lab.preview.view(view)
		lab.backend.body.material_override = mask_material
		lab.backend.fiber_node.hide()
		lab.backend.node.hide()
		var bare: Image = await _image()
		var mask: Dictionary = Coverage.mask_pixels(bare)
		if mask.is_empty() or mask.scalp.is_empty():
			quit(1)
			return
		lab.backend.fiber_node.show()
		lab.backend.fiber_node.material_override = Coverage.fiber_material()
		var covered: Image = await _image()
		if bare.save_png(output.path_join("mask-"+view.to_lower()+".png"))!=OK or covered.save_png(output.path_join("coverage-"+view.to_lower()+".png"))!=OK:
			quit(1)
			return
		view_masks[view] = Coverage.measure(covered,mask)
	lab.backend.body.material_override = skin
	lab.backend.set_hair_shader(true)
	if not lab.backend.set_advanced_hair(true) or not lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2}):
		quit(1)
		return
	for scenario: Dictionary in [
		{"name":"soft","light":1,"shadows":false,"views":["Front","Top"]},
		{"name":"rim","light":2,"shadows":false,"views":["Front","Left"]},
		{"name":"side-shadow","light":3,"shadows":true,"views":["Front","Top"]}
	]:
		if not lab.hair_lighting.apply(scenario.light,scenario.shadows):
			quit(1)
			return
		for strength: float in [0.0,0.5,1.0]:
			if not lab.backend.set_hair_occlusion(strength):
				printerr("Volume unavailable")
				quit(1)
				return
			var optical: Dictionary = lab.backend._optical_status.duplicate()
			for view: String in scenario.views:
				lab.preview.view(view)
				var image: Image = await _image()
				var filename: String = "%s-%d-%s.png"%[scenario.name,int(strength*100),view.to_lower()]
				if image==null or image.save_png(output.path_join(filename))!=OK:
					quit(1)
					return
				if mesh!=lab.backend.fiber_node.mesh or stats!=lab.backend.fiber_stats or doc!=lab.identity.groom.to_dictionary():
					printerr("Unexpected document or geometry change")
					quit(1)
					return
				records.append({"file":filename,"strength":strength,"scenario":scenario.name,"view":view,"light":scenario.light,"shadows":scenario.shadows,"camera":str(lab.preview.camera.global_transform),"dimensions":[image.get_width(),image.get_height()],"optical":optical})
				print("CAPTURE ",filename," ",optical)
	var file := FileAccess.open(output.path_join("optical-review.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"stats":stats,"coverage":view_masks,"captures":records},"\t"))
	file.close()
	print("OPTICAL REVIEW READY ",records.size())
	quit(0)

func _image() -> Image:
	for i: int in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	return lab.preview.viewport.get_texture().get_image()
