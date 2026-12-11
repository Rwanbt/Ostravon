extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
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

func _run() -> void:
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Studio ready"):
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.fiber_count_menu.select(0)
	lab.fiber_width_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	var before: Dictionary = lab.identity.groom.to_dictionary()
	var baseline: Dictionary = lab.backend.fiber_stats.duplicate(true)
	if not expect(baseline.get("surface_samples",0)==3072 and lab.backend.fiber_node.visible,"Reference independent fibres"):
		quit(1)
		return
	expect(lab.micro_controls.is_visible_in_tree(),"Micro controls visible")
	var baseline_bytes: PackedByteArray = var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))
	lab.micro_strength.value = 50.0
	expect(lab.backend.fiber_stats==baseline,"Editing settings alone does not rebuild")
	lab._toggle_fibers(true)
	var clumped: Dictionary = lab.backend.fiber_stats.duplicate(true)
	if not expect(clumped.get("clump_changed",0)>0 and lab.backend.fiber_node.visible,"Micro-clump mesh generated"):
		printerr(lab.status.text)
		quit(1)
		return
	expect(clumped.fibers==baseline.fibers and clumped.vertices==baseline.vertices and clumped.triangles==baseline.triangles and clumped.surface_omitted==baseline.surface_omitted,"Same geometry budget")
	expect(var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))!=baseline_bytes,"Actual mesh changed")
	expect(lab.identity.groom.to_dictionary()==before,"Authored curves unchanged")
	var mesh_id: int = lab.backend.fiber_node.mesh.get_instance_id()
	lab._toggle_fibers(true)
	expect(lab.backend.fiber_stats.get("surface_cache_hit",false) and lab.backend.fiber_node.mesh.get_instance_id()==mesh_id,"Clump cache reused")
	lab.micro_radius.value = 10.0
	lab._toggle_fibers(true)
	expect(not lab.backend.fiber_stats.get("surface_cache_hit",true),"Radius invalidates cache")
	lab.micro_flyaway.value = 35.0
	lab._toggle_fibers(true)
	expect(not lab.backend.fiber_stats.get("surface_cache_hit",true),"Flyaway invalidates cache")
	lab.micro_strength.value = 0.0
	lab.micro_radius.value = 6.0
	lab.micro_flyaway.value = 0.0
	lab._toggle_fibers(true)
	expect(var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))==baseline_bytes,"Zero strength exactly restores baseline mesh arrays")
	expect(not lab.backend.set_fiber_preview(true,4,1.0,{},false,0,0,0,0.5),"Reject clump outside individual mode")
	lab.anatomical_toggle.button_pressed = false
	expect(not lab.micro_controls.visible,"Hidden for bundled mode")
	lab.fiber_toggle.button_pressed = false
	if expect(Example.install(lab),"Install attached fixture"):
		Example.open_panel(lab)
		lab.group_panel.tied_panel.preview_button.pressed.emit()
		lab.group_panel.tied_panel.apply_button.pressed.emit()
		lab.group_panel.tied_panel.close_button.pressed.emit()
		var attached: Dictionary = lab.identity.groom.to_dictionary()
		lab.workspace_panel.show_page(Workspace.Page.RENDER)
		lab.anatomical_toggle.button_pressed = true
		lab.fiber_count_menu.select(0)
		lab.micro_strength.value = 100.0
		lab.fiber_toggle.button_pressed = true
		var stats: Dictionary = lab.backend.fiber_stats
		expect(lab.backend.fiber_node.visible and stats.get("surface_attached",0)>0,"Attached children retained")
		expect(stats.get("surface_pin_error_m",INF)<=0.000002 and lab.backend.accessory_preview.fit_status[0].valid,"Attachment residual bounded")
		expect(lab.identity.groom.to_dictionary()==attached,"Attached document unchanged")
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom micro clump studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
