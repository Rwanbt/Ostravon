extends Node3D
## Interactive local reference: compare the same architecture and camera.
const Scene = preload("res://labs/material_lab/material_realism_scene.gd")
const Daylight=preload("res://labs/material_lab/realism_daylight.gd")
const MODES := ["PBR plat","Relief géométrique","Relief + matière","Matière vieillie","Sources minérales","Terre cuite patinée"]
const LIGHTS := ["Référence","Jour naturel","Soleil rasant"]
const VIEWS := ["Ensemble","Maçonnerie","Pavés","Béton et métal","Vue rasante"]
var _lib: Dictionary
var _instances: Array[Node3D] = []
var _camera: Camera3D
var _mode := 4
var _available_modes:=4
var _light := 0
var _sun: DirectionalLight3D
var _light_buttons: Array[Button]=[]
var _view := 0
var _status: Label
var _mode_buttons: Array[Button] = []
var _view_buttons: Array[Button] = []

func _ready() -> void:
	_lib=Scene.load_library()
	_available_modes=6 if _lib.has_all(Scene.RgbReview.IDS) else 4
	_mode=_available_modes-1
	_build_ui()
	if _lib.is_empty() or not OS.has_feature("editor"):
		_status.text="Bibliothèque de revue locale absente. Ouvrir le projet isolé importé."
		return
	_sun=Scene.lighting(self)
	_camera=Camera3D.new()
	_camera.near=0.05
	_camera.far=40
	add_child(_camera)
	_camera.current=true
	for i in _available_modes:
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
	for i in _available_modes:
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
	var lights:=HBoxContainer.new()
	col.add_child(lights)
	var light_group:=ButtonGroup.new()
	for i in LIGHTS.size():
		var b:=Button.new()
		b.text=LIGHTS[i]
		b.toggle_mode=true
		b.button_group=light_group
		b.pressed.connect(_set_light.bind(i))
		lights.add_child(b)
		_light_buttons.append(b)

func _set_light(profile: int) -> void:
	if _sun==null:
		return
	if Daylight.apply(_sun,profile):
		_light=profile
		_light_buttons[profile].set_pressed_no_signal(true)


func _set_mode(mode: int) -> void:
	if _instances.size()!=_available_modes:
		return
	_mode=mode
	for i in _instances.size():
		_instances[i].visible=i==mode
	_mode_buttons[mode].set_pressed_no_signal(true)
	_set_light(_light)

func _set_view(view: int) -> void:
	if _camera==null:
		return
	_view=view
	Scene.set_view(_camera,view)
	_view_buttons[view].set_pressed_no_signal(true)
