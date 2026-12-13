extends "res://tests/human_groom_layered_studio_test.gd"
## Real Forward+ feasibility comparison. Same groom/lighting/backing/camera,
## physical width and variation; both geometries intentionally cast no shadows.
## Full source knots vs historical resampled tubes, not equal geometry quality.
const Ribbon = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_preview.gd")
const Sampling = preload("res://tools/human/groom/scalp_sampling_metrics.gd")
const Tfx = preload("res://tools/human/groom/tressfx_groom_export.gd")
const SIZE = Vector2i(798,571)
const SAMPLES: int = 60
const REPEATS: int = 2
var candidate: Node3D
var candidate_materials: Array[ShaderMaterial] = []
var reference_node: MeshInstance3D
var reference_material: ShaderMaterial
var viewport: SubViewport
var camera: Camera3D
var skin: ShaderMaterial
var bare: ShaderMaterial
var diagnostic: StandardMaterial3D
var bands: ShaderMaterial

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

func _select(mode: String, debug: bool = false) -> void:
	reference_node.visible = mode=="tube"
	candidate.visible = mode=="ribbon"
	lab.backend.body.material_override = bare if debug else skin
	reference_node.material_override = diagnostic if debug else reference_material
	for material: ShaderMaterial in candidate_materials:
		material.set_shader_parameter("debug_coverage",debug)

func _capture_ribbon_image(stem: String) -> Image:
	await _hold(8)
	var img: Image = viewport.get_texture().get_image()
	expect(img.get_size()==SIZE and img.save_png(output.path_join(stem+".png"))==OK,"Capture "+stem)
	return img

