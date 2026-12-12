extends "res://tests/human_groom_layered_studio_test.gd"
## Fixed optical settings and matched poses. No production changes.
const SIZE = Vector2i(798,571)
const PIGMENTS: Array[Dictionary] = [
	{"id":"blond","hex":"#D7B579","melanin":0.12,"redness":0.12},
	{"id":"brown","hex":"#654321","melanin":0.45,"redness":0.2},
	{"id":"black","hex":"#24201D","melanin":0.9,"redness":0.05},
	{"id":"red","hex":"#B45C29","melanin":0.32,"redness":0.85},
	{"id":"gray","hex":"#B8B8B8","melanin":0.04,"redness":0.0}]
const LIGHTS: Array[String] = ["reference","soft","backlight","side"]
const VIEWS: Array[String] = ["Front","Left"]
var rows: Array[Dictionary] = []

func _save(stem: String) -> String:
	for i: int in 8:
		await process_frame
		RenderingServer.force_draw(false,1.0/60.0)
		RenderingServer.force_sync()
	var img: Image = lab.preview.viewport.get_texture().get_image()
	var filename: String = stem+".png"
	expect(img.get_size()==SIZE and img.save_png(output.path_join(filename))==OK,"Capture "+stem)
	return filename

func _pose(direction: String) -> void:
	lab.preview.view(direction)
	lab.preview.camera.force_update_transform()
	RenderingServer.force_sync()

func _pigment(p: Dictionary, transmission: float = 0.22) -> bool:
	return lab.backend.set_hair_settings({"color":Color(p.hex),"melanin":p.melanin,"redness":p.redness,"transmission":transmission})

func _light_state() -> Dictionary:
	var lights: Array[Dictionary] = []
	for light: DirectionalLight3D in lab.hair_lighting._lights:
		lights.append({"energy":light.light_energy,"rgb":light.light_color.to_html(false),"direction":[light.global_basis.z.x,light.global_basis.z.y,light.global_basis.z.z],"shadow":light.shadow_enabled})
	return {"lights":lights,"ambient_energy":lab.hair_lighting._environment.ambient_light_energy,"ambient_rgb":lab.hair_lighting._environment.ambient_light_color.to_html(false)}

