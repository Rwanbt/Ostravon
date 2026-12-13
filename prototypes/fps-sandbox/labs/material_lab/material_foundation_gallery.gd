extends Control
## Reference environments remain independent from actual game maps and physics.

const LAB := "res://labs/material_lab/material_lab.tscn"
const THEME := preload("res://ui/design_system/ostravon_theme.tres")
const DETAILS := preload("res://systems/materials/architecture/architectural_details.gd")
var stages: Array[MaterialLabStage] = []
var samples: Array[Node3D] = []
var viewports: Array[SubViewport] = []
var captions: Array[Label] = []
var environment_select: OptionButton
var status: Label
var angle: HSlider
var mode := 0


func _ready() -> void:
	theme = THEME
	var bg := ColorRect.new()
	bg.color = Color("111417")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 18)
	add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	_build_toolbar(column)
	var pair := HBoxContainer.new()
	pair.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(pair)
	for i in 2:
		_add_view(pair)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status)
	_select_environment(0)


func _build_toolbar(parent: VBoxContainer) -> void:
	var toolbar := HBoxContainer.new()
	parent.add_child(toolbar)
	environment_select = _options(toolbar, ["Façade modulaire", "Terrain procédural", "Terrain PBR"])
	environment_select.item_selected.connect(_select_environment)
	var lights := _options(toolbar, MaterialLabStage.LIGHTS)
	lights.item_selected.connect(func(index: int):
		for stage: MaterialLabStage in stages:
			stage.set_light(index))
	var quality := _options(toolbar, MaterialLabStage.QUALITY)
	quality.select(2)
	quality.item_selected.connect(func(index: int):
		for stage: MaterialLabStage in stages:
			stage.set_quality(index))
	angle = HSlider.new()
	angle.custom_minimum_size.x = 100
	angle.min_value = -35.0
	angle.max_value = 35.0
	angle.step = 1.0
	angle.tooltip_text = "Angle de caméra"
	angle.value_changed.connect(func(_value: float): _position_cameras())
	toolbar.add_child(angle)
	var back := Button.new()
	back.text = "Retour au lab"
	back.pressed.connect(func(): get_tree().change_scene_to_file(LAB))
	toolbar.add_child(back)


func _options(parent: Control, items: Array) -> OptionButton:
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item: String in items:
		option.add_item(item)
	parent.add_child(option)
	return option


func _add_view(parent: HBoxContainer) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	var caption := Label.new()
	column.add_child(caption)
	captions.append(caption)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.custom_minimum_size = Vector2(100, 100)
	column.add_child(container)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	var stage := MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_sample_visible(false)
	stage.set_quality(2)
	stages.append(stage)
	viewports.append(viewport)
	if DisplayServer.get_name() != "headless":
		RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)


func _select_environment(index: int) -> void:
	mode = index
	for sample: Node3D in samples:
		sample.get_parent().remove_child(sample)
		sample.queue_free()
	samples.clear()
	for i in 2:
		var stage := stages[i]
		stage.set_ground_visible(index == 0)
		var sample: Node3D
		if index == 0:
			sample = MaterialArchitectureReference.build(float(i))
			if i == 1 and sample != null:
				DETAILS.decorate(sample)
				var surface := sample.get_node("Module0") as MeshInstance3D
				var material := surface.material_override as ShaderMaterial
				material.set_shader_parameter("context_amounts", Vector4(0.65, 0.45, 0.30, 0.0))
		elif index == 1:
			sample = MaterialTerrainReference.build(float(i) * 0.65, 0.14)
		else:
			sample = MaterialTerrainReference.build_textured(float(i) * 0.65, 0.14)
		if sample == null:
			status.text = "Impossible de construire la scène de référence."
			return
		stage.add_child(sample)
		samples.append(sample)
	captions[0].text = "A / FAÇADE BRUTE" if index == 0 else "A / TERRAIN SEC"
	captions[1].text = "B / USURE + TRIMS + DECALS" if index == 0 else "B / TERRAIN HUMIDE"
	status.text = "8 m × 3 m • Deux modules, UV continus, ouvertures réelles. Candidats visuels." if index == 0 \
		else "16 m × 16 m • Quatre chunks, couches selon pente / altitude / peinture. " + ("PBR original." if index == 2 else "Référence procédurale.")
	_position_cameras()


func _position_cameras() -> void:
	var radians := deg_to_rad(angle.value)
	for stage: MaterialLabStage in stages:
		var target := Vector3(0, 1.5, 0) if mode == 0 else Vector3.ZERO
		var offset := Vector3(sin(radians) * 14.0, 1.0, cos(radians) * 14.0) if mode == 0 \
			else Vector3(sin(radians) * 27.0, 22.0, cos(radians) * 27.0)
		stage._camera.fov = 48.0
		stage._camera.position = target + offset
		stage._camera.look_at(target)
