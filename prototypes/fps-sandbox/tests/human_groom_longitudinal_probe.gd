extends "res://tests/human_groom_layered_studio_test.gd"
const Metrics = preload("res://tools/human/groom/scalp_longitudinal_metrics.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const Opt = preload("res://tools/human/groom/scalp_longitudinal_optimizer.gd")
const SUBSET: int = 128
const OPT_SUBSET: int = 32
var cases: Array[Dictionary] = []

func _measure_mesh(curves: Dictionary[int,PackedVector3Array], widths: Dictionary, cap: int, variation: float, stem: String, pins: Dictionary = {}) -> Dictionary:
	var built: Dictionary = Volume.build(curves,1,0.00004,1.0,{"independent_roots":true,"spread_m":0.0,"variation":variation,"max_samples":cap,"width_scales":widths,"pin_fractions":pins})
	if not expect(not built.is_empty() and built.get("fibers",0)==curves.size() and built.get("skipped_roots",-1)==0,stem+" all tubes emitted"):
		return {}
	var arrays: Array = built.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var ids: Array[int] = []
	ids.assign(curves.keys())
	ids.sort()
	var cursor: int = 0
	var rows: Array[Dictionary] = []
	var good: bool = true
	var root_max: float = 0.0
	var tip_max: float = 0.0
	for id: int in ids:
		var centers := PackedVector3Array()
		var fractions := PackedFloat64Array()
		while cursor+2<vertices.size():
			var fraction: float = uv[cursor].x
			if (centers.is_empty() and fraction!=0.0) or (not centers.is_empty() and fraction<=fractions[-1]) or absf(uv[cursor+1].x-fraction)>0.000001 or absf(uv[cursor+2].x-fraction)>0.000001:
				good = false
				break
			centers.append((vertices[cursor]+vertices[cursor+1]+vertices[cursor+2])/3.0)
			fractions.append(fraction)
			cursor += 3
			if fraction==1.0:
				break
		var m: Dictionary = Metrics.measure(curves[id],centers,fractions)
		if m.is_empty():
			good = false
			break
		root_max = maxf(root_max,m.root_error_m)
		tip_max = maxf(tip_max,m.tip_error_m)
		m.id = id
		rows.append(m)
	expect(good and cursor==vertices.size() and rows.size()==ids.size(),stem+" exact ordered ring decoding")
	expect(root_max<=0.000002 and (variation>0.0 or tip_max<=0.000002),stem+" root and unshortened tip preserved")
	var stats: Dictionary = built.duplicate()
	stats.erase("mesh")
	return {"id":stem,"cap":cap,"variation":variation,"stats":stats,"rows":rows}

func _compare_selectors(curves: Dictionary[int,PackedVector3Array], cap: int, stem: String) -> Dictionary:
	var prepared: Dictionary = Volume._prepare(curves,{},Volume.MAX_INDEPENDENT_ROOTS).roots
	var rows: Array[Dictionary] = []
	var valid: bool = true
	var max_worse: float = 0.0
	for id: int in prepared:
		var entry: Dictionary = prepared[id]
		var fractions: Array[float] = Volume._fractions(entry,cap)
		var baseline: Dictionary = Metrics.measure(entry.points,Volume._interpolate(entry,fractions),PackedFloat64Array(fractions))
		var optimal: Dictionary = Opt.select(entry.points,cap,false)
		var protected: Dictionary = Opt.select(entry.points,cap,true)
		var opt: Dictionary = Metrics.measure(entry.points,optimal.points,optimal.fractions)
		var pro: Dictionary = Metrics.measure(entry.points,protected.points,protected.fractions)
		if baseline.is_empty() or opt.is_empty() or pro.is_empty():
			valid = false
			continue
		valid = valid and opt.rendered_points==baseline.rendered_points and pro.rendered_points==baseline.rendered_points and protected.indices[1]==1 and protected.points[0]==entry.points[0] and protected.points[-1]==entry.points[-1]
		# The unconstrained optimum must not be worse than the legacy
		# subsequence. Allow only float rounding at source-arc interpolation.
		max_worse = maxf(max_worse,opt.max_error_m-baseline.max_error_m)
		rows.append({"id":id,"baseline":baseline,"minimax":opt,"protected_minimax":pro})
	expect(valid and rows.size()==curves.size() and max_worse<=0.000002,stem+" fixed knot budget and optimum")
	return {"id":stem,"cap":cap,"rows":rows}

func _run() -> void:
	var candidate: bool = "--candidate" in OS.get_cmdline_user_args()
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.size = Vector2i(1280,720)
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
	lab.fiber_count_menu.select(0)
	lab.fiber_width_menu.select(0)
	lab.fiber_lod_menu.select(0)
	var recipes: Array[Dictionary] = []
	for profile: int in lab.profile_menu.item_count:
		recipes.append({"profile":profile,"length":0.12})
	recipes.append({"profile":9,"length":0.06})
	recipes.append({"profile":0,"length":0.24})
	for recipe: Dictionary in recipes:
		if candidate and recipe.profile<7 and recipe.length<0.2:
			continue
		lab.fiber_toggle.button_pressed = false
		lab.profile_menu.select(recipe.profile)
		lab.length_slider.value = recipe.length
		var stem: String = "p%02d-%03dmm"%[recipe.profile,roundi(recipe.length*1000)]
		if not expect(lab.generate_groom(),stem+" generate"):
			continue
		var document: Dictionary = lab.identity.groom.to_dictionary()
		lab.fiber_toggle.button_pressed = true
		var p = lab.backend._scalp_preview
		var all: Dictionary = p._optical_curves.duplicate()
		if not expect(all.size()==3072 and lab.backend.fiber_stats.get("surface_omitted",-1)==0,stem+" source population"):
			continue
		var ids: Array[int] = []
		ids.assign(all.keys())
		ids.sort()
		var curves: Dictionary[int,PackedVector3Array] = {}
		var widths: Dictionary = {}
		# Fixed stratification over stable IDs, same subset at every cap.
		var subset: int = OPT_SUBSET if candidate else SUBSET
		for i: int in subset:
			var id: int = ids[floori((float(i)+0.5)*ids.size()/subset)]
			curves[id] = all[id]
			widths[id] = p._optical_widths[id]
		var row: Dictionary = {"id":stem,"profile":recipe.profile,"length_m":recipe.length,"population":all.size(),"subset":curves.size(),"caps":[]}
		if candidate:
			for cap: int in [16,21,32]:
				row.caps.append(_compare_selectors(curves,cap,stem+" cap "+str(cap)))
		else:
			for cap: int in [16,21,32,64]:
				row.caps.append(_measure_mesh(curves,widths,cap,0.0,stem+" cap "+str(cap)))
			if recipe.profile==9 or (recipe.profile==0 and recipe.length>0.2):
				row.caps.append(_measure_mesh(curves,widths,21,0.5,stem+" cap21 default variation"))
		expect(lab.identity.groom.to_dictionary()==document and p._optical_curves==all,stem+" source unchanged")
		cases.append(row)
		print("LONGITUDINAL ",stem," subset ",curves.size())
		await process_frame
	var file := FileAccess.open(output.path_join("longitudinal-review.json"),FileAccess.WRITE)
	if expect(file!=null,"Manifest"):
		file.store_string(JSON.stringify({"candidate":candidate,"cases":cases,"checks":checks,"failures":failures},"\t"))
		file.close()
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom longitudinal: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
