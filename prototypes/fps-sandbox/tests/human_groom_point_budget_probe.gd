extends "res://tests/human_groom_layered_studio_test.gd"
const Metrics = preload("res://tools/human/groom/scalp_longitudinal_metrics.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const Allocation = preload("res://tools/human/groom/scalp_point_budget.gd")
const SUBSET: int = 128
var cases: Array[Dictionary] = []

func _compare(curves: Dictionary, cap: int, stem: String) -> Dictionary:
	var prepared: Dictionary = Volume._prepare(curves,{},Volume.MAX_INDEPENDENT_ROOTS).roots
	var budget: int = 0
	var baseline: Dictionary = {}
	for id: int in prepared:
		var e: Dictionary = prepared[id]
		var fractions: Array[float] = Volume._fractions(e,cap)
		var m: Dictionary = Metrics.measure(e.points,Volume._interpolate(e,fractions),PackedFloat64Array(fractions))
		if m.is_empty():
			expect(false,stem+" invalid baseline")
			return {}
		budget += fractions.size()
		baseline[id] = m
	var started: int = Time.get_ticks_usec()
	var result: Dictionary = Allocation.allocate(curves,budget)
	var elapsed: float = (Time.get_ticks_usec()-started)/1000.0
	if not expect(not result.is_empty() and result.points==budget and result.roots.size()==curves.size(),stem+" exact allocation "+str(cap)):
		return {}
	var exchange_started: int = Time.get_ticks_usec()
	var exchanged: Dictionary = Allocation.exchange(curves,cap)
	var exchange_ms: float = (Time.get_ticks_usec()-exchange_started)/1000.0
	if not expect(not exchanged.is_empty() and exchanged.points==budget and exchanged.final_cost<=exchanged.initial_cost,stem+" guarded exchange "+str(cap)):
		return {}
	var rows: Array[Dictionary] = []
	var good: bool = true
	var total: int = 0
	for id: int in result.roots:
		var r: Dictionary = result.roots[id]
		var e: Dictionary = prepared[id]
		total += r.fractions.size()
		good = good and r.fractions[0]==0.0 and r.fractions[-1]==1.0 and r.fractions[1]==e.all_fractions[1] and r.metrics.root_error_m<=0.000002 and r.metrics.tip_error_m<=0.000002
		var x: Dictionary = exchanged.roots[id]
		good = good and x.fractions[0]==0.0 and x.fractions[-1]==1.0 and x.fractions[1]==e.all_fractions[1] and Allocation._admissible(x.metrics,x.uniform)
		rows.append({"id":id,"baseline":baseline[id],"adaptive":r.metrics,"protected_uniform":x.uniform,"exchange":x.metrics})
	expect(good and total==budget,stem+" endpoints/first edge/point count "+str(cap))
	return {"cap":cap,"points":budget,"allocation_ms":elapsed,"exchange_ms":exchange_ms,"transfers":exchanged.transfers,"initial_cost":exchanged.initial_cost,"final_cost":exchanged.final_cost,"rows":rows}

func _run() -> void:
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
	var recipes: Array[Dictionary] = [{"profile":6,"length":0.12},{"profile":7,"length":0.12},{"profile":8,"length":0.12},{"profile":9,"length":0.12},{"profile":9,"length":0.06}]
	for recipe: Dictionary in recipes:
		lab.fiber_toggle.button_pressed = false
		lab.profile_menu.select(recipe.profile)
		lab.length_slider.value = recipe.length
		var stem: String = "p%02d-%03dmm"%[recipe.profile,roundi(recipe.length*1000)]
		if not expect(lab.generate_groom(),stem+" generate"):
			continue
		var doc: Dictionary = lab.identity.groom.to_dictionary()
		lab.fiber_toggle.button_pressed = true
		var p = lab.backend._scalp_preview
		var all: Dictionary = p._optical_curves.duplicate()
		if not expect(all.size()==3072 and lab.backend.fiber_stats.surface_omitted==0,stem+" complete population"):
			continue
		var ids: Array[int] = []
		ids.assign(all.keys())
		ids.sort()
		var curves: Dictionary = {}
		for i: int in SUBSET:
			var id: int = ids[floori((float(i)+0.5)*ids.size()/SUBSET)]
			curves[id] = all[id]
		var row: Dictionary = {"id":stem,"population":all.size(),"subset":curves.size(),"caps":[]}
		for cap: int in [16,21,32]:
			row.caps.append(_compare(curves,cap,stem))
		expect(lab.identity.groom.to_dictionary()==doc and p._optical_curves==all,stem+" source unchanged")
		cases.append(row)
		print("POINT BUDGET ",stem)
		await process_frame
	var file := FileAccess.open(output.path_join("point-budget-review.json"),FileAccess.WRITE)
	if expect(file!=null,"Manifest"):
		file.store_string(JSON.stringify({"cases":cases,"checks":checks,"failures":failures},"\t"))
		file.close()
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom point budget probe: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
