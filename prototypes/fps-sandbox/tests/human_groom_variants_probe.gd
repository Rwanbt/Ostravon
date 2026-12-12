extends "res://tests/human_groom_layered_studio_test.gd"
## H2 compatibility matrix; no changes to authored data or renderer defaults.
const SIZE = Vector2i(798,571)
const ROOT_EPS_M: float = 0.000002
var capture: bool = false
var expected_count: int = 3072
var cases: Array[Dictionary] = []

func _snapshot(stem: String, document: Dictionary, binding: PackedByteArray = PackedByteArray()) -> Dictionary:
	var failure_start: int = failures
	var s: Dictionary = lab.backend.fiber_stats.duplicate(true)
	var p = lab.backend._scalp_preview
	var node: MeshInstance3D = lab.backend.fiber_node
	var mesh: ArrayMesh = node.mesh
	var row: Dictionary = {"id":stem,"stats":s}
	var complete: bool = mesh!=null and node.visible and s.get("lod_level",-1)==7 and s.get("surface_samples",0)==expected_count and s.get("fibers",0)==expected_count and s.get("surface_omitted",-1)==0 and s.get("skipped_roots",-1)==0
	expect(complete,stem+" complete mesh")
	expect(lab.identity.groom.to_dictionary()==document,stem+" authored document retained")
	if not complete:
		row.valid = false
		return row
	var accounting: bool = s.layered_core_fibers+s.layered_tube_fibers==expected_count and s.layered_core_fibers<=expected_count/2 and s.vertices<=s.max_vertices and s.get("layered_card_count",0)<=1536
	var vertices: int = 0
	var indices: int = 0
	for i: int in mesh.get_surface_count():
		vertices += mesh.surface_get_array_len(i)
		indices += mesh.surface_get_array_index_len(i)
	expect(accounting and vertices==s.vertices and indices==s.triangles*3,stem+" partition and mesh budgets")
	var points: PackedVector3Array = p._evaluated_samples.get("positions",PackedVector3Array())
	var curves: Dictionary = p._optical_curves
	var widths: Dictionary = p._optical_widths
	var finite: bool = curves.size()==expected_count and widths.size()==expected_count and points.size()==expected_count
	var root_error: float = 0.0
	for id: int in curves:
		var line: PackedVector3Array = curves[id]
		if id<0 or id>=points.size() or line.size()<2 or not widths.has(id) or not is_finite(float(widths[id])) or float(widths[id])<=0.0:
			finite = false
			continue
		root_error = maxf(root_error,line[0].distance_to(points[id]))
		for point: Vector3 in line:
			if not point.is_finite():
				finite = false
	expect(finite and root_error<=ROOT_EPS_M,stem+" finite source IDs and exact surface roots")
	expect(binding.is_empty() or p._sampler_state==binding,stem+" neutral barycentric bindings preserved")
	row.root_error_m = root_error
	row.valid = failures==failure_start
	row.binding_unchanged = binding.is_empty() or p._sampler_state==binding
	row.document_unchanged = lab.identity.groom.to_dictionary()==document
	return row

func _generate(profile: int, length: float, stem: String) -> bool:
	lab.fiber_toggle.button_pressed = false
	var previous: Dictionary = lab.identity.groom.to_dictionary()
	lab.profile_menu.select(profile)
	lab.length_slider.value = length
	var ok: bool = lab.generate_groom()
	if not ok:
		expect(lab.identity.groom.to_dictionary()==previous,stem+" rejected generation atomic")
		expect(false,stem+" generation refused: "+lab.status.text)
	return ok

func _capture_views(stem: String) -> void:
	for direction: String in ["Front","Left","Back"]:
		lab.preview.view(direction)
		lab.preview.camera.force_update_transform()
		for i: int in 8:
			await process_frame
			await RenderingServer.frame_post_draw
		var img: Image = lab.preview.viewport.get_texture().get_image()
		expect(img.get_size()==SIZE and img.save_png(output.path_join(stem+"-"+direction.to_lower()+".png"))==OK,stem+" "+direction)

