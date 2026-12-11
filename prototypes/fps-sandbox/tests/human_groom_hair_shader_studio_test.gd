extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)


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
	lab.fiber_toggle.button_pressed = true
	await _check_material(lab)
	lab.volume_toggle.button_pressed = true
	await _check_material(lab)
	await _check_layout(lab)
	lab.fiber_toggle.button_pressed = false
	expect(not lab.hair_panel.visible and not lab.backend.fiber_node.visible,"Disabling fibres hides material controls")
	lab.queue_free()
	await process_frame
	print("Human groom hair shader studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _check_material(lab: Control) -> void:
	var panel: Control = lab.hair_panel
	var original: Dictionary = lab.identity.groom.to_dictionary()
	var mesh: Mesh = lab.backend.fiber_node.mesh
	var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
	expect(mesh!=null and lab.backend.fiber_node.visible,"Valid fibre geometry")
	expect(lab.backend.fiber_node.material_override==lab.backend.fiber_material,"Standard reference initially active")
	expect(not panel.controls.visible,"Advanced controls collapsed")
	panel.enabled.button_pressed = true
	expect(lab.backend.fiber_node.material_override==lab.backend.hair_material,"Specialized shader selected")
	expect(lab.backend.fiber_node.mesh==mesh and lab.backend.fiber_stats==stats,"Material toggle does not rebuild mesh")
	panel.advanced.button_pressed = true
	expect(panel.controls.visible,"Advanced material controls accessible")
	panel.fields["melanin"].value = 0.75
	expect(is_equal_approx(float(lab.backend.hair_material.get_shader_parameter("melanin")),0.75),"Melanin control reaches shader")
	var old: Variant = lab.backend.hair_material.get_shader_parameter("melanin")
	expect(not lab.backend.set_hair_settings({"melanin":0.2,"transmission":5.0}),"Invalid material settings rejected")
	expect(lab.backend.hair_material.get_shader_parameter("melanin")==old,"Invalid update atomic")
	lab.fiber_color_picker.color = Color("#654321")
	lab.fiber_color_picker.color_changed.emit(lab.fiber_color_picker.color)
	expect(lab.backend.fiber_material.albedo_color.is_equal_approx(Color("#654321")),"Reference color synchronized")
	expect(lab.backend.fiber_node.mesh==mesh and lab.backend.fiber_stats==stats,"Settings and color do not rebuild geometry")
	panel._reset()
	expect(is_equal_approx(float(lab.backend.hair_material.get_shader_parameter("melanin")),0.45),"Reset material settings")
	expect(lab.identity.groom.to_dictionary()==original,"Shader settings do not mutate saved groom")
	panel.advanced.button_pressed = false
	panel.enabled.button_pressed = false
	expect(lab.backend.fiber_node.material_override==lab.backend.fiber_material and lab.backend.fiber_node.mesh==mesh,"Return to reference keeps exact mesh")
	await process_frame


func _check_layout(lab: Control) -> void:
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.RENDER]
		expect(scroll.get_global_rect().encloses(lab.hair_panel.enabled.get_global_rect()),"Shader toggle visible at %s"%resolution)
		expect(scroll.get_global_rect().encloses(lab.hair_panel.advanced.get_global_rect()),"Settings access visible at %s"%resolution)
