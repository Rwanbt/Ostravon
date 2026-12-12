extends "res://tests/human_groom_layered_studio_test.gd"
## Fixed mesh, matched camera poses. Separate shaded and labelled passes.
const SIZE = Vector2i(798,571)
const STEP_DEG: int = 5
const KEY_DEG: int = 30
const POSE_FRAMES: int = 3
const END_DEG: int = 180

func _frame() -> void:
	await process_frame
	RenderingServer.force_draw(false,1.0/60.0)
	RenderingServer.force_sync()

func _hold(frames: int) -> void:
	for i: int in frames:
		await _frame()

func _pose(degrees: int) -> void:
	lab.preview.yaw = deg_to_rad(float(degrees))
	lab.preview.pitch = 0.0
	lab.preview._update_camera()
	lab.preview.camera.force_update_transform()
	RenderingServer.force_sync()

func _save(name: String) -> String:
	var img: Image = lab.preview.viewport.get_texture().get_image()
	var filename: String = name+".png"
	expect(img.get_size()==SIZE and img.save_png(output.path_join(filename))==OK,"Capture "+filename)
	return filename

func _filter(mode: int) -> void:
	lab.fiber_filter_menu.select(mode)
	lab.fiber_filter_menu.item_selected.emit(mode)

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
	lab.fiber_count_menu.select(3 if "--small" in OS.get_cmdline_user_args() else (5 if "--half" in OS.get_cmdline_user_args() else 6))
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
	# The game interpolates physics transforms; this probe submits discrete poses.
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.reset_physics_interpolation()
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
	var expected_count: int = 18432 if "--small" in OS.get_cmdline_user_args() else (49152 if "--half" in OS.get_cmdline_user_args() else 98304)
	if not expect(stats.fibers==expected_count and stats.layered_core_fibers+stats.layered_tube_fibers==expected_count and stats.surface_omitted==0 and stats.vertices<=stats.max_vertices,"Exact source partition and budget"):
		quit(1)
		return
	var surface: int = stats.layered_core_surface
	var core: ShaderMaterial = mesh.surface_get_material(surface)
	var skin: ShaderMaterial = lab.backend._skin_surface
	var environment: Environment = lab.hair_lighting._environment
	var background: Color = environment.background_color
	var body_label := StandardMaterial3D.new()
	body_label.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body_label.albedo_color = Color.BLUE
	var fiber_label: StandardMaterial3D = Coverage.fiber_material()
	var cases: Array[Dictionary] = [
		{"id":"native-msaa4","mode":0},
		{"id":"spatial150","mode":1},
		{"id":"spatial200","mode":2},
		{"id":"native-taa","mode":3}]
	var rows: Array[Dictionary] = []
	# Disable automatic drawing only in this standalone process.
	RenderingServer.render_loop_enabled = false
	# Body-only spatial reference. Blue body, black background, no root backing.
	_filter(2)
	environment.background_color = Color.BLACK
	lab.backend.body.material_override = body_label
	node.hide()
	var bare: Dictionary = {}
	for angle: int in range(0,END_DEG+1,KEY_DEG):
		_pose(angle)
		await _hold(8)
		bare[str(angle)] = _save("bare-%03d"%angle)
	node.show()
	lab.backend.body.material_override = skin
	environment.background_color = background
	for c: Dictionary in cases:
		var row: Dictionary = {"id":c.id,"passes":{}}
		for pass_name: String in ["shaded","label"]:
			if pass_name=="label":
				environment.background_color = Color.BLACK
				lab.backend.body.material_override = body_label
				core.set_shader_parameter("debug_coverage",true)
				for i: int in mesh.get_surface_count():
					if i!=surface:
						node.set_surface_override_material(i,fiber_label)
			_filter(c.mode)
			row.scale = v.scaling_3d_scale
			row.msaa = v.msaa_3d
			row.taa = v.use_taa
			var settle: int = 96 if v.use_taa else 8
			var static_files: Dictionary = {}
			# Independent stationary reference at each exact sampled pose.
			for angle: int in range(0,END_DEG+1,KEY_DEG):
				_pose(angle)
				await _hold(settle)
				static_files[str(angle)] = _save("%s-%s-static-%03d"%[c.id,pass_name,angle])
			await _hold(32)
			var repeat: String = _save("%s-%s-static-repeat-180"%[c.id,pass_name])
			_pose(0)
			await _hold(settle)
			var moving: Dictionary = {}
			for angle: int in range(0,END_DEG+1,STEP_DEG):
				_pose(angle)
				# Three draws per step; single-draw readback was not reliably pose-aligned.
				await _hold(POSE_FRAMES)
				if angle%KEY_DEG==0:
					moving[str(angle)] = _save("%s-%s-moving-%03d"%[c.id,pass_name,angle])
			var holds: Dictionary = {}
			var total: int = 0
			for n: int in [1,3,8,20]:
				await _hold(n)
				total += n
				holds[str(total)] = _save("%s-%s-hold-%02d"%[c.id,pass_name,total])
			row.passes[pass_name] = {"static":static_files,"moving":moving,"holds":holds,"static_repeat_180":repeat,"settle_frames":settle}
			if pass_name=="label":
				core.set_shader_parameter("debug_coverage",false)
				for i: int in mesh.get_surface_count():
					node.set_surface_override_material(i,null)
				lab.backend._sync_fiber_material()
				lab.backend.body.material_override = skin
				environment.background_color = background
			expect(node.mesh==mesh and lab.backend.fiber_stats==stats and lab.identity.groom.to_dictionary()==doc,"Fixed geometry and authored data "+c.id+" "+pass_name)
		rows.append(row)
		print("SILHOUETTE ",c.id," captured")
	_filter(2)
	RenderingServer.render_loop_enabled = true
	var file := FileAccess.open(output.path_join("silhouette-review.json"),FileAccess.WRITE)
	if expect(file!=null,"Manifest"):
		file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"output":[SIZE.x,SIZE.y],"stats":stats,"step_deg":STEP_DEG,"pose_frames":POSE_FRAMES,"manual_draw":true,"camera_physics_interpolation":false,"key_deg":KEY_DEG,"end_deg":END_DEG,"distance_m":lab.preview.distance,"fov_deg":camera.fov,"bare":bare,"cases":rows},"\t"))
		file.close()
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom silhouette: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
