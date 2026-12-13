extends "res://tests/human_groom_layered_studio_test.gd"
const Metrics = preload("res://tools/human/groom/scalp_sampling_metrics.gd")
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
const Oracle = preload("res://tools/human/groom/export_groom_oracle.gd")
const SIZE = Vector2i(798,571)
var v: SubViewport
var materials: Array[ShaderMaterial] = []

func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func _image_for(stem: String) -> Image:
	for i: int in 8:
		await _frame()
	var img: Image = v.get_texture().get_image()
	expect(img.get_size()==SIZE and img.save_png(output.path_join(stem+".png"))==OK,"Capture "+stem)
	return img

func _summary(values: Array[float]) -> Dictionary:
	values.sort()
	return {"count":values.size(),"p50":values[ceili(0.5*values.size())-1],"p95":values[ceili(0.95*values.size())-1],"max":values[-1]}

func _time_render(visible: bool) -> Dictionary:
	lab.backend.fiber_node.visible = visible
	lab.preview.view("Front")
	for i: int in 16:
		await _frame()
	var rid: RID = v.get_viewport_rid()
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	for i: int in 60:
		lab.preview.yaw = deg_to_rad(25.0*sin(TAU*float(i)/60.0))
		lab.preview._update_camera()
		await _frame()
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	return {"gpu_ms":_summary(gpu),"cpu_ms":_summary(cpu),"primitives":v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)}

