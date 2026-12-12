extends "res://tests/human_groom_layered_studio_test.gd"
const Preview = preload("res://systems/character/groom/rendering/scalp_strand_preview.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const Frames = preload("res://systems/character/groom/curves/curve_frames.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Flow = preload("res://systems/character/groom/rendering/scalp_flow_expansion.gd")
const Clump = preload("res://systems/character/groom/rendering/scalp_micro_clump.gd")
const SkinSurface = preload("res://systems/character/groom/anatomy/body_skin_surface.gd")
func _run() -> void:
	var directory: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not directory.is_absolute_path() or DirAccess.make_dir_recursive_absolute(directory)!=OK:
		printerr("Absolute capture directory required")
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
	var profile: int = 9
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="):
			profile = int(arg.trim_prefix("--profile="))
	if not expect(profile==9,"Supported comparison profile"):
		quit(1)
		return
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
	lab.fiber_count_menu.select(6)
	lab.fiber_width_menu.select(0)
	lab.fiber_filter_menu.select(2)
	lab.fiber_lod_menu.select(7)
	# Reproduce the backend pipeline without publishing or retrying failed meshes.
	lab.dense_toggle.button_pressed = true
	var b = lab.backend
	var prepared: Dictionary = b._prepare_volume_curves()
	var neutral: Dictionary = b._neutral_roots
	var fitted: Dictionary = b.fitted
	var head: Transform3D = b._frame.skin_transform(&"head").orthonormalized()
	var mesh: ArrayMesh = b.body.mesh
	var count: int = 98304
	var density: float = float(lab.hairline_density_menu.get_selected_id())*0.01
	var taper: float = float(lab.hairline_taper_menu.get_selected_id())*0.01
	var flow_strength: float = float(lab.flow_strength_menu.get_selected_id())*0.01
	var labels: Dictionary = b._flow_labels(prepared.curves)
	var sampler = Samples.new()
	print("INPUT ",JSON.stringify({"guides":prepared.curves.size(),"density":density,"taper":taper,"flow":flow_strength,"volume":lab._volume_options()}))
	if not expect(sampler.configure(mesh,neutral.positions,count,density,0.0),"Sampling configured"):
		quit(1)
		return
	var samples: Dictionary = sampler.evaluate(b.body)
	if not expect(not samples.is_empty(),"Sampling evaluated"):
		quit(1)
		return
	samples.positions = head*samples.positions
	var normals: PackedVector3Array = samples.normals
	for index: int in normals.size():
		normals[index] = (head.basis*normals[index]).normalized()
	samples.normals = normals
	samples.erase("frames")
	var weights = Preview._build_flow_weights(mesh,neutral,labels,count,sampler)
	if not expect(weights!=null,"Flow stencils"):
		quit(1)
		return
	var canonical_normals: PackedVector3Array = fitted.normals.duplicate()
	for index: int in canonical_normals.size():
		canonical_normals[index] = (head.basis*canonical_normals[index]).normalized()
	var expanded: Dictionary = Flow.expand(samples,head*fitted.positions,canonical_normals,prepared.curves,prepared.pin_fractions,weights,{"strength":flow_strength,"labels":labels,"regional_taper":taper})
	if not expect(not expanded.is_empty(),"Expanded"):
		quit(1)
		return
	print("EXPANSION count=",expanded.curves.size()," omitted=",expanded.omitted," reasons=",expanded.omitted_reasons," blend=",expanded.blended)
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var neutral_samples: Dictionary = SkinSurface.evaluate_roots(vertices,sampler.triangles,sampler.weights)
	var strands: Dictionary = Clump.apply(expanded,neutral_samples.positions,labels,lab.micro_strength.value*0.01,lab.micro_radius.value*0.001,lab.micro_flyaway.value*0.01)
	if not expect(not strands.is_empty(),"Clump"):
		quit(1)
		return
	print("CLUMP count=",strands.curves.size()," changed=",strands.clump_changed)
	var minimum := Vector3(INF,INF,INF)
	var maximum := Vector3(-INF,-INF,-INF)
	var lengths := PackedFloat64Array()
	var min_edge: float = INF
	var max_length: float = 0.0
	var invalid: int = 0
	for id: int in strands.curves:
		var path: PackedVector3Array = strands.curves[id]
		var length: float = 0.0
		for i: int in path.size():
			minimum = minimum.min(path[i])
			maximum = maximum.max(path[i])
			if not path[i].is_finite():
				invalid += 1
			if i>0:
				var edge: float = path[i].distance_to(path[i-1])
				min_edge = minf(min_edge,edge)
				length += edge
		lengths.append(length)
		max_length = maxf(max_length,length)
	var extent: Vector3 = maximum-minimum
	for n: int in [48,44,40,36,32,28,24]:
		var cell: float = (extent[extent.max_axis_index()]+0.016)/float(n-3)
		var requested: int = 0
		for length: float in lengths:
			requested += maxi(1,ceili(length/(0.5*cell)))
		print("OPTICAL BUDGET n=",n," samples=",requested," cell=",cell," extent=",extent," min_edge=",min_edge," max_length=",max_length," nonfinite=",invalid)
	var roots: Dictionary = Volume._prepare(strands.curves,strands.pin_fractions,98304).roots
	print("PREPARED count=",roots.size())
	var rejected: Array = []
	var emission_rejected: Array = []
	var recovered: int = 0
	var examples: Array = []
	var minimum_dot: float = 1.0
	for id: int in roots:
		var e: Dictionary = roots[id]
		var fractions: Array[float] = Volume._fractions(e,16)
		var points: PackedVector3Array = Volume._interpolate(e,fractions)
		var frames: Array[Basis] = Frames.transport(points,Vector3.RIGHT) if Volume._distinct(points) else []
		if frames.size()==points.size():
			var rng := RandomNumberGenerator.new()
			rng.seed = id+918273
			rng.randf()
			rng.randf()
			rng.randf()
			rng.randf_range(-0.2,0.2)
			rng.randf()
			var shortened: PackedVector3Array = points.duplicate()
			shortened[-1] = shortened[-1].lerp(shortened[-2],rng.randf()*0.35*0.5)
			if not Volume._distinct(shortened) or Frames.transport(shortened,frames[0].x).size()!=points.size():
				var alternative: Dictionary = Volume._recover_frames(e,fractions,id,0.5)
				var coords: Array = []
				for point: Vector3 in e.points:
					coords.append([point.x,point.y,point.z])
				emission_rejected.append({"id":id,"recovered":not alternative.is_empty(),"points":coords})
		if frames.size()!=points.size():
			var dot: float = 1.0
			var prev: Vector3 = (points[1]-points[0]).normalized()
			for i: int in points.size():
				var next: Vector3 = (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
				dot = minf(dot,prev.dot(next))
				prev = next
			minimum_dot = minf(minimum_dot,dot)
			var alternative: Dictionary = Volume._recover_frames(e,fractions,id,0.5)
			recovered += int(not alternative.is_empty())
			if examples.size()<2:
				var coords: Array = []
				for point: Vector3 in e.points:
					coords.append([point.x,point.y,point.z])
				examples.append({"id":id,"points":coords,"alternative_error_m":alternative.get("error",-1)})
			rejected.append({"id":id,"parent":strands.parents[id],"points":points.size(),"min_dot":dot,"distinct":Volume._distinct(points)})
			if rejected.size()<=5:
				print("REJECTED ",rejected[-1])
	print("FRAME REJECTED ",rejected.size()," minimum dot ",minimum_dot," recovered ",recovered)
	var file := FileAccess.open(OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR").path_join("4c-stage.json"),FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"expanded":expanded.curves.size(),"omitted":expanded.omitted,"omitted_reasons":expanded.omitted_reasons,"clumped":strands.curves.size(),"prepared":roots.size(),"frame_rejected":rejected,"recovered":recovered,"examples":examples,"emission_rejected":emission_rejected},"\t"))
		file.close()
	print("EMISSION REJECTED ",emission_rejected.size())
	var all_recovered: bool = recovered==rejected.size()
	for row: Dictionary in emission_rejected:
		all_recovered = all_recovered and row.recovered
	quit(0 if all_recovered and roots.size()==count and expanded.omitted==0 and file!=null else 1)
