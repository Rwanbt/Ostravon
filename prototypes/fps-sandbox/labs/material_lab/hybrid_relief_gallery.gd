extends Control
## Compare the same staged relief maps in two independent worlds.
const LAB := "res://labs/material_lab/material_lab.tscn"
const THEME := preload("res://ui/design_system/ostravon_theme.tres")
var stages: Array[MaterialLabStage] = []
var patches: Array[Node3D] = []
var hybrid: HybridReliefPatch
var material_select: OptionButton
var revision_select: OptionButton
var density: OptionButton
var detail: OptionButton
var distance: HSlider
var angle: HSlider
var status: Label
var captions: Array[Label] = []
var review_root := GeneratedPlasterPreview.SOURCE_ROOT


func _ready() -> void:
	theme = THEME
	var bg := ColorRect.new()
	bg.color = Color("111417")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+edge,16)
	add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	var toolbar := HBoxContainer.new()
	column.add_child(toolbar)
	material_select = _options(toolbar,["Pavés","Briques"])
	revision_select = _options(toolbar,[])
	density = _options(toolbar,["128 subdivisions","256 subdivisions","Adaptatif 256 (1,2 mm)"])
	density.select(0)
	detail = _options(toolbar,["Auto (seuils)","Géométrie","POM","Normales","Auto progressif"])
	var lights := _options(toolbar,MaterialLabStage.LIGHTS)
	lights.item_selected.connect(func(i: int):
		for stage: MaterialLabStage in stages:
			stage.set_light(i))
	var budget_button := Button.new()
	budget_button.text = "Budget multi-tuiles"
	budget_button.pressed.connect(func(): get_tree().change_scene_to_file("res://labs/material_lab/relief_budget_gallery.tscn"))
	toolbar.add_child(budget_button)
	var back := Button.new()
	back.text = "Retour au lab"
	back.pressed.connect(func(): get_tree().change_scene_to_file(LAB))
	toolbar.add_child(back)
	var controls := HBoxContainer.new()
	column.add_child(controls)
	distance = _slider(controls,"Distance (m)",0.6,14.0,0.1,1.2)
	angle = _slider(controls,"Élévation (°)",15.0,80.0,1.0,25.0)
	var views := HBoxContainer.new()
	views.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(views)
	for i in 2:
		_add_view(views)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status)
	material_select.item_selected.connect(func(_i: int): _refresh_revisions())
	revision_select.item_selected.connect(func(_i: int): _rebuild())
	density.item_selected.connect(func(_i: int): _rebuild())
	detail.item_selected.connect(func(_i: int): _position_cameras())
	distance.value_changed.connect(func(_v: float): _position_cameras())
	angle.value_changed.connect(func(_v: float): _position_cameras())
	_refresh_revisions()


func _options(parent: Control, items: Array) -> OptionButton:
	var option := OptionButton.new()
	for item: String in items:
		option.add_item(item)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(option)
	return option


func _slider(parent: Control, name_text: String, lo: float, hi: float, step: float, value: float) -> HSlider:
	var label := Label.new()
	label.text = name_text
	parent.add_child(label)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 100
	parent.add_child(slider)
	return slider


func _add_view(parent: Control) -> void:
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
	container.custom_minimum_size = Vector2(100,100)
	column.add_child(container)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	container.add_child(viewport)
	var stage := MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_sample_visible(false)
	stage.set_ground_visible(false)
	stage.set_quality(2)
	stages.append(stage)


func _material_id() -> StringName:
	return &"cobble_stone" if material_select.selected == 0 else &"brick_red"


func _refresh_revisions() -> void:
	revision_select.clear()
	for name: String in GeneratedPlasterPreview.available(review_root.path_join(str(_material_id()))):
		if name.begins_with("relief_"):
			revision_select.add_item(name)
	_rebuild()


func _rebuild() -> void:
	hybrid = null
	for patch: Node3D in patches:
		patch.get_parent().remove_child(patch)
		patch.queue_free()
	patches.clear()
	if revision_select.item_count == 0:
		status.text = "Aucun candidat de relief local. Générer, valider et stager une étude avec build_structured_relief.py."
		return
	var id := _material_id()
	var review := GeneratedPlasterPreview.new()
	if review.load_candidate(revision_select.get_item_text(revision_select.selected),
			review_root.path_join(str(id)),id) != OK:
		status.text = review.last_error
		return
	var count: int = [128,256,0][density.selected]
	hybrid = HybridReliefPatch.build(review,count)
	if hybrid == null:
		status.text = "Construction du relief impossible."
		return
	var reference := MeshInstance3D.new()
	var flat := PlaneMesh.new()
	flat.size = Vector2(1.6,1.6)
	reference.mesh = flat
	reference.material_override = hybrid.parallax_material
	patches = [reference,hybrid]
	for i in 2:
		stages[i].add_child(patches[i])
		if id == &"brick_red":
			patches[i].rotation_degrees.x = 90.0
			patches[i].position.y = 0.8
	captions[0].text = "A / POM — MÊMES CARTES"
	_position_cameras()


func _position_cameras() -> void:
	if hybrid == null:
		return
	var target := Vector3.ZERO if _material_id() == &"cobble_stone" else Vector3(0,0.8,0)
	var a := deg_to_rad(angle.value)
	var offset := Vector3(0,sin(a),cos(a)) if _material_id() == &"cobble_stone" else Vector3(cos(a),0,sin(a))
	for stage: MaterialLabStage in stages:
		stage._camera.fov = 48.0
		stage._camera.position = target+offset*distance.value
		stage._camera.look_at(target)
	if detail.selected == 4:
		hybrid.update_progressive(stages[1]._camera.global_position)
	elif detail.selected == 0:
		hybrid.update_distance(distance.value)
	else:
		match detail.selected:
			1: hybrid.set_detail(HybridReliefPatch.Detail.GEOMETRY)
			2: hybrid.set_detail(HybridReliefPatch.Detail.PARALLAX)
			3: hybrid.set_detail(HybridReliefPatch.Detail.NORMAL)
	var names := ["GÉOMÉTRIE","POM","NORMALES"]
	captions[1].text = "B / "+names[hybrid.current_detail]+(" PROGRESSIF" if hybrid.progressive_active else "")
	status.text = "%.1f m • %.0f° • A : 2 triangles • B : %d triangles • Tuile 1,6 m • Relief expérimental • %s." % [
		distance.value,angle.value,hybrid.triangle_count(),"morph spatial + POM résiduel" if hybrid.progressive_active else "transitions instantanées"]