func _compare_lods(before: Dictionary, token: int) -> void:
	var backend = lab.backend
	var full_bounds: AABB = backend._ribbon_metrics.bounds
	var target: Vector3 = lab.preview.target
	var count: int = backend.fiber_stats.fibers
	v.scaling_3d_scale = 1.0
	RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	var rows: Array[Dictionary] = []
	for distance: float in [0.43,0.95,2.1]:
		lab.preview.frame(target,distance,true)
		lab.preview.camera.force_update_transform()
		var px: float = Lod.projected_diameter_px(full_bounds,backend.body.global_transform,lab.preview.camera)
		var level: int = Lod.choose_level(px)
		var modes: Array[int] = [11]
		if level!=0:
			modes.append(11+level)
		var row: Dictionary = {"distance_m":distance,"projected_bounds_px":px,"chosen_level":level,"modes":[]}
		for mode: int in modes:
			var start: int = Time.get_ticks_usec()
			lab.fiber_lod_menu.select(mode)
			lab.fiber_lod_menu.item_selected.emit(mode)
			var switch_ms: float = (Time.get_ticks_usec()-start)/1000.0
			var stats: Dictionary = backend.fiber_stats.duplicate(true)
			var expected: int = count if mode==11 else (count/2 if mode==12 else count/4)
			if not expect(lab.fiber_lod_menu.get_selected_id()==mode and stats.get("fibers",0)==expected and backend._ribbon_source_token==token and backend.fiber_node.mesh==null,"LOD render count and source token"):
				quit(1)
				return
			lab.preview.view("Front")
			await _image_for("distance-%d-mode-%d"%[roundi(distance*100),mode])
			var timing: Dictionary = await _time_render(true)
			row.modes.append({"mode":mode,"switch_ms":switch_ms,"stats":stats,"timing":timing})
		rows.append(row)
		print("LOD SCREEN ",JSON.stringify(row))
	expect(rows[0].chosen_level==0 and rows[1].chosen_level==1 and rows[2].chosen_level==2,"Three distinct projected LOD regions")
	expect(lab.identity.groom.to_dictionary()==before and backend._ribbon_source_token==token,"Source document and token retained across all screen sizes")
	var file := FileAccess.open(output.path_join("lod-screen-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify({"rows":rows,"size":[SIZE.x,SIZE.y],"adapter":RenderingServer.get_video_adapter_name(),"checks":checks,"failures":failures,"scope":"Native MSAA4 viewport timing, manual mode switches, no automatic runtime LOD qualification"},"\t"))
		file.close()
	print("Human groom GPU LOD screen: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _compare_cached_lods(before: Dictionary, token: int) -> void:
	var backend = lab.backend
	var bounds: AABB = backend._ribbon_metrics.bounds
	var target: Vector3 = lab.preview.target
	var count: int = backend.fiber_stats.fibers
	expect(not backend.switch_prebuilt_ribbon_lod(2),"Strict cold miss never builds")
	var prewarm: Dictionary = backend.prewarm_ribbon_lods()
	if not expect(not prewarm.is_empty() and prewarm.get("cached_levels",[]).size()==3,"All three LODs prebuilt"):
		quit(1)
		return
	print("LOD PREWARM ",JSON.stringify(prewarm))
	var nodes: Dictionary = {}
	var switches: Array[float] = []
	var frame_wall: Array[float] = []
	# First render each resident level before timing switches; first-draw
	# pipeline setup can differ from already-rendered cached transitions.
	for level: int in [1,2,0]:
		expect(backend.switch_prebuilt_ribbon_lod(level),"Resident level first draw")
		for i: int in 8:
			await _frame()
	for repeat: int in 4:
		for mode: int in [12,13,11]:
			var started: int = Time.get_ticks_usec()
			lab.fiber_lod_menu.select(mode)
			lab.fiber_lod_menu.item_selected.emit(mode)
			switches.append((Time.get_ticks_usec()-started)/1000.0)
			var id: int = backend._ribbon_node.get_instance_id()
			expect(not nodes.has(mode) or nodes[mode]==id,"Cached node identity stable")
			nodes[mode] = id
			expect(backend.fiber_stats.get("ribbon_cache_hit",false) and backend._ribbon_source_token==token and backend.fiber_stats.get("ribbon_build_ms",-1)==0 and backend.fiber_stats.get("ribbon_lod_select_ms",-1)==0,"No CPU rebuild during cached transition")
			var visible: int = 0
			for child: Node in backend.fiber_node.get_children():
				if child is Node3D and child.visible:
					visible += 1
			expect(visible==1,"Exactly one visible cached ribbon representation")
			expect(backend.fiber_stats.get("ribbon_fast_switch",false),"UI uses strict resident path")
			await _frame()
			frame_wall.append((Time.get_ticks_usec()-started)/1000.0)
	print("LOD WARM SWITCH ",JSON.stringify(_summary(switches)))
	v.scaling_3d_scale = 1.0
	RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	var rows: Array[Dictionary] = []
	for distance: float in [0.95,2.1]:
		lab.preview.frame(target,distance,true)
		lab.preview.camera.force_update_transform()
		var px: float = Lod.projected_diameter_px(bounds,backend.body.global_transform,lab.preview.camera)
		var level: int = Lod.choose_level(px)
		var row: Dictionary = {"distance_m":distance,"projected_bounds_px":px,"chosen_level":level,"conditions":[]}
		if not expect(level>0,"Projected reduced LOD"):
			quit(1)
			return
		for condition: String in ["reference","reduced","volume"]:
			var mode: int = 11 if condition=="reference" else 11+level
			backend.set_ribbon_lod_coverage(false)
			lab.fiber_lod_menu.select(mode)
			lab.fiber_lod_menu.item_selected.emit(mode)
			if condition=="volume":
				if not expect(backend.set_ribbon_lod_coverage(true) and is_instance_valid(backend._ribbon_coverage.get("node")) and backend._ribbon_coverage.node.visible,"Complementary volume active"):
					quit(1)
					return
			var stats: Dictionary = backend.fiber_stats.duplicate(true)
			var expected_count: int = count if mode==11 else (count/2 if mode==12 else count/4)
			expect(stats.fibers==expected_count and backend._ribbon_source_token==token,"Same source and expected visible fibers")
			for view_name: String in ["Front","Left"]:
				lab.preview.view(view_name)
				lab.preview.camera.force_update_transform()
				var stem: String = "%d-%s-"%[roundi(distance*100),view_name.to_lower()]
				if condition=="reference":
					backend.fiber_node.hide()
					await _image_for(stem+"bare")
					backend.fiber_node.show()
				await _image_for(stem+condition)
			var timing: Dictionary = await _time_render(true)
			row.conditions.append({"condition":condition,"mode":mode,"fibers":stats.fibers,"triangles":stats.triangles,"timing":timing})
		rows.append(row)
		print("LOD CACHE VIEW ",JSON.stringify(row))
	backend.set_ribbon_lod_coverage(false)
	lab.fiber_lod_menu.select(11)
	lab.fiber_lod_menu.item_selected.emit(11)
	expect(lab.identity.groom.to_dictionary()==before and backend._ribbon_source_token==token and backend._ribbon_node.get_instance_id()==nodes[11],"Source and prebuilt reference unchanged")
	var file := FileAccess.open(output.path_join("lod-cache-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify({"prewarm_ms":prewarm.prewarm_ms,"raw_bytes":prewarm.cache_bytes,"switch_ms":_summary(switches),"switch_frame_wall_ms":_summary(frame_wall),"rows":rows,"size":[SIZE.x,SIZE.y],"adapter":RenderingServer.get_video_adapter_name(),"checks":checks,"failures":failures},"\t"))
		file.close()
	print("Human groom GPU LOD cache: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var cpu_only: bool = "--cpu" in args or (args.is_empty() and DisplayServer.get_name()=="headless")
	var master: bool = "--master" in args
	var coils: bool = "--coils" in args or "--compact" in args
	var requested_mode: int = 15 if "--compact" in args else 14 if coils else 11
	var count: int = 98304 if master else (3072 if cpu_only else 18432)
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not cpu_only and (DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK):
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
	var profile: int = 9
	for arg: String in args:
		if arg.begins_with("--profile="):
			profile = int(arg.trim_prefix("--profile="))
	lab.profile_menu.select(profile)
	var length_m: float = 0.12
	for arg: String in args:
		if arg.begins_with("--length="):
			length_m = float(arg.trim_prefix("--length="))
	lab.length_slider.value = length_m
	for arg: String in args:
		if arg.begins_with("--part="):
			lab.groom_part_position.value = float(arg.trim_prefix("--part="))*100.0
		elif arg.begins_with("--part-strength="):
			lab.groom_part_strength.value = float(arg.trim_prefix("--part-strength="))*100.0
		elif arg.begins_with("--crown-preserve="):
			lab.groom_part_crown_preserve.value = float(arg.trim_prefix("--crown-preserve="))*100.0
		elif arg.begins_with("--hairline-flow="):
			lab.groom_hairline_flow.value = float(arg.trim_prefix("--hairline-flow="))*100.0
		elif arg.begins_with("--lift-mm="):
			lab.groom_front_lift.value = float(arg.trim_prefix("--lift-mm="))
		elif arg.begins_with("--sweep="):
			lab.groom_sweep.value = float(arg.trim_prefix("--sweep="))*100.0
	if not expect(lab.generate_groom(),"Natural groom"):
		quit(1)
		return
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	for arg: String in args:
		if arg.begins_with("--bias="):
			lab.hairline_density_menu.select(lab.hairline_density_menu.get_item_index(roundi(float(arg.trim_prefix("--bias="))*100.0)))
		elif arg.begins_with("--front-band="):
			lab.front_band_menu.select(lab.front_band_menu.get_item_index(roundi(float(arg.trim_prefix("--front-band="))*100.0)))
		elif arg.begins_with("--hairline-irregularity="):
			lab.hairline_irregularity_menu.select(lab.hairline_irregularity_menu.get_item_index(roundi(float(arg.trim_prefix("--hairline-irregularity="))*100.0)))
		elif arg.begins_with("--front-volume="):
			lab.front_volume_menu.select(lab.front_volume_menu.get_item_index(roundi(float(arg.trim_prefix("--front-volume="))*100.0)))
	lab.micro_strength.value = 50
	lab.micro_flyaway.value = 35
	lab.fiber_count_menu.select(6 if master else (0 if cpu_only else 3))
	lab.fiber_width_menu.select(0)
	lab.fiber_filter_menu.select(2)
	lab.fiber_lod_menu.select(requested_mode)
	var before: Dictionary = lab.identity.groom.to_dictionary()
	var start: int = Time.get_ticks_usec()
	lab.fiber_toggle.button_pressed = true
	var cold_ms: float = (Time.get_ticks_usec()-start)/1000.0
	var backend = lab.backend
	var stats: Dictionary = backend.fiber_stats.duplicate(true)
	var container: MeshInstance3D = backend.fiber_node
	var ribbon: Node3D = backend._ribbon_node
	var token: int = backend._ribbon_source_token
	var source: Dictionary = backend._scalp_preview.source_data(token)
	print("STUDIO RIBBON cold_ms=",cold_ms," stats=",JSON.stringify(stats))
	if not expect(lab.fiber_lod_menu.get_selected_id()==requested_mode and is_instance_valid(ribbon) and container.visible and container.mesh==null and stats.get("fibers",0)==count and stats.get("surface_omitted",-1)==0 and stats.get("surface_mesh_ms",-1.0)==0.0 and source.get("curves",{}).size()==count and backend._scalp_preview._last_mesh==null,"Direct GPU path, zero CPU tube mesh and complete sources"):
		quit(1)
		return
	expect(lab.identity.groom.to_dictionary()==before,"Author document unchanged")
	materials.assign(backend._ribbon_materials)
	var points: int = 0
	for curve: PackedVector3Array in source.curves.values():
		points += curve.size()
	expect(stats.ribbon_source_points==points and stats.triangles==2*(points-count) and stats.vertices==2*points,"Exact topology and source point accounting")
	expect(lab.hair_panel._ribbon_mode,"Studio material UI follows GPU renderer")
	backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2})
	lab.scalp_coverage_menu.select(4)
	lab.scalp_coverage_menu.item_selected.emit(4)
	lab.hair_lighting.apply(1,false)
	backend.set_hair_occlusion(0.5)
	var optical: Dictionary = backend._optical_status.duplicate()
	var backing_roots: int = backend.scalp_coverage_stats.get("active_roots",0)
	print("STUDIO RIBBON optical=",JSON.stringify(optical)," backing=",backing_roots)
	expect(backing_roots==count and optical.get("strands",0)==count,"Full backing and optical volume without mesh")
	for m: ShaderMaterial in materials:
		expect(m.get_shader_parameter("color")==Color("#654321") and m.get_shader_parameter("density_valid")==true and m.get_shader_parameter("density_volume")!=null,"GPU material synchronized without rebuild")
	start = Time.get_ticks_usec()
	lab.fiber_lod_menu.item_selected.emit(requested_mode)
	var warm_ms: float = (Time.get_ticks_usec()-start)/1000.0
	expect(backend._ribbon_node==ribbon and backend._ribbon_source_token==token and backend.fiber_stats.get("ribbon_cache_hit",false),"Warm exact rebuild reuses renderer and source")
	print("STUDIO RIBBON warm_ms=",warm_ms)
	if coils:
		expect(stats.get("coil_accepted",0)==count and stats.get("coil_rejected",-1)==0 and stats.get("coil_protected",-1)==0,"All eligible coil source curves regenerated")
		expect(stats.get("coil_max_length_error_m",INF)<0.000002 and stats.get("coil_max_edge_error_m",INF)<0.0000005,"Regenerated physical length preserved")
	if cpu_only:
		if not coils:
			var shadow_supported: bool = RenderingServer.get_current_rendering_method()=="forward_plus"
			expect(not backend._ribbon_shadows_enabled,"Opaque ribbon shadow default off")
			if shadow_supported:
				expect(backend.set_ribbon_shadows(true),"Explicit shadow enable")
				for child: Node in ribbon.get_children():
					expect(child.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,"Shadow flag applied without rebuild")
			expect(not backend.switch_prebuilt_ribbon_lod(2),"No build on unprepared level")
			var prepared: Dictionary = backend.prewarm_ribbon_lods()
			expect(not prepared.is_empty() and prepared.get("cached_levels",[]).size()==3,"Prewarm three representations in Studio")
			for mode: int in [12,13,11]:
				lab.fiber_lod_menu.select(mode)
				lab.fiber_lod_menu.item_selected.emit(mode)
				var expected_count: int = count if mode==11 else (count/2 if mode==12 else count/4)
				expect(lab.fiber_lod_menu.get_selected_id()==mode and container.mesh==null and backend._ribbon_source_token==token and backend.fiber_stats.get("fibers",0)==expected_count,"Manual LOD preserves token and source count")
				expect(backend.scalp_coverage_stats.get("active_roots",0)==count and backend._optical_status.get("strands",0)==count,"LOD retains full optical source")
				expect(backend._scalp_preview.source_data(token).curves==source.curves,"LOD source immutable")
				expect(backend.fiber_stats.get("ribbon_cache_hit",false) and backend.fiber_stats.get("ribbon_build_ms",-1)==0,"Prebuilt node reused")
				expect(backend.fiber_stats.get("ribbon_fast_switch",false),"Manual menu uses resident fast path")
				if shadow_supported:
					for child: Node in backend._ribbon_node.get_children():
						expect(child.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,"Shadow flag follows cached activation")
			expect(backend.set_ribbon_shadows(false),"Explicit shadow disable")
			for child: Node in backend._ribbon_node.get_children():
				expect(child.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Shadow flag restored")
			lab.fiber_lod_menu.select(14)
			lab.fiber_lod_menu.item_selected.emit(14)
			var regenerated: Dictionary = backend._scalp_preview.source_data(backend._ribbon_source_token)
			expect(lab.fiber_lod_menu.get_selected_id()==14 and backend.fiber_stats.get("coil_accepted",0)==count and regenerated.curves.size()==count,"Independent coil Studio mode")
			expect(backend._ribbon_source_token!=token and regenerated.width_scales==source.width_scales and regenerated.parents==source.parents,"Coil publication retains identities and widths")
			var identical_roots: bool = true
			for id: int in source.curves:
				if regenerated.curves[id][0]!=source.curves[id][0] or regenerated.curves[id][1]!=source.curves[id][1]:
					identical_roots = false
					break
			expect(identical_roots and regenerated.curves!=source.curves,"Independent coils retain exact first edge, shape changes")
			var old_coils: Dictionary = regenerated
			var old_token: int = backend._ribbon_source_token
			lab.fiber_lod_menu.select(15)
			lab.fiber_lod_menu.item_selected.emit(15)
			var compact: Dictionary = backend._scalp_preview.source_data(backend._ribbon_source_token)
			expect(lab.fiber_lod_menu.get_selected_id()==15 and backend.fiber_stats.get("coil_compact",false) and backend.fiber_stats.get("coil_accepted",0)==count and compact.curves.size()==count,"Compact independent mode published")
			expect(backend._ribbon_source_token!=old_token and compact.width_scales==source.width_scales and compact.parents==source.parents and compact.curves!=old_coils.curves,"Compact exact source identity and cache separation")
			var compact_roots: bool = true
			for id: int in source.curves:
				if compact.curves[id][0]!=source.curves[id][0] or compact.curves[id][1]!=source.curves[id][1]:
					compact_roots = false
					break
			expect(compact_roots and lab.identity.groom.to_dictionary()==before,"Compact mode preserves exact first edges and document")
		lab.fiber_lod_menu.select(0)
		lab.fiber_lod_menu.item_selected.emit(0)
		expect(container.mesh!=null and backend._ribbon_node==null and not lab.hair_panel._ribbon_mode,"Return to historical reference")
		lab.fiber_lod_menu.select(11)
		lab.fiber_lod_menu.item_selected.emit(11)
		expect(container.mesh==null and is_instance_valid(backend._ribbon_node),"Switch back to direct GPU")
		lab.fiber_toggle.button_pressed = false
		expect(not container.visible and backend._ribbon_node==null,"Disable releases GPU renderer")
		print("Human groom GPU ribbon Studio: %d passed, %d failed"%[checks-failures,failures])
		quit(0 if failures==0 else 1)
		return
	v = lab.preview.viewport
	lab.preview.container.stretch = false
	v.size = SIZE
	v.use_taa = false
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	v.scaling_3d_scale = 2.0
	v.msaa_3d = Viewport.MSAA_4X
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	lab.preview.camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	lab.preview.camera.reset_physics_interpolation()
	var fitted: PackedVector3Array = backend.fitted.positions
	var bounds := AABB(fitted[0],Vector3.ZERO)
	for point: Vector3 in fitted:
		bounds = bounds.expand(point)
	lab.preview.frame(backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0)),0.43,false)
	backend.node.hide()
	if "--p1-review" in args:
		await _p1_review(before,token,profile,requested_mode,length_m,cold_ms,stats,optical,"--hdr-comparison" in args)
		return
	if "--lod-cache-comparison" in args:
		await _compare_cached_lods(before,token)
		return
	if "--lod-comparison" in args:
		await _compare_lods(before,token)
		return
	var skin: ShaderMaterial = backend._skin_surface
	var bare: ShaderMaterial = Coverage.material()
	var bands: ShaderMaterial = Coverage.band_material()
	var rows: Array[Dictionary] = []
	for name: String in ["Front","Left","Back","Top"]:
		lab.preview.view(name)
		lab.preview.camera.force_update_transform()
		var stem: String = name.to_lower()
		container.hide()
		backend.body.material_override = bare
		var mask: Dictionary = Coverage.mask_pixels(await _image_for(stem+"-mask"))
		backend.body.material_override = bands
		mask.bands = Coverage.band_masks(await _image_for(stem+"-bands"),mask)
		backend.body.material_override = skin
		container.show()
		await _image_for(stem+"-shaded")
		backend.body.material_override = bare
		for m: ShaderMaterial in materials:
			m.set_shader_parameter("debug_coverage",true)
		var geo: Image = await _image_for(stem+"-geometry")
		for m: ShaderMaterial in materials:
			m.set_shader_parameter("debug_coverage",false)
		backend.body.material_override = skin
		var row: Dictionary = {"view":name,"all":Metrics.measure(geo,mask.scalp),"dense":Metrics.measure(geo,mask.bands.dense_7_18mm),"edge":Metrics.measure(geo,mask.bands.edge_0_3mm),"transition":Metrics.measure(geo,mask.bands.transition_3_7mm),"upper":Metrics.measure(geo,mask.bands.upper_18mm_plus)}
		expect(row.all.get("majority_fraction",0.0)>0.01,"Actual GPU hair coverage "+name)
		rows.append(row)
		print("STUDIO RIBBON VIEW ",JSON.stringify(row))
	var export: Dictionary = {}
	if "--oracle" in args:
		export = Oracle.write(lab,output.path_join("oracle"),["Front","Left","Back","Top"],float(backend._volume_options.get("variation",0.5)))
		expect(export.get("sources",0)==count and export.get("points",0)==points,"Exact source oracle export")
		print("ORACLE ",JSON.stringify(export))
	v.scaling_3d_scale = 1.0
	RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	var timings: Array[Dictionary] = []
	for repeat: int in 2:
		var pair: Dictionary = {}
		for j: int in 2:
			var visible: bool = (j+repeat)%2==1
			pair["visible" if visible else "hidden"] = await _time_render(visible)
		timings.append(pair)
		print("STUDIO RIBBON TIMING ",JSON.stringify(pair))
	container.show()
	expect(backend._ribbon_node==ribbon and container.mesh==null and lab.identity.groom.to_dictionary()==before,"Source renderer and document unchanged")
	var report: Dictionary = {"profile":profile,"profile_name":lab.profile_menu.get_item_text(profile),"stats":stats,"cold_ms":cold_ms,"warm_ms":warm_ms,"optical":optical,"backing_roots":backing_roots,"captures":rows,"timings":timings,"export":export,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"size":[SIZE.x,SIZE.y],"checks":checks,"failures":failures}
	var file := FileAccess.open(output.path_join("studio-ribbon-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify(report,"\t"))
		file.close()
	print("Human groom GPU ribbon Studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

## P1 paired qualification: same published curves, material, camera and
## physical radius. Geometry masks use the existing independent scalp probe.
func _p1_review(before: Dictionary,token: int,profile: int,mode: int,length_m: float,cold_ms: float,stats: Dictionary,legacy: Dictionary,compare_hdr: bool) -> void:
	var backend = lab.backend
	var original_node: Node3D = backend._ribbon_node
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var skin: ShaderMaterial = backend._skin_surface
	var bare: ShaderMaterial = Coverage.material()
	var bands: ShaderMaterial = Coverage.band_material()
	var rows: Array[Dictionary] = []
	for name: String in ["Front","Left","Back","Top"]:
		lab.preview.view(name)
		lab.preview.camera.force_update_transform()
		var stem: String = name.to_lower()
		backend.fiber_node.hide()
		backend.body.material_override = bare
		var mask: Dictionary = Coverage.mask_pixels(await _image_for(stem+"-mask"))
		backend.body.material_override = bands
		mask.bands = Coverage.band_masks(await _image_for(stem+"-bands"),mask)
		backend.body.material_override = skin
		backend.fiber_node.show()
		await _image_for(stem+"-legacy")
		backend.body.material_override = bare
		for m: ShaderMaterial in materials:
			m.set_shader_parameter("debug_coverage",true)
		var geo: Image = await _image_for(stem+"-geometry")
		for m: ShaderMaterial in materials:
			m.set_shader_parameter("debug_coverage",false)
		backend.body.material_override = skin
		var row: Dictionary = {"view":name,"all":Metrics.measure(geo,mask.scalp),"dense":Metrics.measure(geo,mask.bands.dense_7_18mm),"edge":Metrics.measure(geo,mask.bands.edge_0_3mm),"transition":Metrics.measure(geo,mask.bands.transition_3_7mm),"upper":Metrics.measure(geo,mask.bands.upper_18mm_plus)}
		expect(row.all.get("majority_fraction",0.0)>0.01,"Geometry visible "+name)
		rows.append(row)
	# Close-view masks quantify scalp coverage; a wider view is required
	# to judge the silhouette and tips of long hair independently.
	if "--part-study" in OS.get_cmdline_user_args():
		var target: Vector3 = lab.preview.target
		var distance: float = lab.preview.distance
		lab.preview.frame(target-Vector3(0,0.06,0),0.85,false)
		for name: String in ["Front","Left","Back"]:
			lab.preview.view(name)
			lab.preview.camera.force_update_transform()
			await _image_for("portrait-"+name.to_lower())
		lab.preview.frame(target,distance,false)
	var hdr: Dictionary = {}
	if compare_hdr:
		lab.hair_panel.hdr_tau.button_pressed = true
		hdr = backend._optical_status.duplicate()
		expect(hdr.get("hdr_tau",false) and hdr.get("clipped_voxels",-1)==0 and hdr.get("encoded_mass_relative_error",1.0)<0.001,"HDR mass retained")
		expect(hdr.get("deposited_mass_m2",0.0)==legacy.get("deposited_mass_m2",-1.0),"Same deposited mass")
		for m: ShaderMaterial in materials:
			expect(m.get_shader_parameter("density_decode")==hdr.get("density_scale",-1.0) and m.get_shader_parameter("density_valid")==true,"Material receives HDR decode")
		for name: String in ["Front","Left","Back","Top"]:
			lab.preview.view(name)
			lab.preview.camera.force_update_transform()
			await _image_for(name.to_lower()+"-hdr")
		expect(backend.set_hair_occlusion(0.65) and backend._optical_status.get("optical_cache_hit",false),"Strength update retains HDR volume")
		backend.set_hair_occlusion(0.5)
		lab.hair_panel.hdr_tau.button_pressed = false
		expect(not backend._optical_status.get("hdr_tau",true) and backend._optical_status.get("encoded_mass_m2",0.0)==legacy.get("encoded_mass_m2",-1.0),"Return to legacy optical encoding")
	expect(backend._ribbon_node==original_node and backend._ribbon_source_token==token and backend._scalp_preview.source_data(token).curves==source.curves and lab.identity.groom.to_dictionary()==before,"Optics comparison preserves geometry and authored document")
	var report: Dictionary = {"recipe":{"part_position":lab.groom_part_position.value*0.01,"part_strength":lab.groom_part_strength.value*0.01,"part_crown_preserve":lab.groom_part_crown_preserve.value*0.01,"hairline_flow":lab.groom_hairline_flow.value*0.01,"lift_mm":lab.groom_front_lift.value,"sweep":lab.groom_sweep.value*0.01,"bias":lab.hairline_density_menu.get_selected_id()*0.01,"front_volume":lab.front_volume_menu.get_selected_id()*0.01,"front_band_bias":lab.front_band_menu.get_selected_id()*0.01,"hairline_irregularity":lab.hairline_irregularity_menu.get_selected_id()*0.01},"profile":profile,"mode":mode,"length_m":length_m,"stats":stats,"cold_ms":cold_ms,"legacy":legacy,"hdr":hdr,"captures":rows,"adapter":RenderingServer.get_video_adapter_name(),"checks":checks,"failures":failures}
	var file := FileAccess.open(output.path_join("p1-review.json"),FileAccess.WRITE)
	if expect(file!=null,"Write report"):
		file.store_string(JSON.stringify(report,"\t"))
		file.close()
	print("P1 REVIEW ",JSON.stringify(report))
	print("Human groom P1 review: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
