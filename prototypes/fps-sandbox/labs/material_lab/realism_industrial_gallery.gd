extends Node3D
## Static local review UI; comparison retains camera and light.
const Scene=preload("res://labs/material_lab/material_realism_scene.gd")
const Passage=preload("res://labs/material_lab/realism_industrial_passage.gd")
var stages:Array[Node3D]=[]
var camera:Camera3D
var status:Label
var mode_buttons:Array[Button]=[]
var view_buttons:Array[Button]=[]

func _ready()->void:
	var layer:=CanvasLayer.new()
	add_child(layer)
	var panel:=PanelContainer.new()
	layer.add_child(panel)
	panel.position=Vector2(12,12)
	var col:=VBoxContainer.new()
	panel.add_child(col)
	status=Label.new()
	status.text="OSTRAVON / Sas industriel — revue locale"
	col.add_child(status)
	var modes:=HBoxContainer.new()
	col.add_child(modes)
	var group:=ButtonGroup.new()
	for i in 2:
		var b:=Button.new()
		b.text=["Sec","Humidité localisée"][i]
		b.toggle_mode=true
		b.button_group=group
		b.pressed.connect(set_mode.bind(i))
		modes.add_child(b)
		mode_buttons.append(b)
	var views:=HBoxContainer.new()
	col.add_child(views)
	var view_group:=ButtonGroup.new()
	for i in 4:
		var b:=Button.new()
		b.text=["Ensemble","Sas","Drainage","Ruissellement"][i]
		b.toggle_mode=true
		b.button_group=view_group
		b.pressed.connect(set_view.bind(i))
		views.add_child(b)
		view_buttons.append(b)
	if not OS.has_feature("editor"):
		status.text="Revue locale uniquement"
		return
	var lib:=Scene.load_library()
	if not lib.has_all(Scene.RgbReview.IDS):
		status.text="Bibliothèque de revue locale absente"
		return
	Passage.lighting(self)
	camera=Camera3D.new()
	camera.near=0.05
	camera.far=45.0
	add_child(camera)
	camera.current=true
	for i in 2:
		var stage:=Passage.build(lib,i==1)
		if stage==null:
			status.text="Construction de scène impossible"
			return
		# Hidden Node3D hides its lights as well; only active stage visible.
		add_child(stage)
		stages.append(stage)
		stage.hide()
	set_mode(1)
	set_view(0)

func set_mode(index:int)->void:
	if stages.size()!=2 or index not in [0,1]:
		return
	for i in 2:
		stages[i].visible=i==index
	mode_buttons[index].set_pressed_no_signal(true)

func set_view(index:int)->void:
	if camera==null or index<0 or index>=4:
		return
	Passage.set_view(camera,index)
	view_buttons[index].set_pressed_no_signal(true)
