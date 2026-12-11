extends SceneTree
## Controlled orthographic subpixel pan; same mesh/light/viewport for every mode.
## Images are analyzed offline after motion compensation, not screenshots of UI.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const Filter = preload("res://labs/character_lab/groom_studio_preview/studio_fiber_filter.gd")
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
	lab.fiber_count_menu.select(4)
	lab.fiber_width_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	lab.hair_panel.enabled.button_pressed = true
	lab.backend.set_fiber_color(Color("#654321"))
	if not lab.backend.fiber_node.visible:
		quit(1)
		return
	var mesh: Mesh = lab.backend.fiber_node.mesh
	var document: Dictionary = lab.identity.groom.to_dictionary()
	var viewport: SubViewport = lab.preview.viewport
	var camera: Camera3D = lab.preview.camera
	var points: PackedVector3Array = lab.backend.fitted.positions
	var bounds := AABB(points[0],Vector3.ZERO)
	for p: Vector3 in points:
		bounds = bounds.expand(p)
	lab.preview.frame(lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0)),0.43,false)
	lab.preview.view("Front")
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.34
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(),true)
	for view: String in ["Front","Top"]:
		lab.preview.view(view)
		for mode: int in [0,1,2,3]:
			if not Filter.supported(mode,RenderingServer.get_current_rendering_method()):
				continue
			lab.fiber_filter_menu.select(mode)
			lab.fiber_filter_menu.item_selected.emit(mode)
			camera.h_offset = 0.0
			for i: int in 24:
				await _frame()
			var dims: Vector2i = viewport.size
			var projected: Vector2 = camera.unproject_position(lab.backend.body.to_global(bounds.get_center()))
			var roi := Rect2i(Vector2i(projected)-Vector2i(145,100),Vector2i(290,200))
			roi = roi.intersection(Rect2i(Vector2i.ZERO,dims))
			var gpu: Array[float] = []
			var cpu: Array[float] = []
			for step: int in 20:
				var offset: float = float(step)*0.25
				camera.h_offset = offset*camera.size/float(dims.y)
				await _frame()
				var image: Image = viewport.get_texture().get_image()
				var filename: String = "%s-%d-%02d.png"%[view.to_lower(),mode,step]
				if image==null or image.save_png(output.path_join(filename))!=OK:
					quit(1)
					return
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport.get_viewport_rid()))
				cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport.get_viewport_rid()))
			for i: int in 32:
				await _frame()
			var settled: Image = viewport.get_texture().get_image()
			if settled==null or settled.save_png(output.path_join("%s-%d-settled.png"%[view.to_lower(),mode]))!=OK:
				quit(1)
				return
			if mesh!=lab.backend.fiber_node.mesh or document!=lab.identity.groom.to_dictionary():
				printerr("Filter unexpectedly changed mesh/document")
				quit(1)
				return
			gpu.sort()
			cpu.sort()
			var result: Dictionary = {"view":view,"mode":mode,"dimensions":[dims.x,dims.y],"roi":[roi.position.x,roi.position.y,roi.size.x,roi.size.y],"step_px":0.25,
				"frames":20,"gpu_ms_p50":gpu[gpu.size()/2],"gpu_ms_p95":gpu[18],"cpu_ms_p50":cpu[cpu.size()/2],"scale":viewport.scaling_3d_scale,"taa":viewport.use_taa,"msaa":viewport.msaa_3d}
			records.append(result)
			print("FILTER ",JSON.stringify(result))
		camera.h_offset = 0.0
	var file := FileAccess.open(output.path_join("filter-review.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"geometry":lab.backend.fiber_stats,"records":records},"\t"))
	file.close()
	quit(0)

func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw
