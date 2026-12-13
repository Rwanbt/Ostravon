extends SceneTree
## Native visual qualification only; no gameplay/profile defaults changed.
const LAB = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Coverage = preload("res://tools/human/groom/scalp_coverage_probe.gd")
const Metrics = preload("res://tools/human/groom/scalp_sampling_metrics.gd")
const SIZE = Vector2i(900,900)
var lab: Control
var output: String
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool,msg: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",msg)
	return ok

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	var style: String = "crop"
	var count: int = 49152
	var guide_count: int = 384
	var look: bool = false
	var fast: bool = false
	var drape: bool = false
	var compact: bool = false
	var female_review: bool = false
	var preserve_locks: bool = false
	var lock_strength: float = 0.0
	var lock_spread: float = 0.0
	var portrait_gloss: bool = false
	var multi_view: bool = false
	var front_fill: bool = false
	var gravity_drape: bool = false
	var shoulder_review: bool = false
	var dry_contact_audit: bool = false
	var offline_contact: bool = false
	var sheet_review: bool = false
	var section_review: bool = false
	var rest_cache: String = ""
	var gravity_generator: String = ""
	var dry_finish_ab: bool = false
	var dry_finish: bool = false
	var part_review: bool = false
	var silhouette_review: bool = false
	var part_balance: String = ""
	var part_binding: bool = false
	var part_density: float = 0.0
	var chestnut_ab: bool = false
	var front_transition: int = 0
	var tip_finish_ab: bool = false
	var tip_finish: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--style="):
			style = arg.trim_prefix("--style=")
		if arg.begins_with("--guides="):
			guide_count = int(arg.trim_prefix("--guides="))
		if arg.begins_with("--count="):
			count = int(arg.trim_prefix("--count="))
		look = look or arg=="--look"
		fast = fast or arg=="--fast"
		drape = drape or arg=="--drape"
		compact = compact or arg=="--compact"
		female_review = female_review or arg=="--female-review"
		preserve_locks = preserve_locks or arg=="--preserve-locks"
		if arg.begins_with("--lock-transport="):
			lock_strength = float(arg.trim_prefix("--lock-transport="))
		if arg.begins_with("--lock-spread="):
			lock_spread = float(arg.trim_prefix("--lock-spread="))
		portrait_gloss = portrait_gloss or arg=="--portrait-gloss"
		multi_view = multi_view or arg=="--multi-view"
		front_fill = front_fill or arg=="--front-fill"
		gravity_drape = gravity_drape or arg=="--gravity-drape"
		shoulder_review = shoulder_review or arg=="--shoulder-review"
		dry_contact_audit = dry_contact_audit or arg=="--dry-contact-audit"
		offline_contact = offline_contact or arg=="--offline-contact"
		sheet_review = sheet_review or arg=="--sheet-review"
		section_review = section_review or arg=="--section-review"
		if arg.begins_with("--rest-cache="):
			rest_cache = arg.trim_prefix("--rest-cache=")
		dry_finish_ab = dry_finish_ab or arg=="--dry-finish-ab"
		dry_finish = dry_finish or arg=="--dry-finish"
		part_review = part_review or arg=="--part-review"
		silhouette_review = silhouette_review or arg=="--silhouette-review"
		part_binding = part_binding or arg=="--part-binding"
		if arg.begins_with("--part-density="):
			part_density = float(arg.trim_prefix("--part-density="))
		chestnut_ab = chestnut_ab or arg=="--chestnut-ab"
		tip_finish_ab = tip_finish_ab or arg=="--tip-finish-ab"
		tip_finish = tip_finish or arg=="--tip-finish"
		if arg.begins_with("--front-transition="):
			front_transition = int(arg.trim_prefix("--front-transition="))
		if arg.begins_with("--part-balance="):
			part_balance = arg.trim_prefix("--part-balance=")
		if arg.begins_with("--gravity-generator="):
			gravity_generator = arg.trim_prefix("--gravity-generator=")
	if not style in ["crop","side_part","curtains","afro","bob","long_straight","wavy","curly","baseline"] or not count in [18432,49152,98304] or not guide_count in [384,768] or (compact and (style!="afro" or drape)):
		quit(1)
		return
	if not is_finite(lock_strength) or lock_strength<0.0 or lock_strength>1.0 or (lock_strength>0.0 and (drape or compact or style in ["crop","afro","baseline"])):
		quit(1)
		return
	if not is_finite(lock_spread) or lock_spread<0.0 or lock_spread>1.0 or (lock_spread>0.0 and (style!="long_straight" or lock_strength!=1.0 or not gravity_drape)):
		quit(1)
		return
	if not rest_cache.is_empty() and (not offline_contact or not rest_cache.is_absolute_path() or rest_cache.begins_with("res://") or rest_cache.begins_with("user://")):
		quit(1)
		return
	if sheet_review and section_review:
		quit(1)
		return
	if (sheet_review or section_review) and (style!="long_straight" or not gravity_drape or guide_count!=768 or lock_strength!=1.0 or lock_spread<=0.0 or count>49152):
		quit(1)
		return
	if offline_contact and (style!="long_straight" or not gravity_drape or lock_strength!=1.0 or lock_spread<=0.0 or count>49152):
		quit(1)
		return
	if (dry_finish or dry_finish_ab) and (style!="long_straight" or not gravity_drape or not portrait_gloss or not fast or not multi_view or shoulder_review or (dry_finish and dry_finish_ab)):
		quit(1)
		return
	if silhouette_review and (not fast or not multi_view or style!="long_straight" or not gravity_drape):
		quit(1)
		return
	if part_review and (style!="long_straight" or not gravity_drape or not fast or not multi_view or dry_finish_ab):
		quit(1)
		return
	if front_transition not in [0,50,100] or (front_transition>0 and (not part_review or not preserve_locks or lock_strength!=1.0 or not gravity_drape)):
		quit(1)
		return
	if (tip_finish or tip_finish_ab) and (not dry_finish or not multi_view or not fast or not gravity_drape or dry_finish_ab or chestnut_ab or (tip_finish and tip_finish_ab)):
		quit(1)
		return
	if chestnut_ab and (not dry_finish or not part_review or dry_finish_ab):
		quit(1)
		return
	if not is_finite(part_density) or part_density<0.0 or part_density>1.0 or (part_density>0.0 and not part_binding):
		quit(1)
		return
	if part_binding and (not part_review or not preserve_locks or lock_strength!=1.0 or lock_spread<=0.0):
		quit(1)
		return
	if not part_balance.is_empty() and (part_balance not in ["balanced","uniform"] or not part_review or not front_fill or lock_strength!=1.0):
		quit(1)
		return
	if (gravity_drape or shoulder_review or dry_contact_audit) and style!="long_straight":
		quit(1)
		return
	if (portrait_gloss or front_fill) and style in ["crop","afro","baseline"]:
		quit(1)
		return
	root.size = Vector2i(1600,1000)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Actual Studio ready"):
		_finish()
		return
	if female_review and (style not in ["bob","long_straight","wavy","curly"] or not expect(lab.select_morph(3),"Feminine review anatomy")):
		_finish()
		return
	var backend = lab.backend
	var ids: Array[int] = Distribution.select(backend._neutral_roots.positions,guide_count)
	var generator: Script = load("res://systems/character/groom/curves/"+("reference_long_gravity" if gravity_drape else ("anatomical_groom" if style=="baseline" else "reference_"+style))+".gd")
	if not gravity_generator.is_empty():
		if not gravity_drape or not gravity_generator.is_absolute_path() or not FileAccess.file_exists(gravity_generator):
			quit(1)
			return
		generator = GDScript.new()
		generator.source_code = FileAccess.get_file_as_string(gravity_generator)
		if not expect(generator.reload()==OK,"Explicit experimental gravity generator"):
			_finish()
			return
	if not expect(generator!=null and ids.size()==guide_count,"Reference generator and canonical roots"):
		_finish()
		return
	var started: int = Time.get_ticks_usec()
	var curves: Dictionary
	if gravity_drape:
		curves = generator.generate(backend.fitted,ids,1.0,lab.pick_surface)
	elif style=="baseline":
		curves = generator.generate(backend.fitted,ids,0.045,0,{"sweep":0.65,"front_lift_m":0.008,"hairline_flow":0.5})
	else:
		curves = generator.generate(backend.fitted,ids,1.0)
	if not expect(curves.size()==ids.size(),"Generate all requested real guides"):
		_finish()
		return
	var corrected: Dictionary = Clearance.correct(backend.fitted,curves,lab.pick_surface)
	if not expect(corrected.size()==ids.size(),"Anatomical clearance"):
		_finish()
		return
	var guides := Set.new()
	var parameters: Dictionary = Set.DEFAULT_PARAMETERS.duplicate()
	parameters["profile"] = {"curtains":2,"afro":9,"wavy":2,"curly":4}.get(style,0)
	if not expect(guides.set_parameters(parameters) and guides.replace_batch(corrected),"Valid editable document"):
		_finish()
		return
	lab.identity.groom.curves = guides
	lab.editor.bind(guides)
	lab._sync_loaded_groom_controls()
	if not expect(lab._refresh("Reference candidate"),"Publish candidate"):
		_finish()
		return
	var guide_ms: float = (Time.get_ticks_usec()-started)/1000.0
	var before: Dictionary = lab.identity.groom.to_dictionary()
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = not drape and lock_strength==0.0 and style not in ["afro","curly"]
	lab.reference_drape_transport = 1.0 if drape else 0.0
	lab.reference_lock_transport = lock_strength
	lab.reference_lock_spread = lock_spread
	lab.reference_part_binding = part_binding
	lab.reference_part_density = part_density
	lab.reference_dense_contact = offline_contact
	backend._scalp_preview.rest_contact_cache_path = rest_cache
	backend._scalp_preview.reference_sheet_review = sheet_review
	backend._scalp_preview.reference_section_review = section_review
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.front_band_menu.select(lab.front_band_menu.get_item_index(50))
	lab.hairline_irregularity_menu.select(lab.hairline_irregularity_menu.get_item_index(100))
	lab.micro_strength.value = 15 if style in ["afro","curly"] else 35
	lab.micro_flyaway.value = 20
	if preserve_locks:
		# Authored long and spiral locks must not be shortened by the
		# generic front/temple taper or flattened by another clump pass.
		lab.hairline_taper_menu.select(0)
		lab.hairline_irregularity_menu.select(0)
		lab.hairline_density_menu.select(1)
		lab.front_band_menu.select(0)
		lab.micro_strength.value = 0 if style=="curly" else 10
		lab.micro_flyaway.value = 5
	if front_fill:
		lab.hairline_density_menu.select(2)
		lab.front_volume_menu.select(1)
		lab.front_band_menu.select(1)
	# Hold total follicle budget constant. The V13 reference heavily
	# favours the forehead; compare a reduced bias before changing guides.
	if not part_balance.is_empty():
		lab.hairline_density_menu.select(1 if part_balance=="balanced" else 0)
		lab.front_volume_menu.select(0)
		lab.front_band_menu.select(0)
	if front_transition>0:
		lab.hairline_taper_menu.select(lab.hairline_taper_menu.get_item_index(front_transition))
	if lock_strength>0.0:
		lab.micro_strength.value = 0
		lab.micro_flyaway.value = 0
	lab.fiber_count_menu.select(lab.fiber_count_menu.get_item_index(count/768))
	lab.fiber_width_menu.select(0)
	lab.fiber_lod_menu.select(15 if compact else 11)
	lab.fiber_filter_menu.select(2)
	started = Time.get_ticks_usec()
	lab.fiber_toggle.button_pressed = true
	var build_ms: float = (Time.get_ticks_usec()-started)/1000.0
	if not expect(is_instance_valid(backend._ribbon_node) and backend.fiber_stats.get("fibers",0)==count and backend.fiber_stats.get("surface_omitted",-1)==0,"Exact dense GPU source"):
		_finish()
		return
	if lock_strength>0.0 and not expect(backend.fiber_stats.get("surface_lock_transport",-1.0)==lock_strength,"Lock transport reaches dense source"):
		_finish()
		return
	if lock_spread>0.0 and not expect(backend.fiber_stats.get("surface_lock_spread",-1.0)==lock_spread,"Independent spread reaches dense source"):
		_finish()
		return
	if part_binding and not expect(backend.fiber_stats.get("surface_part_binding",false) and backend.fiber_stats.get("surface_part_changed",0)>0,"Center-part parent reassignment reaches dense source"):
		_finish()
		return
	if part_density>0.0 and not expect(backend.fiber_stats.get("surface_part_density",-1.0)==part_density and backend.fiber_stats.get("surface_part_moved",0)>0,"Local part density reaches dense source"):
		_finish()
		return
	if sheet_review and not expect(backend.fiber_stats.get("sheet_review",false) and backend.fiber_stats.get("sheet_changed",0)>0,"Collision-guarded sheet transport reached actual dense source"):
		_finish()
		return
	if section_review and not expect(backend.fiber_stats.get("sheet_section_review",false) and backend.fiber_stats.get("sheet_changed",0)>0,"Section transport reached actual dense source"):
		_finish()
		return
	if offline_contact and not expect(backend.fiber_stats.get("surface_contact_offline",false),"Offline contact stage reached GPU source"):
		_finish()
		return
	var pigment: Color = Color("#241b17") if style=="afro" else Color("#4b3022")
	backend.set_hair_settings({"color":pigment,"melanin":0.55,"redness":0.18})
	lab.scalp_coverage_menu.select(4)
	lab.scalp_coverage_menu.item_selected.emit(4)
	lab.hair_lighting.apply(1,false)
	if look:
		backend.set_hair_settings({"primary_strength":0.88,"secondary_strength":0.45,"primary_roughness":0.19,"secondary_roughness":0.32,"transmission":0.18,"variation":0.8})
		backend.set_advanced_hair_settings({"root_darkening":0.24,"tip_lightening":0.10,"ambient_fill":0.01})
		lab.hair_lighting.apply(3,false)
		if female_review:
			# Matched soft portrait key/fill plus restrained rim; only this
			# review scene, not global lighting or accepted male recipes.
			lab.hair_lighting.apply(1,false)
			backend.set_hair_settings({"color":Color("#63432e") if style=="wavy" else Color("#4c3225"),"melanin":0.42,"redness":0.18,"primary_strength":0.90,"secondary_strength":0.42,"primary_roughness":0.22,"secondary_roughness":0.36})
		backend.set_optical_hdr(true)
		backend.set_hair_occlusion(0.32)
	else:
		backend.set_hair_occlusion(0.5)
	if portrait_gloss:
		_apply_portrait_gloss(backend,style)
	if dry_finish:
		_apply_dry_finish(backend)
	if tip_finish:
		_apply_tip_finish(backend)
	var v: SubViewport = lab.preview.viewport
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
	var offset: float = 0.055
	var distance: float = 0.56
	if style=="long_straight":
		offset = 0.23
		distance = 1.10
	elif style in ["wavy","curly","bob","curtains"]:
		offset = 0.11
		distance = 0.78
	lab.preview.frame(backend.body.to_global(bounds.get_center()-Vector3(0,offset,0)),distance,false)
	backend.node.hide()
	var skin: ShaderMaterial = backend._skin_surface
	var bare: ShaderMaterial = Coverage.material()
	var rows: Array[Dictionary] = []
	var directions: Array = ["Front","Left"] if fast and not multi_view else ["Front","Left","Right","Back","Top"]
	if shoulder_review:
		directions.append_array(["Front45","Rear45"])
	for name: String in directions:
		if name in ["Front45","Rear45"]:
			lab.preview.yaw = -PI/4.0 if name=="Front45" else -3.0*PI/4.0
			lab.preview.pitch = 0.0
			lab.preview._update_camera()
		else:
			lab.preview.view(name)
		lab.preview.camera.force_update_transform()
		var stem: String = name.to_lower()
		if fast and not silhouette_review:
			await _image(stem)
			continue
		backend.fiber_node.hide()
		backend.body.material_override = bare
		var mask: Dictionary = Coverage.mask_pixels(await _image(stem+"-mask"))
		backend.body.material_override = skin
		backend.fiber_node.show()
		await _image(stem)
		backend.body.material_override = bare
		for m: ShaderMaterial in backend._ribbon_materials:
			m.set_shader_parameter("debug_coverage",true)
		var geometry: Image = await _image(stem+"-geometry")
		for m: ShaderMaterial in backend._ribbon_materials:
			m.set_shader_parameter("debug_coverage",false)
		backend.body.material_override = skin
		rows.append({"view":name,"coverage":Metrics.measure(geometry,mask.scalp)})
	if dry_finish_ab:
		var source_token: int = backend._ribbon_source_token
		_apply_dry_finish(backend)
		for name: String in directions:
			lab.preview.view(name)
			lab.preview.camera.force_update_transform()
			await _image("finish-"+name.to_lower())
		expect(backend._ribbon_source_token==source_token,"Material-only A/B leaves geometry source intact")
	var part_views: Array[Dictionary] = []
	if part_review:
		var old_target: Vector3 = lab.preview.target
		var old_distance: float = lab.preview.distance
		var old_yaw: float = lab.preview.yaw
		var old_pitch: float = lab.preview.pitch
		var source_token: int = backend._ribbon_source_token
		lab.preview.frame(backend.body.to_global(bounds.get_center()),0.43,true)
		for angle: float in [55.0,89.0]:
			lab.preview.pitch = deg_to_rad(angle)
			lab.preview._update_camera()
			lab.preview.camera.force_update_transform()
			var stem: String = "part-"+str(int(angle))
			await _image(stem)
			backend.fiber_node.hide()
			backend.body.material_override = bare
			var mask: Dictionary = Coverage.mask_pixels(await _image(stem+"-mask"))
			backend.fiber_node.show()
			for m: ShaderMaterial in backend._ribbon_materials:
				m.set_shader_parameter("debug_coverage",true)
			var geometry: Image = await _image(stem+"-geometry")
			for m: ShaderMaterial in backend._ribbon_materials:
				m.set_shader_parameter("debug_coverage",false)
			backend.body.material_override = skin
			part_views.append({"angle_deg":angle,"coverage":Coverage.measure(geometry,mask)})
		lab.preview.target = old_target
		lab.preview.distance = old_distance
		lab.preview.yaw = old_yaw
		lab.preview.pitch = old_pitch
		lab.preview._update_camera()
		expect(backend._ribbon_source_token==source_token,"Part review preserves source")
	if chestnut_ab:
		var source_token: int = backend._ribbon_source_token
		_apply_chestnut_reference(backend)
		for name: String in directions:
			lab.preview.view(name)
			lab.preview.camera.force_update_transform()
			await _image("chestnut-"+name.to_lower())
		lab.preview.frame(backend.body.to_global(bounds.get_center()),0.43,true)
		for angle: float in [55.0,89.0]:
			lab.preview.pitch = deg_to_rad(angle)
			lab.preview._update_camera()
			lab.preview.camera.force_update_transform()
			await _image("chestnut-part-"+str(int(angle)))
		expect(backend._ribbon_source_token==source_token,"Chestnut A/B preserves exact fibre source")
	if tip_finish_ab:
		var source_token: int = backend._ribbon_source_token
		var source_before: Dictionary = backend._scalp_preview.source_data(source_token)
		_apply_tip_finish(backend)
		for name: String in directions:
			lab.preview.view(name)
			lab.preview.camera.force_update_transform()
			await _image("trim-"+name.to_lower())
		expect(backend._ribbon_source_token==source_token and backend._scalp_preview.source_data(source_token).curves==source_before.curves,"Tip A/B preserves exact centerlines")
	expect(lab.identity.groom.to_dictionary()==before,"Author document unchanged")
	var report: Dictionary = {"style":style,"guide_count":guide_count,"count":count,"look":look,"fast":fast,"drape":drape,"compact":compact,"female_review":female_review,"guide_ms":guide_ms,"build_ms":build_ms,"radius_m":guides.parameters().fiber_radius_m,"stats":backend.fiber_stats,"views":rows,"adapter":RenderingServer.get_video_adapter_name()}
	report["preserve_locks"] = preserve_locks
	report["lock_transport"] = lock_strength
	report["lock_spread"] = lock_spread
	report["offline_contact"] = offline_contact
	report["sheet_review"] = sheet_review
	report["section_review"] = section_review
	report["rest_cache_requested"] = not rest_cache.is_empty()
	report["dry_finish"] = dry_finish
	report["dry_finish_ab"] = dry_finish_ab
	report["part_review"] = part_views
	report["silhouette_review"] = silhouette_review
	report["part_balance"] = part_balance
	report["part_binding"] = part_binding
	report["part_density"] = part_density
	report["chestnut_ab"] = chestnut_ab
	report["front_transition"] = front_transition
	report["tip_finish"] = tip_finish
	report["tip_finish_ab"] = tip_finish_ab
	report["gravity_generator_sha256"] = FileAccess.get_sha256(gravity_generator if not gravity_generator.is_empty() else "res://systems/character/groom/curves/reference_long_gravity.gd") if gravity_drape else ""
	report["portrait_gloss"] = portrait_gloss
	report["front_fill"] = front_fill
	report["gravity_drape"] = gravity_drape
	report["shoulder_review"] = shoulder_review
	report["multi_view"] = multi_view
	report["captured_directions"] = directions
	if dry_contact_audit:
		report["dry_contact_audit"] = _audit_dry_source(backend,bounds)
	var f: FileAccess = FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if expect(f!=null,"Write report"):
		f.store_string(JSON.stringify(report,"\t"))
		f.close()
	print("REFERENCE REVIEW ",style," ",count," ",guide_ms,"ms guide ",build_ms,"ms render build")
	_finish()

## Sample the actual full-density published geometry, without modifying it.
## Rest-body contact audit, not a certificate for every fiber or pose.
func _audit_dry_source(backend: RefCounted,bounds: AABB) -> Dictionary:
	var source: Dictionary = backend._scalp_preview.source_data(backend._ribbon_source_token)
	var surface = lab.pick_surface
	if not expect(not source.is_empty() and surface.is_rest_pose() and surface.prepare_contacts(),"Dry audit source and rest body"):
		return {}
	var inv: Transform3D = backend._frame.skin_transform(&"head").orthonormalized().affine_inverse()
	var stride: int = maxi(1,source.curves.size()/384)
	var count: int = 0
	var crossings: int = 0
	var deep: int = 0
	var free_arc: float = 0.0
	var vertical_arc: float = 0.0
	var horizontal_arc: float = 0.0
	var total_arc: float = 0.0
	var max_penetration: float = 0.0
	for id: int in source.curves:
		if id%stride!=0:
			continue
		var line: PackedVector3Array = inv*source.curves[id]
		var hit: bool = false
		var inward: bool = false
		for i: int in range(2,line.size()):
			var a: Vector3 = line[i-1]
			var b: Vector3 = line[i]
			var edge: Vector3 = b-a
			var mid: Vector3 = a.lerp(b,0.5)
			hit = hit or not surface.segment_contact(a,b).is_empty()
			for point: Vector3 in [b,mid]:
				var contact: Dictionary = surface.nearest_contact(point,0.020)
				if contact.get("sign_reliable",false):
					max_penetration = maxf(max_penetration,-float(contact.signed_distance))
					inward = inward or contact.signed_distance < -0.002
			if mid.y<bounds.position.y-0.18:
				var arc: float = edge.length()
				total_arc += arc
				horizontal_arc += Vector2(edge.x,edge.z).length()
				var contact: Dictionary = surface.nearest_contact(mid,0.020)
				if contact.get("distance",0.020)>0.008:
					free_arc += arc
					if edge.normalized().dot(Vector3.DOWN)>=cos(deg_to_rad(15.0)):
						vertical_arc += arc
		count += 1
		crossings += int(hit)
		deep += int(inward)
	var audit: Dictionary = {"sampled":count,"population":source.curves.size(),"crossing_strands":crossings,"inward_over_2mm":deep,"max_reliable_penetration_mm":max_penetration*1000.0,"lower_free_arc_ratio":free_arc/maxf(total_arc,0.000001),"lower_free_vertical_ratio":vertical_arc/maxf(free_arc,0.000001),"lower_horizontal_arc_ratio":horizontal_arc/maxf(total_arc,0.000001)}
	print("DRY_NATIVE_AUDIT ",JSON.stringify(audit))
	return audit

