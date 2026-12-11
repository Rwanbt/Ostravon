extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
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


func _run() -> void:
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	_check_volume(lab)
	await _check_layout(lab)
	_check_attachment(lab)
	_check_mesh_contract()
	lab.queue_free()
	await process_frame
	print("Human groom anatomical studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _check_volume(lab: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab.volume_toggle.button_pressed = true
	lab.fiber_toggle.button_pressed = true
	expect(lab.backend.fiber_stats.get("fibers",0)==12288,"Bundled reference")
	lab.anatomical_toggle.button_pressed = true
	var stats: Dictionary = lab.backend.fiber_stats
	if not expect(lab.backend.fiber_node.visible and stats.get("surface_samples",0)==12288,"Individual roots on actual surface"):
		return
	expect(stats.fibers+stats.surface_omitted+stats.skipped_roots==stats.surface_samples,"All requested strands accounted for")
	expect(stats.vertices<=Volume.DEFAULT_VERTICES and stats.fibers>0,"Bounded nonempty mesh")
	expect(lab.identity.groom.to_dictionary()==original,"Authored IDs and document unchanged")
	expect("racines individuelles" in lab.fiber_count_menu.get_item_text(lab.fiber_count_menu.selected),"Count label reflects root mode")
	expect(not lab.volume_controls.visible,"Bundle-only controls hidden")
	print("Anatomical studio 16: ",stats)
	var mesh: Mesh = lab.backend.fiber_node.mesh
	lab.hair_panel.enabled.button_pressed = true
	expect(lab.backend.fiber_node.mesh==mesh,"Shader change does not rebuild roots")
	lab.backend.set_fiber_color(Color("#654321"))
	expect(lab.backend.fiber_node.mesh==mesh,"Color does not rebuild roots")
	lab.fiber_count_menu.select(4)
	lab._toggle_fibers(true)
	stats = lab.backend.fiber_stats
	expect(stats.get("surface_samples",0)==24576 and stats.vertices<=Volume.DEFAULT_VERTICES,"24 576 requested independent roots")
	expect(stats.fibers+stats.surface_omitted+stats.skipped_roots==stats.surface_samples,"Maximum count accounted for")
	print("Anatomical studio 32: ",stats)
	lab.backend.suspend_blend_preview(true)
	expect(not lab.backend.fiber_node.visible,"Suspended during edit")
	lab.backend.suspend_blend_preview(false)
	expect(lab.backend.fiber_node.visible,"Restored after edit")
	lab.anatomical_toggle.button_pressed = false
	expect(lab.backend.fiber_stats.get("fibers",0)==24576 and not lab.backend.fiber_stats.has("surface_samples"),"Return to bundled reference")
	expect(lab.identity.groom.to_dictionary()==original,"Preview mode leaves document unchanged")
	lab.fiber_toggle.button_pressed = false


func _check_layout(lab: Control) -> void:
	lab.fiber_count_menu.select(0)
	lab.anatomical_toggle.button_pressed = true
	lab.fiber_toggle.button_pressed = true
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.RENDER]
		for control: Control in [lab.fiber_toggle,lab.anatomical_toggle,lab.fiber_count_menu,lab.fiber_width_menu,lab.hair_panel.enabled]:
			expect(control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect()),"Primary roots control visible at %s: %s"%[resolution,control.name])
	lab.fiber_toggle.button_pressed = false


func _check_attachment(lab: Control) -> void:
	if not expect(Example.install(lab),"Install nine guide ponytail fixture"):
		return
	Example.open_panel(lab)
	var tied: Control = lab.group_panel.tied_panel
	tied.preview_button.pressed.emit()
	if not expect(lab.tied_tool.draft_records.size()==1,"Author tie candidate"):
		return
	tied.apply_button.pressed.emit()
	tied.close_button.pressed.emit()
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.fiber_count_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	var stats: Dictionary = lab.backend.fiber_stats
	print("Anatomical tied studio: ",stats)
	expect(lab.backend.fiber_node.visible and stats.get("surface_samples",0)==3072,"Individual roots with attachment")
	expect(stats.get("surface_attached",0)>0,"Generated strands follow attachment")
	expect(stats.get("surface_pin_error_m",INF)<=0.000002,"Attachment centreline residual bounded")
	expect(lab.backend.accessory_preview.fit_status[0].valid and lab.backend.accessory_preview.nodes[0].visible,"Persistent accessory still visible")
	expect(lab.identity.groom.to_dictionary()==original,"Attachments and authored curves unchanged")
	lab.fiber_toggle.button_pressed = false


func _check_mesh_contract() -> void:
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*0.01,Vector3.UP*0.02,Vector3.UP*0.03])
	var curves: Dictionary[int,PackedVector3Array] = {900:points}
	expect(Volume.build(curves,1,0.00004).is_empty(),"Old root limit preserved")
	var result: Dictionary = Volume.build(curves,1,0.00004,1.0,{"independent_roots":true,"width_scales":{900:0.5},"variation":0.0,"spread_m":0.0})
	expect(not result.is_empty() and result.get("fibers",0)==1,"New root ID accepted only in independent mode")
	expect(Volume.build(curves,2,0.00004,1.0,{"independent_roots":true}).is_empty(),"Cannot duplicate independent roots")
	expect(Volume.build(curves,1,0.00004,1.0,{"independent_roots":true,"width_scales":{900:0.1}}).is_empty(),"Invalid width rejected")
	if not result.is_empty():
		var vertices: PackedVector3Array = result.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var center: Vector3 = (vertices[0]+vertices[1]+vertices[2])/3.0
		expect(center.length()<0.000001,"Root center exact")
		expect(absf(vertices[0].distance_to(center)-0.000016)<0.000001,"Fine root actual radius")
