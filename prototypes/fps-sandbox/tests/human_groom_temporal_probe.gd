extends "res://tests/human_groom_layered_studio_test.gd"
## Fixed master mesh. Separate image readback and shaded timing passes.
const SIZE = Vector2i(798,571)
const PAN_FRAMES: int = 16
const STEP_PX: float = 0.25
const ORBIT_FRAMES: int = 24

func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func _hold(frames: int) -> void:
	for i: int in frames:
		await _frame()

func _summary(values: Array[float]) -> Dictionary:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return {"count":sorted.size(),"p50":sorted[ceili(0.5*sorted.size())-1],"p95":sorted[ceili(0.95*sorted.size())-1],"max":sorted[-1]}

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		printerr("Actual Forward+ renderer and absolute output required")
		quit(1)
		return
	root.size = Vector2i(1600,1000)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Studio ready"):
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.START)
	lab.groom_start_menu.select(1)
	lab.groom_start_menu.item_selected.emit(1)
	lab.groom_guide_density.select(1)
	lab.groom_hairline_flow.value = 50
	if not expect(lab.generate_groom(),"Natural groom"):
		quit(1)
		return
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.micro_strength.value = 50
	lab.micro_flyaway.value = 35
	lab.fiber_count_menu.select(5 if "--half" in OS.get_cmdline_user_args() else 6)
	lab.fiber_width_menu.select(0)
	lab.fiber_filter_menu.select(2)
	lab.fiber_lod_menu.select(7)
	lab.fiber_toggle.button_pressed = true
	lab.backend.set_hair_shader(true)
	lab.backend.set_advanced_hair(true)
	lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2})
	lab.scalp_coverage_menu.select(4)
	lab.scalp_coverage_menu.item_selected.emit(4)
	lab.hair_lighting.apply(1,false)
	lab.backend.set_hair_occlusion(0.5)
	lab.coherent_core_toggle.button_pressed = true
	var stats: Dictionary = lab.backend.fiber_stats.duplicate()
	var node: MeshInstance3D = lab.backend.fiber_node
	var mesh: ArrayMesh = node.mesh
	var doc: Dictionary = lab.identity.groom.to_dictionary()
	if not expect(mesh!=null and stats.get("layered_core_fibers",0)>0 and stats.skipped_roots==0,"Mode 7 mesh"):
		quit(1)
		return

	var v: SubViewport = lab.preview.viewport
	var camera: Camera3D = lab.preview.camera
	lab.preview.container.stretch = false
	v.size = SIZE
	var points: PackedVector3Array = lab.backend.fitted.positions
	var bounds := AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:
		bounds = bounds.expand(point)
	var center: Vector3 = lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0))
	lab.preview.frame(center,0.43,false)
	lab.preview.view("Front")
	lab.backend.node.hide()
	var rid: RID = v.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var cases: Array[Dictionary] = [
		{"id":"native-msaa4","mode":0},
		{"id":"spatial150","mode":1},
		{"id":"spatial200","mode":2},
		{"id":"native-taa","mode":3}]
	var rows: Array[Dictionary] = []
	for c: Dictionary in cases:
		lab.fiber_filter_menu.select(c.mode)
		lab.fiber_filter_menu.item_selected.emit(c.mode)
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 0.34
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		camera.h_offset = 0.0
		lab.preview.view("Front")
		# A fixed ROI of the upper frontal shaft region, away from face and background.
		var roi := Rect2i(326,105,146,52)
		var probe: Vector3 = center
		var p0: Vector2 = camera.unproject_position(probe)
		camera.h_offset = STEP_PX*camera.size/float(SIZE.y)
		var shift: float = camera.unproject_position(probe).x-p0.x
		expect(absf(absf(shift)-STEP_PX)<0.002,"Camera displacement calibrated "+c.id)
		camera.h_offset = 0.0
		await _hold(24 if v.use_taa else 8)
		var files: Array[String] = []
		for step: int in PAN_FRAMES:
			camera.h_offset = float(step)*STEP_PX*camera.size/float(SIZE.y)
			await _frame()
			var img: Image = v.get_texture().get_image()
			var filename: String = "%s-pan-%02d.png"%[c.id,step]
			expect(img.get_size()==SIZE and img.save_png(output.path_join(filename))==OK,"Pan image "+filename)
			files.append(filename)
		# Same final pose with progressively converging history.
		var holds: Array[Dictionary] = []
		for count: int in [1,3,8,12]:
			await _hold(count)
			var total: int = count if holds.is_empty() else holds[-1].frames+count
			var img: Image = v.get_texture().get_image()
			var filename: String = "%s-hold-%02d.png"%[c.id,total]
			expect(img.save_png(output.path_join(filename))==OK,"Hold image "+filename)
			holds.append({"frames":total,"file":filename})
		# Separate shaded pass: perspective orbit, no image readback or PNG writes.
		camera.h_offset = 0.0
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		lab.preview.view("Front")
		await _hold(24 if v.use_taa else 8)
		var gpu: Array[float] = []
		var cpu: Array[float] = []
		var wall: Array[float] = []
		var previous: int = Time.get_ticks_usec()
		var orbit: Array[float] = []
		for i: int in ORBIT_FRAMES:
			var angle: float = 12.0*sin(TAU*float(i)/ORBIT_FRAMES)
			lab.preview.yaw = deg_to_rad(angle)
			lab.preview._update_camera()
			await _frame()
			var now: int = Time.get_ticks_usec()
			wall.append((now-previous)/1000.0)
			previous = now
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
			orbit.append(angle)
		var gpu_valid: bool = true
		for t: float in gpu:
			gpu_valid = gpu_valid and is_finite(t) and t>0.0
		expect(gpu_valid,"Positive GPU timestamps "+c.id)
		expect(node.mesh==mesh and lab.backend.fiber_stats==stats and lab.identity.groom.to_dictionary()==doc,"Mesh and authoring unchanged "+c.id)
		var row: Dictionary = {"id":c.id,"scale":v.scaling_3d_scale,"msaa_enum":v.msaa_3d,"taa":v.use_taa,"roi":[roi.position.x,roi.position.y,roi.size.x,roi.size.y],"shift_px":shift,"pan_files":files,"holds":holds,"orbit_deg":orbit,"gpu_ms":gpu,"cpu_ms":cpu,"wall_ms":wall,"gpu_summary":_summary(gpu),"cpu_summary":_summary(cpu),"wall_summary":_summary(wall)}
		rows.append(row)
		print("TEMPORAL ",JSON.stringify({"id":c.id,"shift_px":shift,"gpu":row.gpu_summary,"cpu":row.cpu_summary,"wall":row.wall_summary}))
	RenderingServer.viewport_set_measure_render_time(rid,false)
	lab.fiber_filter.enable(v,2,RenderingServer.get_current_rendering_method())
	var file := FileAccess.open(output.path_join("temporal-review.json"),FileAccess.WRITE)
	if expect(file!=null,"Manifest"):
		file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"output":[SIZE.x,SIZE.y],"vsync":DisplayServer.window_get_vsync_mode(),"max_fps":Engine.max_fps,"stats":stats,"cases":rows},"\t"))
		file.close()
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom temporal: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
