extends SceneTree
## Controlled natural baseline comparison. No user save file writes.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const Coverage = preload("res://tools/human/groom/scalp_coverage_probe.gd")
var lab: Control
var output: String
var manifest: Array[Dictionary] = []
var masks: Dictionary = {}
var mask_material: ShaderMaterial = Coverage.material()
var green_material: StandardMaterial3D = Coverage.fiber_material()
var skin_material: Material
var views: Array[String] = ["Top","Front","Left","Back"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.title = "Ostravon · Groom Studio · implantation naturelle"
	root.size = Vector2i(1600,1000)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.START)
	lab.profile_menu.select(0)
	lab.length_slider.value = 0.12
	# A fixed close portrait makes the subpixel calibre explicit.
	var points: PackedVector3Array = lab.backend.fitted.positions
	var bounds := AABB(points[0],Vector3.ZERO)
	for p: Vector3 in points:
		bounds = bounds.expand(p)
	lab.preview.frame(lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0)),0.43,false)
	skin_material = lab.backend.body.material_override
	for view: String in views:
		lab.preview.view(view)
		lab.backend.body.material_override = mask_material
		lab.backend.node.hide()
		lab.backend.fiber_node.hide()
		var image: Image = await _image()
		masks[view] = Coverage.mask_pixels(image)
		if masks[view].is_empty() or masks[view].scalp.is_empty():
			printerr("No anatomical mask in ",view)
			quit(1)
			return
		if image.save_png(output.path_join("mask-"+view.to_lower()+".png"))!=OK:
			quit(1)
			return
		print("MASK ",view," scalp=",masks[view].scalp.size()," face=",masks[view].face.size())
	lab.backend.body.material_override = skin_material
	lab.backend.node.show()
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.fiber_width_menu.select(0)
	lab.fiber_color_picker.color = Color("#654321")
	lab.backend.set_fiber_color(lab.fiber_color_picker.color)
	for scenario: Dictionary in [
		{"name":"reference-96-12k","natural":false,"density":0,"fibers":2},
		{"name":"natural-96-12k","natural":true,"density":0,"fibers":2},
		{"name":"natural-192-12k","natural":true,"density":1,"fibers":2},
		{"name":"natural-384-12k","natural":true,"density":2,"fibers":2},
		{"name":"natural-192-24k","natural":true,"density":1,"fibers":4},
		{"name":"natural-192-24k-lift0","natural":true,"density":1,"fibers":4,"lift":0.0},
		{"name":"natural-192-24k-lift20","natural":true,"density":1,"fibers":4,"lift":20.0},
		{"name":"natural-192-24k-sweep100","natural":true,"density":1,"fibers":4,"sweep":100.0},
		{"name":"reference-96-24k","natural":false,"density":0,"fibers":4}
	]:
		if "--core-only" in OS.get_cmdline_user_args() and scenario.name not in ["reference-96-12k","natural-96-12k","natural-192-24k","reference-96-24k"]:
			continue
		lab.fiber_toggle.button_pressed = false
		lab.groom_start_menu.select(1 if scenario.natural else 0)
		lab.groom_start_menu.item_selected.emit(lab.groom_start_menu.selected)
		lab.groom_guide_density.select(scenario.density)
		lab.groom_front_lift.value = scenario.get("lift",10.0)
		lab.groom_sweep.value = scenario.get("sweep",55.0)
		if not lab.generate_groom():
			printerr("Generation failed ",scenario.name," ",lab.status.text)
			quit(1)
			return
		lab.fiber_count_menu.select(scenario.fibers)
		lab.fiber_toggle.button_pressed = true
		lab.hair_panel.enabled.button_pressed = true
		if not lab.backend.fiber_node.visible:
			quit(1)
			return
		for view: String in views:
			if not await _capture(scenario.name,view):
				quit(1)
				return
	var file := FileAccess.open(output.path_join("natural-groom-review.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"captures":manifest},"	"))
	file.close()
	print("NATURAL GROOM REVIEW READY ",manifest.size()," comparisons")
	quit(0)

func _image() -> Image:
	for i: int in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return lab.preview.viewport.get_texture().get_image()

func _capture(name: String, view: String) -> bool:
	lab.preview.view(view)
	var filename: String = name+"-"+view.to_lower()+".png"
	var image: Image = await _image()
	if image==null or image.save_png(output.path_join(filename))!=OK:
		return false
	var original: Material = lab.backend.fiber_node.material_override
	lab.backend.body.material_override = mask_material
	lab.backend.fiber_node.material_override = green_material
	lab.backend.node.hide()
	var diagnostic: Image = await _image()
	var metrics: Dictionary = Coverage.measure(diagnostic,masks[view])
	lab.backend.body.material_override = skin_material
	lab.backend.fiber_node.material_override = original
	if metrics.is_empty() or diagnostic.save_png(output.path_join("coverage-"+filename))!=OK:
		return false
	manifest.append({"file":filename,"guides":lab.editor.document.count(),"stats":lab.backend.fiber_stats.duplicate(true),
		"coverage":metrics,"front_lift_mm":lab.groom_front_lift.value,"sweep_percent":lab.groom_sweep.value,"camera":str(lab.preview.camera.global_transform),"dimensions":[image.get_width(),image.get_height()]})
	print("CAPTURE ",filename," guides=",lab.editor.document.count()," fibers=",lab.backend.fiber_stats.get("fibers",0)," ",metrics)
	return true
