extends "res://tests/human_groom_layered_studio_test.gd"
## Paired visible/hidden fibre mesh benchmark. Root backing stays identical.
const SIZE = Vector2i(798,571)
const SAMPLES: int = 60
const REPEATS: int = 4

func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func _hold(frames: int) -> void:
	for i: int in frames:
		await _frame()

func _summary(values: Array[float]) -> Dictionary:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return {"count":sorted.size(),"p50":sorted[ceili(0.5*sorted.size())-1],"p95":sorted[ceili(0.95*sorted.size())-1],"p99":sorted[ceili(0.99*sorted.size())-1],"max":sorted[-1]}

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
		var pairs: Array[Dictionary] = []
		for repeat: int in REPEATS:
			var pair: Dictionary = {}
			# Counterbalance condition order to reduce thermal/order bias.
			for condition: int in 2:
				var visible: bool = (condition+repeat)%2==0
				node.visible = visible
				lab.preview.view("Front")
				await _hold(32 if v.use_taa else 16)
				var gpu: Array[float] = []
				var cpu: Array[float] = []
				var wall: Array[float] = []
				var draws: Array[int] = []
				var primitives: Array[int] = []
				var previous: int = Time.get_ticks_usec()
				for i: int in SAMPLES:
					lab.preview.yaw = deg_to_rad(25.0*sin(TAU*float(i)/SAMPLES))
					lab.preview._update_camera()
					await _frame()
					var now: int = Time.get_ticks_usec()
					wall.append((now-previous)/1000.0)
					previous = now
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
					cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
					draws.append(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
					primitives.append(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
				var valid: bool = true
				for t: float in gpu:
					valid = valid and is_finite(t) and t>0.0
				expect(valid and node.visible==visible,"Valid timing and visibility "+c.id)
				expect(node.mesh==mesh and lab.backend.fiber_stats==stats and lab.identity.groom.to_dictionary()==doc,"Unchanged geometry "+c.id)
				pair["visible" if visible else "hidden"] = {"gpu_ms":gpu,"cpu_ms":cpu,"wall_ms":wall,"draws":draws,"primitives":primitives,"gpu_summary":_summary(gpu),"cpu_summary":_summary(cpu),"wall_summary":_summary(wall)}
			pair["repeat"] = repeat
			pair["delta_p50_ms"] = pair.visible.gpu_summary.p50-pair.hidden.gpu_summary.p50
			expect(pair.visible.primitives.max()>pair.hidden.primitives.max(),"Visible primitives exceed hidden "+c.id)
			pairs.append(pair)
			print("PAIRED ",JSON.stringify({"id":c.id,"repeat":repeat,"visible":pair.visible.gpu_summary,"hidden":pair.hidden.gpu_summary,"delta_p50_ms":pair.delta_p50_ms}))
		rows.append({"id":c.id,"scale":v.scaling_3d_scale,"msaa":v.msaa_3d,"taa":v.use_taa,"pairs":pairs})
	node.show()
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var file := FileAccess.open(output.path_join("cost-review.json"),FileAccess.WRITE)
	if expect(file!=null,"Manifest"):
		file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"output":[SIZE.x,SIZE.y],"vsync":DisplayServer.window_get_vsync_mode(),"max_fps":Engine.max_fps,"stats":stats,"samples":SAMPLES,"repeats":REPEATS,"cases":rows},"\t"))
		file.close()
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom cost: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
