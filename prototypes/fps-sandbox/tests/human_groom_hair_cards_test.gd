extends SceneTree
const Cards = preload("res://systems/character/groom/rendering/scalp_hair_cards.gd")
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok


func _synthetic() -> void:
	var curves: Dictionary[int,PackedVector3Array] = {}
	var parents: Dictionary = {}
	var widths: Dictionary = {}
	for id: int in range(7,-1,-1):
		var points := PackedVector3Array()
		for row: int in 16:
			points.append(Vector3(float(id%4)*0.0004+float(id/4)*0.02,row*0.006,0.001*sin(row*0.2)))
		curves[id] = points
		parents[id] = id/4
		widths[id] = 0.7
	var strands: Dictionary = {"curves":curves,"parents":parents,"width_scales":widths,"pin_fractions":{}}
	var before: PackedByteArray = var_to_bytes(strands)
	var a: Dictionary = Cards.build(strands,0.00004)
	if not expect(not a.is_empty(),"Synthetic card build"):
		return
	expect(a.card_count==2 and a.vertices==48 and a.triangles==44,"One bounded ribbon per parent")
	var image: Image = a.atlas_image
	expect(image.get_size()==Vector2i(72,68) and image.get_format()==Image.FORMAT_RGBA8,"Atlas size and format")
	var visible: int = 0
	var gutter: bool = true
	for y: int in image.get_height():
		for x: int in image.get_width():
			var alpha: float = image.get_pixel(x,y).a
			if x%Cards.CELL_W<Cards.GUTTER or x%Cards.CELL_W>=Cards.CELL_W-Cards.GUTTER or y<Cards.GUTTER or y>=Cards.CELL_H-Cards.GUTTER:
				gutter = gutter and alpha==0.0
			visible += int(alpha>0.0)
	expect(visible>0 and a.card_covered_texels>0 and gutter,"Real atlas alpha, transparent tile gutters")
	var b: Dictionary = Cards.build(strands,0.00004)
	expect(not b.is_empty() and b.atlas_image.get_data()==image.get_data(),"Deterministic texture bytes")
	expect(var_to_bytes(a.mesh.surface_get_arrays(0))==var_to_bytes(b.mesh.surface_get_arrays(0)),"Deterministic mesh")
	var arrays: Array = a.mesh.surface_get_arrays(0)
	for i: int in a.vertices:
		var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][i]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var tangent := Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2])
		var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
		expect(normal.is_finite() and tangent.is_finite() and absf(normal.dot(tangent))<0.001 and uv.x>0.0 and uv.x<1.0 and uv.y>0.0 and uv.y<1.0,"Finite orthogonal mesh frame and inset UV")
	expect(var_to_bytes(strands)==before,"Source unchanged")
	strands.pin_fractions = {7:[0.5]}
	expect(Cards.build(strands,0.00004).is_empty(),"Attached strands rejected explicitly")
	strands.pin_fractions = {}
	expect(Cards.build(strands,NAN).is_empty() and Cards.build(strands,0.00004,1.0,12,12).is_empty(),"Invalid radius and budget rejected")
	var broken: PackedVector3Array = curves[0].duplicate()
	broken[2] = Vector3(INF,0,0)
	curves[0] = broken
	expect(Cards.build(strands,0.00004).is_empty(),"Nonfinite curve rejected")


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
		quit(1)
		return
	var ref_mesh: Mesh = lab.backend.fiber_node.mesh
	var ref_hash: PackedByteArray = var_to_bytes(ref_mesh.surface_get_arrays(0))
	lab.fiber_lod_menu.select(3)
	lab.fiber_lod_menu.item_selected.emit(3)
	var stats: Dictionary = lab.backend.fiber_stats.duplicate()
	print("CARD METRICS: ",JSON.stringify(stats))
	if expect(stats.get("card_count",0)==768 and lab.backend.fiber_node.visible,"Card representation generated"):
		expect(stats.triangles==768*11*2 and stats.fibers==reference.fibers,"All source strands projected into bounded mesh")
		expect(stats.surface_expand_cache_hit and stats.surface_clump_cache_hit,"Dense source reused")
		expect(stats.card_mean_alpha>0.0 and stats.card_covered_texels>0,"Real atlas has coverage")
		var mesh: Mesh = lab.backend.fiber_node.mesh
		var material: ShaderMaterial = mesh.surface_get_material(0) as ShaderMaterial
		expect(material!=null and lab.backend.fiber_node.material_override==null,"Dedicated card material active")
		expect(lab.hair_panel.card_label.visible and not lab.hair_panel.enabled.visible and not lab.hair_panel.model_menu.visible and not lab.hair_panel.advanced.disabled,"Card settings expose only applicable controls")
		lab.backend.set_fiber_color(Color("#654321"))
		expect(lab.backend.fiber_node.mesh==mesh and material.get_shader_parameter("color")==Color("#654321"),"Color changes material only")
		expect(lab.backend.set_hair_settings({"melanin":0.7,"primary_roughness":0.4}) and is_equal_approx(material.get_shader_parameter("melanin"),0.7) and is_equal_approx(material.get_shader_parameter("roughness"),0.4),"Card pigment and roughness update")
		expect(lab.backend._scalp_preview.optical_volume(mesh).is_empty(),"Fibre optical volume not reused for cards")
		lab._toggle_fibers(true)
		expect(lab.backend.fiber_stats.get("surface_cache_hit",false) and lab.backend.fiber_node.mesh==mesh,"Card mesh cache hit")
	expect(lab.identity.groom.to_dictionary()==before,"Authored groom unchanged")
	lab.fiber_lod_menu.select(0)
	lab.fiber_lod_menu.item_selected.emit(0)
	expect(lab.backend.fiber_node.material_override!=null and var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))==ref_hash,"Exact reference restored")
	expect(lab.hair_panel.enabled.visible and not lab.hair_panel.card_label.visible and lab.hair_panel.model_menu.visible,"Reference material controls restored")
	lab.fiber_toggle.button_pressed = false
	lab.flow_toggle.button_pressed = false
	lab.micro_strength.value = 0
	lab.micro_flyaway.value = 0
	if expect(Example.install(lab),"Install attachment fixture"):
		Example.open_panel(lab)
		var tied: Control = lab.group_panel.tied_panel
		tied.preview_button.pressed.emit()
		if expect(lab.tied_tool.draft_records.size()==1,"Author tie candidate"):
			tied.apply_button.pressed.emit()
			tied.close_button.pressed.emit()
			lab.fiber_count_menu.select(0)
			lab.fiber_toggle.button_pressed = true
			expect(lab.backend.fiber_stats.get("surface_attached",0)>0,"Attached source visible")
			lab.fiber_lod_menu.select(3)
			lab.fiber_lod_menu.item_selected.emit(3)
			expect(lab.fiber_lod_menu.selected==0 and lab.backend.fiber_node.visible and lab.backend.fiber_stats.get("surface_attached",0)>0,"Unsupported card attachment returns to reference")
	lab.queue_free()
	await process_frame
	print("Human groom hair cards: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