func _timing(mode: String) -> Dictionary:
	_select(mode)
	lab.preview.view("Front")
	await _hold(16)
	var rid: RID = viewport.get_viewport_rid()
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var wall: Array[float] = []
	var draws: Array[float] = []
	var primitives: Array[float] = []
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
		draws.append(float(viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
		primitives.append(float(viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
	return {"gpu_ms":_summary(gpu),"cpu_ms":_summary(cpu),"wall_ms":_summary(wall),"draws":_summary(draws),"primitives":_summary(primitives)}

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		printerr("Actual Forward+ renderer and absolute output required")
		quit(1)
		return
	var profile: int = 9
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="):
			profile = int(arg.trim_prefix("--profile="))
	var master: bool = "--master" in OS.get_cmdline_user_args()
	var expected_count: int = 98304 if master else 18432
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
	lab.profile_menu.select(profile)
	lab.length_slider.value = 0.12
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
	lab.fiber_count_menu.select(6 if master else 3)
	lab.fiber_width_menu.select(0)
	lab.fiber_lod_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	lab.backend.set_hair_shader(true)
	lab.backend.set_advanced_hair(true)
	lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2})
	lab.scalp_coverage_menu.select(4)
	lab.scalp_coverage_menu.item_selected.emit(4)
	lab.hair_lighting.apply(1,false)
	lab.backend.set_hair_occlusion(0.5)
	var source_preview = lab.backend._scalp_preview
	var sources: Dictionary = source_preview._optical_curves
	var widths: Dictionary = source_preview._optical_widths
	var pins: Dictionary = source_preview._clumped_strands.get("pin_fractions",{})
	var reference: Dictionary = lab.backend.fiber_stats.duplicate()
	var document: Dictionary = lab.identity.groom.to_dictionary()
	reference_node = lab.backend.fiber_node
	reference_material = lab.backend.advanced_hair_material
	if not expect(reference_node.mesh!=null and reference.get("fibers",0)==expected_count and reference.get("skipped_roots",-1)==0 and reference.get("surface_omitted",-1)==0 and sources.size()==expected_count and widths.size()==expected_count,"Full-source tube reference"):
		print("REFERENCE ",JSON.stringify(reference))
		quit(1)
		return
	expect(lab.backend.scalp_coverage_stats.get("active_roots",0)==expected_count and reference_material.get_shader_parameter("density_valid"),"Identical backing and optical volume")
	var source_hash: int = hash(sources)
	var width_hash: int = hash(widths)
	var built: Dictionary = Ribbon.build(sources,widths,source_preview._optical_radius,reference_material,source_preview._optical_scale,0.5,pins)
	if not expect(not built.is_empty(),"Packed original source ribbon renderer"):
		quit(1)
		return
	candidate = built.node
	candidate_materials = built.materials
	lab.backend.body.add_child(candidate)
	candidate.transform = reference_node.transform
	candidate.hide()
	reference_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var candidate_stats: Dictionary = built.duplicate()
	candidate_stats.erase("node")
	candidate_stats.erase("materials")
	# Compare actual historical vertex/index payload sizes, not driver allocations.
	var reference_payload: int = 0
	var mesh: ArrayMesh = reference_node.mesh
	for i: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(i)
		for j: int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_INDEX]:
			if arrays[j]!=null:
				reference_payload += arrays[j].to_byte_array().size() if j!=Mesh.ARRAY_COLOR else arrays[j].size()*16
	print("REFERENCE ",JSON.stringify(reference)," array_payload_bytes=",reference_payload)
	print("RIBBON ",JSON.stringify(candidate_stats))
	# TFX interchange fixture kept outside the production project.
	var export: Dictionary = {}
	if "--export-tfx" in OS.get_cmdline_user_args():
		export = Tfx.write(output.path_join("source-64.tfx"),sources,64,pins)
		expect(export.get("ok",false),"TFX interchange export")
		if export.has("ids"):
			export.erase("ids")
		print("TFX EXPORT ",JSON.stringify(export))
	viewport = lab.preview.viewport
	camera = lab.preview.camera
	lab.preview.container.stretch = false
	viewport.size = SIZE
	viewport.use_taa = false
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 2.0
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.reset_physics_interpolation()
	var fitted: PackedVector3Array = lab.backend.fitted.positions
	var bounds := AABB(fitted[0],Vector3.ZERO)
	for point: Vector3 in fitted:
		bounds = bounds.expand(point)
	lab.preview.frame(lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0)),0.43,false)
	lab.backend.node.hide()
	skin = lab.backend._skin_surface
	bare = Coverage.material()
	diagnostic = Coverage.fiber_material()
	bands = Coverage.band_material()
	var rows: Array[Dictionary] = []
	for direction: String in ["Front","Left","Back","Top"]:
		lab.preview.view(direction)
		camera.force_update_transform()
		var stem: String = direction.to_lower()
		_select("hidden",true)
		var mask_image: Image = await _capture_ribbon_image(stem+"-mask")
		var mask: Dictionary = Coverage.mask_pixels(mask_image)
		lab.backend.body.material_override = bands
		var band_image: Image = await _capture_ribbon_image(stem+"-bands")
		mask.bands = Coverage.band_masks(band_image,mask)
		var row: Dictionary = {"view":direction}
		for mode: String in ["tube","ribbon"]:
			_select(mode,false)
			await _capture_ribbon_image(stem+"-"+mode+"-shaded")
			_select(mode,true)
			var image: Image = await _capture_ribbon_image(stem+"-"+mode+"-geometry")
			var all: Dictionary = Sampling.measure(image,mask.scalp)
			var dense: Dictionary = Sampling.measure(image,mask.bands.dense_7_18mm)
			expect(not all.is_empty() and all.get("majority_fraction",0.0)>0.01,"Visible actual "+mode+" "+direction)
			row[mode] = {"all":all,"dense":dense}
		rows.append(row)
		print("VIEW ",JSON.stringify(row))
	# No image readback during timings. Native MSAA4 to avoid supersampling cost.
	viewport.scaling_3d_scale = 1.0
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(),true)
	var timings: Array[Dictionary] = []
	for repeat: int in REPEATS:
		var pair: Dictionary = {}
		var order: Array = ["hidden","tube","ribbon"] if repeat%2==0 else ["ribbon","tube","hidden"]
		for mode: String in order:
			pair[mode] = await _timing(mode)
			expect(pair[mode].gpu_ms.p50>0.0,"Actual GPU timing "+mode)
		timings.append(pair)
		print("TIMING ",JSON.stringify(pair))
	expect(hash(sources)==source_hash and hash(widths)==width_hash and lab.identity.groom.to_dictionary()==document and reference_node.mesh==mesh,"Source, authored document and reference mesh unchanged")
	var report: Dictionary = {"profile":profile,"profile_name":lab.profile_menu.get_item_text(profile),"master":master,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"size":[SIZE.x,SIZE.y],"radius_m":source_preview._optical_radius,"reference":reference,"reference_array_payload_bytes":reference_payload,"candidate":candidate_stats,"export":export,"captures":rows,"timings":timings,"checks":checks,"failures":failures}
	var file := FileAccess.open(output.path_join("ribbon-review.json"),FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify(report,"\t"))
		file.close()
	else:
		expect(false,"Report saved")
	candidate.queue_free()
	lab.queue_free()
	await process_frame
	print("Human groom GPU ribbon probe: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