func _apply_portrait_gloss(backend: RefCounted, style: String) -> void:
	# Local A/B only: optical gain and key placement, no gameplay defaults.
	var pigment := Color("#39251d") if style=="curly" else Color("#4b3428")
	if style=="wavy":
		pigment = Color("#594030")
	backend.set_hair_settings({"color":pigment,"melanin":0.50,"redness":0.15,"primary_strength":1.0,"secondary_strength":0.35,"primary_roughness":0.14,"secondary_roughness":0.25,"primary_shift":0.07,"secondary_shift":-0.18,"transmission":0.14,"variation":0.55})
	backend.set_advanced_hair_settings({"root_darkening":0.19,"tip_lightening":0.08,"ambient_fill":0.004})
	lab.hair_lighting.apply(1,false)
	var lights: Array[DirectionalLight3D] = lab.hair_lighting._lights
	lights[0].position = Vector3(-1.7,2.4,3.8)
	lights[0].look_at(Vector3(0,1.35,0))
	lights[0].light_energy = 1.15
	lights[1].light_energy = 0.40
	lights[2].light_energy = 0.75
	lab.hair_lighting._environment.ambient_light_energy = 0.27
	for material: ShaderMaterial in backend._ribbon_materials:
		material.set_shader_parameter("portrait_specular_gain",3.0)

