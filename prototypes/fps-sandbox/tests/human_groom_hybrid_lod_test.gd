extends SceneTree
const Hybrid = preload("res://systems/character/groom/rendering/scalp_hybrid_lod.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition


func _synthetic() -> void:
	var curves: Dictionary[int,PackedVector3Array] = {}
	var parents: Dictionary = {}
	var widths: Dictionary = {}
	for id: int in range(15,-1,-1):
		var points := PackedVector3Array()
		for row: int in 16:
			points.append(Vector3(id*0.0004,row*0.006,0.001*sin(row*0.2)))
		curves[id] = points
		parents[id] = id/4
		widths[id] = 0.7
	var pins: Dictionary = {15:[0.5]}
	var source: Dictionary = {"curves":curves,"parents":parents,"width_scales":widths,"pin_fractions":pins}
	var labels: Dictionary = {0:0,1:768,2:0,3:0}
	var original: PackedByteArray = var_to_bytes(source)
	var hybrid: Dictionary = Hybrid.build(source,labels,0.00004,1.0,{"variation":0.5})
	if not expect(not hybrid.is_empty(),"Mixed synthetic construction"):
		return
	expect(hybrid.hybrid_tube_fibers==8 and hybrid.hybrid_card_source_fibers==8 and hybrid.card_count==2,"All pinned and protected parents retained without duplication")
	expect(hybrid.mesh.get_surface_count()==2 and hybrid.hybrid_tube_surface==1,"Two distinct material surfaces")
	expect(hybrid.pin_samples==1 and hybrid.max_pin_offset_m==0.0,"Pinned sample preserved")
	var tube_curves: Dictionary[int,PackedVector3Array] = {}
	var tube_widths: Dictionary = {}
	for id: int in [4,5,6,7,12,13,14,15]:
		tube_curves[id] = curves[id]
		tube_widths[id] = widths[id]
	var oracle: Dictionary = Volume.build(tube_curves,1,0.00004,1.0,{"independent_roots":true,"spread_m":0.0,"pin_fractions":pins,"width_scales":tube_widths,"variation":0.5})
	expect(not oracle.is_empty() and hybrid.vertices==oracle.vertices+48 and hybrid.triangles==oracle.triangles+44,"Combined geometric budget")
	var a: Array = hybrid.mesh.surface_get_arrays(1)
	var b: Array = oracle.mesh.surface_get_arrays(0)
	expect(a[Mesh.ARRAY_VERTEX]==b[Mesh.ARRAY_VERTEX] and a[Mesh.ARRAY_INDEX]==b[Mesh.ARRAY_INDEX] and a[Mesh.ARRAY_COLOR]==b[Mesh.ARRAY_COLOR],"Protected tube positions, indices and color match oracle")
	var again: Dictionary = Hybrid.build(source,labels,0.00004,1.0,{"variation":0.5})
	expect(not again.is_empty() and var_to_bytes(again.mesh.surface_get_arrays(0))==var_to_bytes(hybrid.mesh.surface_get_arrays(0)) and again.atlas_image.get_data()==hybrid.atlas_image.get_data(),"Deterministic cards and atlas")
	expect(Hybrid.build(source,labels,0.00004,1.0,{"max_vertices":90}).is_empty(),"Impossible joint budget rejects")
	expect(Hybrid.build(source,{0:768,1:768,2:768,3:768},0.00004,1.0,{}).is_empty(),"All protected refuses rather than silently converting")
	expect(Hybrid.build(source,labels,0.00004,1.0,{"variation":NAN}).is_empty(),"Invalid option rejects")
	expect(var_to_bytes(source)==original,"Source unchanged")
	var no_pins: Dictionary = source.duplicate()
	no_pins.pin_fractions = {}
	var all_cards: Dictionary = Hybrid.build(no_pins,{},0.00004,1.0,{"max_samples":4})
	expect(not all_cards.is_empty() and all_cards.hybrid_tube_fibers==0 and all_cards.mesh.get_surface_count()==1,"Unprotected source uses cards only")


func _run() -> void:
	_synthetic()
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Studio ready"):
		quit(1)
		return
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	if expect(Example.install(lab),"Install attachment fixture"):
		Example.open_panel(lab)
		var tied: Control = lab.group_panel.tied_panel
		tied.preview_button.pressed.emit()
		if expect(lab.tied_tool.draft_records.size()==1,"Author tie candidate"):
			tied.apply_button.pressed.emit()
			tied.close_button.pressed.emit()
			var before: Dictionary = lab.identity.groom.to_dictionary()
			lab.fiber_count_menu.select(0)
			lab.fiber_toggle.button_pressed = true
			var reference: Dictionary = lab.backend.fiber_stats.duplicate()
			if expect(reference.get("surface_attached",0)>0 and reference.get("fibers",0)==3072,"Attached reference"):
				var ref_hash: PackedByteArray = var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))
				lab.fiber_lod_menu.select(4)
				lab.fiber_lod_menu.item_selected.emit(4)
				var stats: Dictionary = lab.backend.fiber_stats.duplicate()
				print("HYBRID METRICS: ",JSON.stringify(stats))
				if expect(lab.fiber_lod_menu.selected==4 and stats.get("hybrid_tube_fibers",0)>0 and stats.get("hybrid_card_source_fibers",0)>0,"Hybrid accepted for real tied groom"):
					var mesh: Mesh = lab.backend.fiber_node.mesh
					expect(stats.fibers==reference.fibers and stats.triangles<reference.triangles,"Same source count, reduced triangles")
					expect(stats.surface_attached==reference.surface_attached and stats.pin_samples==reference.pin_samples and stats.max_pin_offset_m==0.0,"Attachment samples retained")
					expect(mesh.get_surface_count()==2 and lab.backend.fiber_node.material_override==null and lab.backend.fiber_node.get_surface_override_material(1)!=null,"Both materials bound")
					expect(lab.backend._scalp_preview.optical_volume(mesh).is_empty(),"No stale optical texture")
					lab.backend.set_fiber_color(Color("#654321"))
					var material: ShaderMaterial = mesh.surface_get_material(0) as ShaderMaterial
					expect(lab.backend.fiber_node.mesh==mesh and material.get_shader_parameter("color")==Color("#654321"),"Material update does not rebuild")
					lab._toggle_fibers(true)
					expect(lab.backend.fiber_stats.get("surface_cache_hit",false) and lab.backend.fiber_node.mesh==mesh,"Hybrid cache hit")
				lab.fiber_lod_menu.select(0)
				lab.fiber_lod_menu.item_selected.emit(0)
				expect(lab.backend.fiber_node.material_override!=null and var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))==ref_hash,"Exact reference restored")
				expect(lab.identity.groom.to_dictionary()==before,"Authored document unchanged")
	lab.queue_free()
	await process_frame
	print("Human groom hybrid LOD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
