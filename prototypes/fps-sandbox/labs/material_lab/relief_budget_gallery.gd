extends Control
const FIELD := preload("res://labs/material_lab/relief_budget_field.gd")
const THEME := preload("res://ui/design_system/ostravon_theme.tres")
var field: Node3D
var stage: MaterialLabStage
var status: Label
var material_select: OptionButton
var profile: OptionButton
var x_position: HSlider
var height: HSlider
var cap: HSlider
var review_root := GeneratedPlasterPreview.SOURCE_ROOT

func _ready() -> void:
	theme=THEME
	var bg:=ColorRect.new()
	bg.color=Color("111417")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin:=MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+edge,16)
	add_child(margin)
	var column:=VBoxContainer.new()
	margin.add_child(column)
	var toolbar:=HBoxContainer.new()
	column.add_child(toolbar)
	material_select=OptionButton.new()
	material_select.add_item("Pavés")
	material_select.add_item("Briques")
	toolbar.add_child(material_select)
	profile=OptionButton.new()
	profile.add_item("Adaptatif 256")
	profile.add_item("Uniforme 256")
	toolbar.add_child(profile)
	var trim:=Button.new()
	trim.text="Vider cache inactif"
	trim.pressed.connect(func(): field.cache.trim_idle())
	toolbar.add_child(trim)
	var back:=Button.new()
	back.text="Retour au relief"
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://labs/material_lab/hybrid_relief_gallery.tscn"))
	toolbar.add_child(back)
	x_position=_slider(column,"Position X", -6,6,0.1,0.4)
	height=_slider(column,"Hauteur caméra",0.6,15,0.1,1.2)
	cap=_slider(column,"Budget triangles",72,1000000,1,300000)
	var container:=SubViewportContainer.new()
	container.stretch=true
	container.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(container)
	var viewport:=SubViewport.new()
	viewport.own_world_3d=true
	container.add_child(viewport)
	stage=MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_sample_visible(false)
	stage.set_ground_visible(false)
	stage.set_quality(2)
	field=FIELD.new()
	stage.add_child(field)
	status=Label.new()
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status)
	material_select.item_selected.connect(func(_i: int): _rebuild())
	profile.item_selected.connect(func(_i: int): _rebuild())
	cap.value_changed.connect(func(v: float): field.set_budget(int(v)))
	_rebuild()

func _slider(parent: Control,caption: String,lo: float,hi: float,step: float,value: float) -> HSlider:
	var row:=HBoxContainer.new()
	parent.add_child(row)
	var label:=Label.new()
	label.text=caption
	row.add_child(label)
	var slider:=HSlider.new()
	slider.min_value=lo
	slider.max_value=hi
	slider.step=step
	slider.value=value
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	return slider

func _rebuild() -> void:
	field.clear_field()
	var id: StringName=&"cobble_stone" if material_select.selected==0 else &"brick_red"
	var path:=review_root.path_join(str(id))
	for name: String in GeneratedPlasterPreview.available(path):
		if not name.begins_with("relief_"):
			continue
		var review:=GeneratedPlasterPreview.new()
		if review.load_candidate(name,path,id)==OK and field.configure(review,6,0 if profile.selected==0 else 256,int(cap.value)):
			field.rotation_degrees.x=0.0 if id==&"cobble_stone" else 90.0
			return
	status.text="Aucun candidat de relief validé disponible."

func _process(delta: float) -> void:
	if field==null or field.patches.is_empty():
		return
	var camera:=field.to_global(Vector3(x_position.value,height.value,0.2))
	stage._camera.global_position=camera
	stage._camera.look_at(field.to_global(Vector3(x_position.value,0,-0.8)))
	field.update_camera(camera,delta)
	var stats: Dictionary=field.cache.stats()
	status.text="%d / %d triangles (toutes tuiles) • %d / 36 maillages actifs • rayon %.2f m • cache %d entrée(s), %.2f Mio estimés • %d construction(s) • %d éviction(s)" % [
		field.submitted_triangles,field.budget,field.active_count,field.far_radius,stats["entries"],float(stats["bytes_estimate"])/1048576.0,stats["builds"],stats["evictions"]]
