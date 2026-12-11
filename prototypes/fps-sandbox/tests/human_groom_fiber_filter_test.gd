extends SceneTree
const Filter = preload("res://labs/character_lab/groom_studio_preview/studio_fiber_filter.gd")
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	_run.call_deferred()
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
func _state(viewport: Viewport) -> Dictionary:
	return {"scale":viewport.scaling_3d_scale,"mode":viewport.scaling_3d_mode,"msaa":viewport.msaa_3d,"taa":viewport.use_taa,"aa":viewport.screen_space_aa}
func _run() -> void:
	var viewport := SubViewport.new()
	root.add_child(viewport)
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.scaling_3d_scale = 0.8
	var original: Dictionary = _state(viewport)
	var filter := Filter.new()
	expect(Filter.supported(0,"gl_compatibility") and not Filter.supported(3,"gl_compatibility"),"Compatibility keeps reference only")
	expect(not Filter.supported(3,"mobile") and Filter.supported(2,"forward_plus"),"Renderer gates")
	expect(filter.enable(viewport,0,"forward_plus"),"Reference")
	expect(viewport.msaa_3d==Viewport.MSAA_4X and viewport.scaling_3d_scale==1.0 and not viewport.use_taa,"Reference settings")
	expect(filter.enable(viewport,1,"forward_plus") and is_equal_approx(viewport.scaling_3d_scale,1.5),"Spatial 150")
	expect(filter.enable(viewport,2,"forward_plus") and is_equal_approx(viewport.scaling_3d_scale,2.0),"Spatial 200")
	expect(filter.enable(viewport,3,"forward_plus") and viewport.use_taa and viewport.scaling_3d_scale==1.0,"Temporal")
	var current: Dictionary = _state(viewport)
	expect(not filter.enable(viewport,999,"forward_plus") and _state(viewport)==current,"Invalid mode atomic")
	filter.restore()
	expect(_state(viewport)==original,"Exact viewport restoration")
	filter.restore()
	expect(_state(viewport)==original,"Idempotent restoration")
	viewport.free()
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	var before: Dictionary = lab.identity.groom.to_dictionary()
	var previous: Dictionary = _state(lab.preview.viewport)
	lab.fiber_count_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	var mesh: Mesh = lab.backend.fiber_node.mesh
	expect(mesh!=null and lab.fiber_filter_menu.is_visible_in_tree(),"Preview filter available")
	var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
	lab.fiber_filter_menu.item_selected.emit(0)
	expect(mesh==lab.backend.fiber_node.mesh and stats==lab.backend.fiber_stats and lab.identity.groom.to_dictionary()==before,"Filter-only action never rebuilds geometry")
	lab.fiber_toggle.button_pressed = false
	expect(_state(lab.preview.viewport)==previous and not lab.fiber_filter_menu.visible,"Disable restores and hides controls")
	# Actual Studio path, including the absence of an external mesh reference.
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.fiber_count_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	var cold: Dictionary = lab.backend.fiber_stats.duplicate(true)
	expect(cold.get("surface_samples",0)==3072 and not cold.get("surface_cache_hit",true),"Cold anatomical mesh")
	var mesh_id: int = lab.backend.fiber_node.mesh.get_instance_id()
	lab.fiber_toggle.button_pressed = false
	expect(lab.backend.fiber_node.mesh==null,"Hidden mesh removed from node")
	lab.fiber_toggle.button_pressed = true
	var warm: Dictionary = lab.backend.fiber_stats.duplicate(true)
	expect(warm.get("surface_cache_hit",false) and lab.backend.fiber_node.mesh.get_instance_id()==mesh_id,"Same mesh reused after off/on")
	expect(warm.fibers==cold.fibers and warm.vertices==cold.vertices and warm.triangles==cold.triangles,"Warm geometry identical")
	expect("Cache : maillage réutilisé" in lab.fiber_info.text,"Cache visible to editor")
	lab.fiber_filter_menu.item_selected.emit(0)
	expect(lab.backend.fiber_stats==warm and lab.backend.fiber_node.mesh.get_instance_id()==mesh_id,"Filter-only changes keep cache and mesh")
	print("STUDIO CACHE cold_ms=",cold.build_ms," warm_ms=",warm.build_ms," pipeline_cold_ms=",cold.surface_build_ms," pipeline_warm_ms=",warm.surface_build_ms)
	lab.anatomical_toggle.button_pressed = false
	expect(lab.backend._scalp_preview._last_mesh==null,"Switching to bundled preview releases cached anatomical mesh")
	lab.anatomical_toggle.button_pressed = true
	expect(not lab.backend.fiber_stats.get("surface_cache_hit",true),"Return to anatomical mode rebuilds")
	expect(lab.identity.groom.to_dictionary()==before,"Cache and filters never change document")
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom fiber filter: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
