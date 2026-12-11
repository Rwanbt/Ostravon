extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Lod = preload("res://systems/character/groom/rendering/scalp_fiber_lod.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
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
		var origin := Vector3(id*0.001,0,0)
		var points := PackedVector3Array()
		for index: int in 16:
			points.append(origin+Vector3(0,index*0.008,0.001*sin(index*0.2)))
		curves[id] = points
		parents[id] = id/4
		widths[id] = 0.5+id*0.025
	var strands: Dictionary = {"curves":curves,"parents":parents,"width_scales":widths,"pin_fractions":{15:[0.5]}}
	var original: PackedByteArray = var_to_bytes(strands)
	var near: Dictionary = Lod.select(strands,1,32)
	var mid: Dictionary = Lod.select(strands,2,32)
	if not expect(not near.is_empty() and not mid.is_empty(),"Both synthetic profiles valid"):
		return
	expect(near.curves.size()==8 and mid.curves.size()==4,"Exact fibre budgets")
	expect(mid.curves.has(15) and mid.pin_fractions[15]==[0.5],"Late pinned ID retained")
	expect(mid.parents.values().size()==4 and mid.parents.values().has(0) and mid.parents.values().has(1) and mid.parents.values().has(2) and mid.parents.values().has(3),"All parent partitions retained")
	for id: int in mid.curves:
		expect(near.curves.has(id) and mid.curves[id]==curves[id] and mid.width_scales[id]==widths[id],"Nested unchanged source centerline and width")
	expect(near.max_samples==14 and mid.max_samples==10,"Point budgets")
	var mesh: Dictionary = Volume.build(mid.curves,1,0.00004,1.0,{"independent_roots":true,"spread_m":0.0,"pin_fractions":mid.pin_fractions,"width_scales":mid.width_scales,"max_samples":mid.max_samples})
	expect(not mesh.is_empty() and mesh.pin_samples==1 and mesh.max_pin_offset_m==0.0 and mesh.triangles<=4*9*6,"Mesh preserves required attachment sample")
	expect(var_to_bytes(strands)==original,"Source not mutated")
	var reordered: Dictionary = strands.duplicate()
	var ordered: Dictionary[int,PackedVector3Array] = {}
	for id: int in range(16):
		ordered[id] = curves[id]
	reordered.curves = ordered
	expect(Lod.select(reordered,2,32)==mid,"Deterministic independent of input dictionary order")
	strands.pin_fractions = {12:[0.5],13:[0.5],14:[0.5],15:[0.5]}
	expect(Lod.select(strands,2,32).is_empty(),"Impossible budget refuses without losing pins or parents")
	expect(Lod.select(strands,3,32).is_empty() and Lod.select(strands,1,3).is_empty(),"Invalid profile/sample cap")


func _run() -> void:
	_synthetic()
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Studio ready"):
		quit(1)
		return
	lab.groom_start_menu.select(1)
	lab.groom_guide_density.select(1)
	lab.groom_hairline_flow.value = 50
	if not expect(lab.generate_groom(),"Generate anatomical coiffure"):
		quit(1)
		return
	var before: Dictionary = lab.identity.groom.to_dictionary()
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.micro_strength.value = 50
	lab.micro_flyaway.value = 35
	lab.fiber_count_menu.select(4)
	lab.fiber_toggle.button_pressed = true
	var reference: Dictionary = lab.backend.fiber_stats.duplicate()
	if not expect(reference.get("fibers",0)==24576,"Dense source fixture"):
		printerr("STATS: ",reference)
		quit(1)
		return
	var reference_mesh: Mesh = lab.backend.fiber_node.mesh
	var source: Dictionary = lab.backend._scalp_preview._clumped_strands
	var reference_hash: String = _mesh_hash(reference_mesh)
	expect(lab.fiber_lod_menu.visible and lab.fiber_lod_menu.selected==0,"Opt-in reference default")
	print("LOD reference: ",JSON.stringify(reference))
	var last: Dictionary = reference
	for level: int in [1,2]:
		lab.fiber_lod_menu.select(level)
		lab.fiber_lod_menu.item_selected.emit(level)
		var stats: Dictionary = lab.backend.fiber_stats.duplicate()
		if not expect(stats.get("lod_level",-1)==level and lab.backend.fiber_node.visible,"LOD profile applied"):
			printerr("STATS: ",stats)
			continue
		expect(stats.fibers==24576/(2 if level==1 else 4),"Exact dense fibre budget")
		expect(stats.vertices<=stats.fibers*(14 if level==1 else 10)*3,"Vertex cap")
		expect(stats.triangles<last.triangles and stats.skipped_roots==0,"Strictly reduced geometry without omissions")
		expect(stats.surface_expand_cache_hit and stats.surface_clump_cache_hit,"LOD reuses final dense source")
		expect(lab.backend._scalp_preview._clumped_strands==source,"Source stays identical")
		expect(lab.backend._scalp_preview._optical_curves.size()==24576,"Full-source optical density retained")
		expect(lab.backend._scalp_preview.optical_volume(reference_mesh).is_empty(),"Old optical mesh rejected")
		expect(lab.identity.groom.to_dictionary()==before,"Document unchanged")
		print("LOD ",level,": ",JSON.stringify(stats))
		last = stats
	lab.fiber_lod_menu.select(0)
	lab.fiber_lod_menu.item_selected.emit(0)
	expect(lab.backend.fiber_stats.get("fibers",0)==24576 and _mesh_hash(lab.backend.fiber_node.mesh)==reference_hash,"Exact reference restored")
	expect(lab.identity.groom.to_dictionary()==before,"Reference restoration leaves document unchanged")
	_attached(lab)
	lab.queue_free()
	await process_frame
	print("Human groom fibre LOD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _attached(lab: Control) -> void:
	lab.fiber_toggle.button_pressed = false
	lab.flow_toggle.button_pressed = false
	lab.micro_strength.value = 0
	lab.micro_flyaway.value = 0
	if not expect(Example.install(lab),"Install nine guide ponytail fixture"):
		return
	Example.open_panel(lab)
	var tied: Control = lab.group_panel.tied_panel
	tied.preview_button.pressed.emit()
	if not expect(tied.preview_button!=null and lab.tied_tool.draft_records.size()==1,"Author tie candidate"):
		return
	tied.apply_button.pressed.emit()
	tied.close_button.pressed.emit()
	var before: Dictionary = lab.identity.groom.to_dictionary()
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.fiber_count_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	var source: Dictionary = lab.backend.fiber_stats.duplicate()
	if not expect(source.get("surface_attached",0)>0 and source.get("pin_samples",0)>0,"Real attachment in source mesh"):
		return
	lab.fiber_lod_menu.select(1)
	lab.fiber_lod_menu.item_selected.emit(1)
	var stats: Dictionary = lab.backend.fiber_stats
	expect(stats.get("lod_level",0)==1 and stats.get("pin_samples",0)==source.pin_samples,"All real pinned samples retained")
	expect(stats.get("max_pin_offset_m",INF)==0.0 and stats.get("surface_pin_error_m",INF)<=0.000002,"Attachment residual bounded")
	expect(lab.backend.accessory_preview.fit_status[0].valid and lab.backend.accessory_preview.nodes[0].visible,"Persistent accessory still visible")
	expect(lab.identity.groom.to_dictionary()==before,"Attached document unchanged")
	print("LOD attached: source fibres=",source.fibers," LOD fibres=",stats.get("fibers",0)," pins=",stats.get("pin_samples",0))


func _mesh_hash(mesh: Mesh) -> String:
	if mesh==null or mesh.get_surface_count()==0:
		return ""
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(mesh.surface_get_arrays(0)))
	return context.finish().hex_encode()