func _apply_dry_finish(backend: RefCounted) -> void:
	# Same light, camera and source as the V12 reference. Reduce broad
	# grey bands and lighten the chestnut pigment subtly, not by emission.
	backend.set_hair_settings({"color":Color("#59402f"),"melanin":0.44,"redness":0.14,"primary_strength":0.88,"secondary_strength":0.40,"primary_roughness":0.20,"secondary_roughness":0.34,"primary_shift":0.07,"secondary_shift":-0.18,"transmission":0.14,"variation":0.72})
	backend.set_advanced_hair_settings({"root_darkening":0.14,"tip_lightening":0.055,"ambient_fill":0.004})
	for material: ShaderMaterial in backend._ribbon_materials:
		material.set_shader_parameter("portrait_specular_gain",1.85)
		material.set_shader_parameter("portrait_dry_finish",1.0)


func _apply_chestnut_reference(backend: RefCounted) -> void:
	# A/B only: darker chestnut absorption and tighter directional lobes.
	# Do not change density, geometry, lights, exposure, or skin coverage.
	backend.set_hair_settings({"color":Color("#3d281e"),"melanin":0.50,"redness":0.15,"primary_strength":1.0,"secondary_strength":0.38,"primary_roughness":0.15,"secondary_roughness":0.30,"primary_shift":0.075,"secondary_shift":-0.18,"transmission":0.17,"variation":0.85})
	backend.set_advanced_hair_settings({"root_darkening":0.19,"tip_lightening":0.045,"ambient_fill":0.004})
	for material: ShaderMaterial in backend._ribbon_materials:
		material.set_shader_parameter("portrait_specular_gain",2.65)
		material.set_shader_parameter("portrait_dry_finish",1.0)


func _apply_tip_finish(backend: RefCounted) -> void:
	for material: ShaderMaterial in backend._ribbon_materials:
		material.set_shader_parameter("portrait_tip_finish",1.0)


func _image(name: String) -> Image:
	for i: int in 6:
		await process_frame
		await RenderingServer.frame_post_draw
	var img: Image = lab.preview.viewport.get_texture().get_image()
	expect(img.get_size()==SIZE and img.save_png(output.path_join(name+".png"))==OK,"Capture "+name)
	return img

func _finish() -> void:
	print("Human groom reference style probe: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
