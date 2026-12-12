extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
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
	lab.fiber_toggle.button_pressed = true
	var mesh: Mesh = lab.backend.fiber_node.mesh
	var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
	var doc: Dictionary = lab.identity.groom.to_dictionary()
	if not expect(mesh!=null and stats.get("fibers",0)==3072,"Independent fibres"):
		quit(1)
		return
	var material: ShaderMaterial = lab.backend.advanced_hair_material
	expect(lab.backend._scalp_preview._optical_result.is_empty(),"No eager volume bake")
	lab.hair_panel.enabled.button_pressed = true
	lab.hair_panel.advanced.button_pressed = true
	lab.hair_panel.model_menu.select(1)
	lab.hair_panel.model_menu.item_selected.emit(1)
	lab.hair_panel.occlusion.value = 50
	if not expect(not lab.backend._optical_status.is_empty(),"Lazy bake succeeded"):
		quit(1)
		return
	var first: Dictionary = lab.backend._optical_status.duplicate()
	var texture: Texture3D = material.get_shader_parameter("density_volume")
	expect(texture!=null and material.get_shader_parameter("density_valid")==true,"Volume bound")
	expect(not first.get("optical_cache_hit",true),"Cold bake")
	expect(material.get_shader_parameter("occlusion_strength")==0.5,"Strength set")
	lab.hair_panel.occlusion.value = 100
	expect(lab.backend._optical_status.get("optical_cache_hit",false) and material.get_shader_parameter("density_volume")==texture,"Strength uses same cached texture")
	expect(mesh==lab.backend.fiber_node.mesh and stats==lab.backend.fiber_stats and doc==lab.identity.groom.to_dictionary(),"No geometry or document change")
	expect(not lab.backend.set_hair_occlusion(NAN) and material.get_shader_parameter("occlusion_strength")==1.0,"Invalid strength atomic")
	lab.hair_panel.occlusion.value = 0
	expect(material.get_shader_parameter("density_valid")==false and material.get_shader_parameter("density_volume")==null,"Zero disables and unbinds volume")
	lab.hair_panel.occlusion.value = 75
	expect(material.get_shader_parameter("density_volume")==texture and lab.backend._optical_status.get("optical_cache_hit",false),"Re-enable uses cached volume")
	lab.hair_panel.model_menu.select(0)
	lab.hair_panel.model_menu.item_selected.emit(0)
	expect(material.get_shader_parameter("density_valid")==false,"Historical model disables volume")
	lab.hair_panel.model_menu.select(1)
	lab.hair_panel.model_menu.item_selected.emit(1)
	expect(material.get_shader_parameter("density_volume")==texture,"Advanced model restores same volume")
	lab.fiber_toggle.button_pressed = false
	expect(material.get_shader_parameter("density_valid")==false and material.get_shader_parameter("density_volume")==null,"Hidden fibres release material binding")
	lab.fiber_toggle.button_pressed = true
	expect(material.get_shader_parameter("density_volume")==texture and lab.backend.fiber_node.mesh==mesh,"Off/on reuses mesh and volume")
	lab.hair_panel.hdr_tau.button_pressed = true
	var hdr: Dictionary = lab.backend._optical_status.duplicate()
	var hdr_texture: Texture3D = material.get_shader_parameter("density_volume")
	expect(hdr.get("hdr_tau",false) and hdr_texture!=null and hdr_texture!=texture,"UI HDR invalidates only optical encoding")
	expect(hdr.deposited_mass_m2==first.deposited_mass_m2 and hdr.clipped_voxels==0 and hdr.encoded_mass_relative_error<0.001,"Exact deposition and bounded encoding error")
	expect(material.get_shader_parameter("density_decode")==hdr.density_scale and material.get_shader_parameter("density_valid")==true,"Material decodes HDR")
	lab.hair_panel.occlusion.value = 60
	expect(material.get_shader_parameter("density_volume")==hdr_texture and lab.backend._optical_status.optical_cache_hit,"Strength reuses HDR texture")
	lab.hair_panel.hdr_tau.button_pressed = false
	expect(not lab.backend._optical_status.hdr_tau and lab.backend._optical_status.encoded_mass_m2==first.encoded_mass_m2 and material.get_shader_parameter("density_decode")==4.0,"Return to identical historical encoding")
	expect(mesh==lab.backend.fiber_node.mesh and doc==lab.identity.groom.to_dictionary(),"HDR comparison leaves geometry/document untouched")
	lab.micro_strength.value = 50
	lab._toggle_fibers(true)
	expect(lab.backend.fiber_node.mesh!=mesh and material.get_shader_parameter("density_volume")!=texture and not lab.backend._optical_status.get("optical_cache_hit",true),"Geometry edit invalidates and rebakes volume")
	expect(lab.backend._scalp_preview.optical_volume(mesh).is_empty(),"Reject stale mesh")
	lab.anatomical_toggle.button_pressed = false
	expect(material.get_shader_parameter("density_valid")==false and lab.backend._scalp_preview._optical_result.is_empty(),"Bundle mode releases volume cache")
	expect(doc==lab.identity.groom.to_dictionary(),"Persisted document unchanged")
	lab.queue_free()
	await process_frame
	print("Human groom optical studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