func _labels(mesh: ArrayMesh, core_index: int, representation: String) -> Dictionary:
	var node: MeshInstance3D = lab.backend.fiber_node
	var skin: ShaderMaterial = lab.backend._skin_surface
	var env: Environment = lab.hair_lighting._environment
	var background: Color = env.background_color
	var body_label := StandardMaterial3D.new()
	body_label.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body_label.albedo_color = Color.BLUE
	var tube_label: StandardMaterial3D = Coverage.fiber_material()
	# Green core, red tubes in layered diagnostic; green tubes in reference.
	if core_index>=0:
		tube_label.albedo_color = Color.RED
		(mesh.surface_get_material(core_index) as ShaderMaterial).set_shader_parameter("debug_coverage",true)
	env.background_color = Color.BLACK
	lab.backend.body.material_override = body_label
	node.material_override = null
	for i: int in mesh.get_surface_count():
		if i!=core_index:
			node.set_surface_override_material(i,tube_label)
	var files: Dictionary = {}
	for direction: String in VIEWS:
		_pose(direction)
		files[direction] = await _save(representation+"-label-"+direction.to_lower())
	if core_index>=0:
		(mesh.surface_get_material(core_index) as ShaderMaterial).set_shader_parameter("debug_coverage",false)
	for i: int in mesh.get_surface_count():
		node.set_surface_override_material(i,null)
	lab.backend.body.material_override = skin
	env.background_color = background
	lab.backend._sync_fiber_material()
	return files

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
	lab.fiber_count_menu.select(3 if "--small" in OS.get_cmdline_user_args() else 5)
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

	var camera: Camera3D = lab.preview.camera
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.reset_physics_interpolation()
	lab.preview.container.stretch = false
	var v: SubViewport = lab.preview.viewport
	v.size = SIZE
	var points: PackedVector3Array = lab.backend.fitted.positions
	var bounds := AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:
		bounds = bounds.expand(point)
	lab.preview.frame(lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0)),0.43,false)
	lab.backend.node.hide()
	lab.fiber_filter_menu.item_selected.emit(2)
	var expected: int = 18432 if "--small" in OS.get_cmdline_user_args() else 49152
	var preview = lab.backend._scalp_preview
	var sources: Dictionary = preview._optical_curves.duplicate()
	var widths: Dictionary = preview._optical_widths.duplicate()
	var binding: PackedByteArray = preview._sampler_state.duplicate()
	var expected_material = lab.backend.advanced_hair_material
	if not expect(stats.fibers==expected and stats.surface_omitted==0 and stats.layered_core_fibers+stats.layered_tube_fibers==expected and stats.vertices<=stats.max_vertices,"Complete source partition"):
		quit(1)
		return
	var light_records: Dictionary = {}
	var representations: Dictionary = {}
	RenderingServer.render_loop_enabled = false
	for rep: String in ["coherent","legacy","reference"]:
		if rep=="reference":
			lab.fiber_lod_menu.select(0)
			lab.fiber_lod_menu.item_selected.emit(0)
		else:
			lab.backend.set_coherent_core(rep=="coherent")
		var current: ArrayMesh = node.mesh
		var current_stats: Dictionary = lab.backend.fiber_stats.duplicate()
		var core_index: int = current_stats.get("layered_core_surface",-1)
		var core: ShaderMaterial = current.surface_get_material(core_index) if core_index>=0 else null
		expect(current_stats.fibers==expected and current_stats.surface_omitted==0 and current_stats.skipped_roots==0 and current_stats.vertices<=current_stats.max_vertices,rep+" mesh budget")
		expect(preview._optical_curves==sources and preview._optical_widths==widths and preview._sampler_state==binding and lab.identity.groom.to_dictionary()==doc,rep+" exact source data")
		expect(rep=="reference" or current==mesh,rep+" geometry unchanged")
		expect(core==null or core.shader==(lab.backend.CORE_COHERENT if rep=="coherent" else lab.backend.CORE_LEGACY),rep+" expected core shader")
		expect(lab.backend.set_hair_occlusion(0.5) and expected_material.get_shader_parameter("density_valid"),rep+" valid optical volume")
		var volume: Texture3D = expected_material.get_shader_parameter("density_volume")
		expect(lab.hair_lighting.apply(1,false),"Label lighting")
		var labels: Dictionary = await _labels(current,core_index,rep)
		representations[rep] = {"stats":current_stats,"labels":labels}
		for p: Dictionary in PIGMENTS:
			expect(_pigment(p),rep+" pigment "+p.id)
			expect(expected_material.get_shader_parameter("color")==Color(p.hex) and is_equal_approx(expected_material.get_shader_parameter("melanin"),p.melanin) and is_equal_approx(expected_material.get_shader_parameter("redness"),p.redness),rep+" pigment uniforms")
			if core!=null:
				expect(core.get_shader_parameter("color")==Color(p.hex) and is_equal_approx(core.get_shader_parameter("melanin"),p.melanin) and is_equal_approx(core.get_shader_parameter("redness"),p.redness),rep+" core pigment uniforms")
			for i: int in LIGHTS.size():
				expect(lab.hair_lighting.apply(i,false),rep+" light "+LIGHTS[i])
				light_records[LIGHTS[i]] = _light_state()
				for direction: String in VIEWS:
					_pose(direction)
					var stem: String = rep+"-"+p.id+"-"+LIGHTS[i]+"-"+direction.to_lower()
					rows.append({"rep":rep,"pigment":p.id,"light":LIGHTS[i],"view":direction,"file":await _save(stem)})
				expect(node.mesh==current and lab.backend.fiber_stats==current_stats and lab.identity.groom.to_dictionary()==doc and expected_material.get_shader_parameter("density_volume")==volume,rep+" fixed geometry and density "+p.id+" "+LIGHTS[i])
		# Isolate response to transmission and optical extinction for brown/blond.
		# Baseline comes from the main matrix; other uniforms are held fixed.
		for control: Dictionary in [{"id":"transmission0","transmission":0.0,"occlusion":0.5,"light":2},{"id":"transmission50","transmission":0.5,"occlusion":0.5,"light":2},{"id":"occlusion0","transmission":0.22,"occlusion":0.0,"light":3},{"id":"occlusion1","transmission":0.22,"occlusion":1.0,"light":3}]:
			for p_index: int in [0,1]:
				var p: Dictionary = PIGMENTS[p_index]
				expect(_pigment(p,control.transmission) and lab.backend.set_hair_occlusion(control.occlusion) and lab.hair_lighting.apply(control.light,false),rep+" control "+control.id)
				expect(is_equal_approx(expected_material.get_shader_parameter("transmission"),control.transmission) and is_equal_approx(expected_material.get_shader_parameter("occlusion_strength"),control.occlusion) and expected_material.get_shader_parameter("density_valid")==(control.occlusion>0),rep+" control state")
				if rep=="coherent":
					expect(is_equal_approx(core.get_shader_parameter("transmission"),control.transmission) and is_equal_approx(core.get_shader_parameter("occlusion_strength"),control.occlusion) and core.get_shader_parameter("density_valid")==(control.occlusion>0),rep+" core control state")
				_pose("Front")
				var stem: String = rep+"-"+p.id+"-"+control.id+"-front"
				rows.append({"rep":rep,"pigment":p.id,"light":LIGHTS[control.light],"view":"Front","control":control.id,"file":await _save(stem)})
				expect(node.mesh==current and lab.backend.fiber_stats==current_stats and lab.identity.groom.to_dictionary()==doc,rep+" control geometry unchanged")
		expect(_pigment(PIGMENTS[1]) and lab.backend.set_hair_occlusion(0.5) and lab.hair_lighting.apply(1,false),rep+" restore baseline")
		_pose("Front")
		representations[rep].repeat = await _save(rep+"-brown-soft-front-repeat")
		print("OPTICS ",rep," complete ",rows.size())
	RenderingServer.render_loop_enabled = true
	var file := FileAccess.open(output.path_join("optics-review.json"),FileAccess.WRITE)
	if expect(file!=null,"Manifest"):
		file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"output":[SIZE.x,SIZE.y],"scale":v.scaling_3d_scale,"msaa":v.msaa_3d,"taa":v.use_taa,"pigments":PIGMENTS,"lights":light_records,"representations":representations,"rows":rows,"checks":checks,"failures":failures},"\t"))
		file.close()
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom optics: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