func _capture_case(stem: String, row: Dictionary) -> void:
	var points: PackedVector3Array = lab.backend.fitted.positions
	var bounds := AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:
		bounds = bounds.expand(point)
	var center: Vector3 = lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0))
	var node: MeshInstance3D = lab.backend.fiber_node
	var p = lab.backend._scalp_preview
	var sources: Dictionary = p._optical_curves.duplicate()
	var widths: Dictionary = p._optical_widths.duplicate()
	var binding: PackedByteArray = p._sampler_state.duplicate()
	var document: Dictionary = lab.identity.groom.to_dictionary()
	var extent: float = 0.0
	for id: int in sources:
		for point: Vector3 in sources[id]:
			extent = maxf(extent,node.to_global(point).distance_to(center))
	# Keep all source centerlines within a conservative camera sphere. Same
	# framing for both modes; do not compare image areas across different zooms.
	var distance: float = maxf(0.43,1.05*extent/sin(deg_to_rad(lab.preview.camera.fov*0.5)))
	lab.preview.frame(center,distance,false)
	lab.backend.node.hide()
	row.camera_distance_m = lab.preview.distance
	var core_index: int = row.stats.get("layered_core_surface",-1)
	expect(core_index<0 or (node.mesh.surface_get_material(core_index) as ShaderMaterial).shader==lab.backend.CORE_COHERENT,stem+" coherent material")
	expect(lab.backend.scalp_coverage_stats.get("active_roots",0)==expected_count and lab.backend.advanced_hair_material.get_shader_parameter("density_valid")==true,stem+" root backing and optical volume")
	await _capture_views(stem+"-mode7")
	lab.fiber_lod_menu.select(0)
	lab.fiber_lod_menu.item_selected.emit(0)
	var ref: Dictionary = lab.backend.fiber_stats.duplicate(true)
	row.reference = ref
	var same_sources: bool = p._optical_curves==sources and p._optical_widths==widths and p._sampler_state==binding
	expect(node.mesh!=null and node.visible and ref.get("fibers",0)==expected_count and ref.get("surface_omitted",-1)==0 and ref.get("skipped_roots",-1)==0,stem+" full tube reference")
	expect(same_sources and lab.identity.groom.to_dictionary()==document,stem+" matched A/B source data")
	if node.mesh!=null and node.visible and same_sources:
		await _capture_views(stem+"-reference")
	lab.fiber_lod_menu.select(7)
	lab.fiber_lod_menu.item_selected.emit(7)
	expect(lab.backend.fiber_stats.get("lod_level",-1)==7 and p._optical_curves==sources and p._optical_widths==widths and lab.identity.groom.to_dictionary()==document,stem+" reversible A/B")

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	capture = "--capture" in args
	expected_count = 18432 if capture else 3072
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK or (capture and (DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus")):
		printerr("Absolute output required; capture needs Forward+")
		quit(1)
		return
	root.size = Vector2i(1600,1000)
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
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.micro_strength.value = 50
	lab.micro_flyaway.value = 35
	lab.fiber_count_menu.select(3 if capture else 0)
	lab.fiber_width_menu.select(0)
	lab.fiber_lod_menu.select(7)
	lab.backend.set_hair_shader(true)
	lab.backend.set_advanced_hair(true)
	lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2})
	if capture:
		lab.fiber_filter_menu.select(2)
		lab.fiber_filter_menu.item_selected.emit(2)
		lab.preview.container.stretch = false
		lab.preview.viewport.size = SIZE
		lab.preview.camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		lab.hair_lighting.apply(1,false)
		lab.scalp_coverage_menu.select(4)
		lab.scalp_coverage_menu.item_selected.emit(4)
		lab.backend.set_hair_occlusion(0.5)
	var recipes: Array[Dictionary] = []
	if capture:
		recipes = [{"profile":0,"length":0.04,"morphs":[1]}, {"profile":0,"length":0.24,"morphs":[2]}, {"profile":4,"length":0.12,"morphs":[0]}, {"profile":7,"length":0.08,"morphs":[3]}, {"profile":9,"length":0.06,"morphs":[0]}]
	else:
		for profile: int in lab.profile_menu.item_count:
			recipes.append({"profile":profile,"length":0.12,"morphs":[0,1,2,3,0]})
		recipes.append({"profile":0,"length":0.04,"morphs":[0,1,2,3,0]})
		recipes.append({"profile":0,"length":0.24,"morphs":[0,1,2,3,0]})
	for recipe: Dictionary in recipes:
		lab.fiber_toggle.button_pressed = false
		if not expect(lab.select_morph(0),"Reset anatomy before generation"):
			continue
		var stem: String = "p%02d-%03dmm"%[recipe.profile,roundi(recipe.length*1000)]
		if not _generate(recipe.profile,recipe.length,stem):
			cases.append({"id":stem,"generated":false,"status":lab.status.text})
			continue
		var document: Dictionary = lab.identity.groom.to_dictionary()
		var binding := PackedByteArray()
		var baseline_curves: Dictionary = {}
		var baseline_widths: Dictionary = {}
		lab.fiber_toggle.button_pressed = true
		lab.coherent_core_toggle.button_pressed = true
		var reference: Dictionary = _snapshot(stem+"-neutral-base",document)
		if reference.valid:
			binding = lab.backend._scalp_preview._sampler_state.duplicate()
			baseline_curves = lab.backend._scalp_preview._optical_curves.duplicate()
			baseline_widths = lab.backend._scalp_preview._optical_widths.duplicate()
		for i: int in recipe.morphs.size():
			var morph: int = recipe.morphs[i]
			var id: String = stem+"-m%d"%morph+("-return" if i>0 and morph==0 else "")
			var fitted: bool = lab.select_morph(morph)
			expect(fitted,id+" morphology")
			var failures_before_row: int = failures
			var row: Dictionary = _snapshot(id,document,binding)
			row.profile = recipe.profile
			row.profile_name = lab.profile_menu.get_item_text(recipe.profile)
			row.length_m = recipe.length
			row.morph = morph
			row.generated = true
			row.morph_ok = fitted
			if row.valid and not baseline_widths.is_empty():
				expect(lab.backend._scalp_preview._optical_widths==baseline_widths,id+" calibre metadata retained")
				if morph==0:
					var maximum: float = 0.0
					var same: bool = true
					for root_id: int in baseline_curves:
						var a: PackedVector3Array = baseline_curves[root_id]
						var b: PackedVector3Array = lab.backend._scalp_preview._optical_curves.get(root_id,PackedVector3Array())
						if a.size()!=b.size():
							same = false
							continue
						for j: int in a.size():
							maximum = maxf(maximum,a[j].distance_to(b[j]))
					row.neutral_return_max_m = maximum
					expect(same and maximum<=ROOT_EPS_M,id+" neutral roundtrip")
			row.valid = row.valid and fitted and failures==failures_before_row
			cases.append(row)
			print("VARIANT ",id," ",JSON.stringify({"valid":row.valid,"fibers":row.stats.get("fibers",0),"core":row.stats.get("layered_core_fibers",0),"omitted":row.stats.get("surface_omitted",-1),"root_error_m":row.get("root_error_m",-1)}))
			if capture and row.valid and fitted:
				await _capture_case(id,row)
		lab.fiber_toggle.button_pressed = false
		await process_frame
	# Existing authored ponytail fixture; compare reference and layered pins.
	lab.select_morph(0)
	if expect(Example.install(lab),"Install tied fixture"):
		Example.open_panel(lab)
		var tied: Control = lab.group_panel.tied_panel
		tied.preview_button.pressed.emit()
		if expect(lab.tied_tool.draft_records.size()==1,"Tie draft"):
			tied.apply_button.pressed.emit()
			tied.close_button.pressed.emit()
			lab.fiber_count_menu.select(0)
			expected_count = 3072
			lab.fiber_lod_menu.select(0)
			lab.fiber_toggle.button_pressed = true
			var reference: Dictionary = lab.backend.fiber_stats.duplicate()
			var tied_doc: Dictionary = lab.identity.groom.to_dictionary()
			lab.fiber_lod_menu.select(7)
			lab.fiber_lod_menu.item_selected.emit(7)
			var row: Dictionary = _snapshot("tied-m0",tied_doc)
			var s: Dictionary = row.stats
			expect(s.get("surface_attached",0)>0 and s.get("surface_attached",-1)==reference.get("surface_attached",-2) and s.get("layered_tube_fibers",0)>=s.get("surface_attached",1) and s.get("pin_samples",0)==reference.get("pin_samples",-1) and s.get("pin_samples",0)>0 and s.get("max_pin_offset_m",-1.0)==0.0,"Protected tied sources and pins retained")
			row.reference = reference
			cases.append(row)
			if capture and row.valid:
				await _capture_case("tied-m0",row)
	var file := FileAccess.open(output.path_join("variants-review.json"),FileAccess.WRITE)
	if expect(file!=null,"Manifest"):
		file.store_string(JSON.stringify({"capture":capture,"capture_size":[SIZE.x,SIZE.y],"capture_filter":"spatial200-msaa4" if capture else "none","renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"cases":cases,"checks":checks,"failures":failures},"\t"))
		file.close()
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom variants: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
