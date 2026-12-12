extends Node3D
## Interactive local reference: compare the same architecture and camera.
const Scene = preload("res://labs/material_lab/material_realism_scene.gd")
const MODES := ["PBR plat","Relief géométrique","Relief + matière"]
const VIEWS := ["Ensemble","Maçonnerie","Pavés","Béton et métal","Vue rasante"]
var _lib: Dictionary
var _instances: Array[Node3D] = []
var _camera: Camera3D
var _mode := 2
var _view := 0
var _status: Label
var _mode_buttons: Array[Button] = []
var _view_buttons: Array[Button] = []

func _ready() -> void:
	_lib=Scene.load_library()
	_build_ui()
	if _lib.is_empty() or not OS.has_feature("editor"):
		_status.text="Bibliothèque de revue locale absente. Ouvrir le projet isolé importé."
		return
	Scene.lighting(self)
	_camera=Camera3D.new()
	_camera.near=0.05
	_camera.far=40
	add_child(_camera)
	_camera.current=true
	for i in 3:
		var instance:=Scene.build(_lib,i)
		if instance==null:
			_status.text="Construction de scène impossible."
			return
		_instances.append(instance)
		add_child(instance)
		instance.hide()
	_set_mode(_mode)
	_set_view(_view)

func _build_ui() -> void:
	var layer:=CanvasLayer.new()
	add_child(layer)
	var panel:=PanelContainer.new()
	layer.add_child(panel)
	panel.position=Vector2(12,12)
	var col:=VBoxContainer.new()
	panel.add_child(col)
	_status=Label.new()
	_status.text="OSTRAVON / Référence de réalisme — revue locale"
	col.add_child(_status)
	var modes:=HBoxContainer.new()
	col.add_child(modes)
	var group:=ButtonGroup.new()
	for i in MODES.size():
		var b:=Button.new()
		b.text=MODES[i]
		b.toggle_mode=true
		b.button_group=group
		b.pressed.connect(_set_mode.bind(i))
		modes.add_child(b)
		_mode_buttons.append(b)
	var views:=HBoxContainer.new()
	col.add_child(views)
	var view_group:=ButtonGroup.new()
	for i in VIEWS.size():
		var b:=Button.new()
		b.text=VIEWS[i]
		b.toggle_mode=true
		b.button_group=view_group
		b.pressed.connect(_set_view.bind(i))
		views.add_child(b)
		_view_buttons.append(b)

func _set_mode(mode: int) -> void:
	if _instances.size()!=3:
		return
	_mode=mode
	for i in _instances.size():
		_instances[i].visible=i==mode
	_mode_buttons[mode].set_pressed_no_signal(true)

func _set_view(view: int) -> void:
	if _camera==null:
		return
	_view=view
	Scene.set_view(_camera,view)
	_view_buttons[view].set_pressed_no_signal(true)
