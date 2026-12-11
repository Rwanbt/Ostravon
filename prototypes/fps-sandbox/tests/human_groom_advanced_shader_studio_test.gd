extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const Advanced = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _light_state(lab: Control) -> Array:
	var result: Array = []
	for child: Node in lab.preview.stage.get_children():
		if child is DirectionalLight3D:
			result.append([child.transform,child.light_energy,child.light_color,child.shadow_enabled])
		elif child is WorldEnvironment:
			result.append([child.environment.ambient_light_energy,child.environment.ambient_light_color])
	return result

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
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.fiber_count_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	var mesh: Mesh = lab.backend.fiber_node.mesh
	var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
	var document: Dictionary = lab.identity.groom.to_dictionary()
	if not expect_mesh(mesh,stats):
		quit(1)
		return
	var reference_light: Array = _light_state(lab)
	expect(lab.backend.fiber_node.material_override==lab.backend.fiber_material,"Standard default preserved")
	lab.hair_panel.enabled.button_pressed = true
	lab.hair_panel.advanced.button_pressed = true
	lab.hair_panel.model_menu.select(1)
	lab.hair_panel.model_menu.item_selected.emit(1)
	var material: ShaderMaterial = lab.backend.advanced_hair_material
	expect(lab.backend.fiber_node.material_override==material and material.shader==Advanced.SHADER,"Advanced model selected")
	expect(lab.hair_panel.model_fields.visible,"Advanced specific controls visible")
	lab.hair_panel.fields["melanin"].value = 0.7
	expect(is_equal_approx(float(material.get_shader_parameter("melanin")),0.7) and is_equal_approx(float(lab.backend.hair_material.get_shader_parameter("melanin")),0.7),"Common settings synchronized")
	lab.hair_panel.extra_fields["root_darkening"].value = 0.35
	expect(is_equal_approx(float(material.get_shader_parameter("root_darkening")),0.35),"Root control reaches advanced shader")
	expect(not lab.backend.set_advanced_hair_settings({"root_darkening":0.2,"ambient_fill":1.0}),"Invalid advanced update rejected")
	expect(is_equal_approx(float(material.get_shader_parameter("root_darkening")),0.35),"Invalid advanced update atomic")
	expect(not lab.backend.set_hair_settings({"melanin":0.2,"root_darkening":0.3}),"Mixed settings rejected")
	expect(is_equal_approx(float(material.get_shader_parameter("melanin")),0.7) and is_equal_approx(float(lab.backend.hair_material.get_shader_parameter("melanin")),0.7),"Common invalid update atomic")
	lab.backend.set_fiber_color(Color("#b98b49"))
	expect(material.get_shader_parameter("color")==Color("#b98b49") and lab.backend.hair_material.get_shader_parameter("color")==Color("#b98b49"),"Color synchronized")
	for mode: int in [1,2,3]:
		lab.lighting_preset.select(mode)
		lab.lighting_preset.item_selected.emit(mode)
		expect(_light_state(lab)!=reference_light,"Preset changes light")
		var state: Array = _light_state(lab)
		lab._change_hair_lighting()
		expect(_light_state(lab)==state,"Preset idempotent")
		lab.lighting_shadows.button_pressed = true
		var shadow_count: int = 0
		for child: Node in lab.preview.stage.get_children():
			if child is DirectionalLight3D and child.shadow_enabled:
				shadow_count += 1
		expect(shadow_count==1,"Exactly one shadow-casting lamp")
		lab.lighting_shadows.button_pressed = false
		lab.lighting_intensity.value = 150
		expect(_light_state(lab)!=state,"Intensity control")
		lab.lighting_intensity.value = 100
		expect(_light_state(lab)==state,"Intensity restored")
	lab.lighting_preset.select(0)
	lab.lighting_preset.item_selected.emit(0)
	expect(_light_state(lab)==reference_light,"Reference light exactly restored")
	expect(not lab.hair_lighting.apply(4) and _light_state(lab)==reference_light,"Invalid light preset atomic")
	expect(not lab.hair_lighting.apply(1,false,NAN) and _light_state(lab)==reference_light,"Invalid light intensity atomic")
	lab.hair_panel._reset()
	for key: String in lab.hair_panel.extra_fields:
		expect(is_equal_approx(float(material.get_shader_parameter(key)),Advanced.DEFAULTS[key]),"Reset "+key)
	lab.hair_panel.model_menu.select(0)
	lab.hair_panel.model_menu.item_selected.emit(0)
	expect(lab.backend.fiber_node.material_override==lab.backend.hair_material and not lab.hair_panel.model_fields.visible,"Return to original model")
	lab.hair_panel.enabled.button_pressed = false
	expect(lab.backend.fiber_node.material_override==lab.backend.fiber_material,"Return to standard material")
	expect(lab.backend.fiber_node.mesh==mesh and lab.backend.fiber_stats==stats,"Light and material never rebuild geometry")
	expect(lab.identity.groom.to_dictionary()==document,"Saved document untouched")
	lab.queue_free()
	await process_frame
	print("Human groom advanced shader studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func expect_mesh(mesh: Mesh, stats: Dictionary) -> bool:
	var valid: bool = mesh!=null and stats.get("fibers",0)==3072
	expect(valid,"Independent fibre preview")
	return valid
