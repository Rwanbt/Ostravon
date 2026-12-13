extends "res://labs/material_lab/cinematic_landscape_playable.gd"
## Dedicated editor review scene; the previous FPS laboratory stays unchanged.
const LabPanelScript=preload("res://labs/shader_light_weather_lab/lab_panel.gd")
const Controller=preload("res://labs/shader_light_weather_lab/lab_controller.gd")
const MAIN_MENU="res://ui/menus/main_menu.tscn"
var lab_controller:=Controller.new()
var lab_panel:CanvasLayer
var editing:=true
var _last_adaptive_draw_usec:=0

func _ready()->void:
	super._ready()
	for child in get_children():
		if child is PauseMenu: child.free()
	lab_panel=LabPanelScript.new()
	lab_panel.setup(self,lab_controller)
	add_child(lab_panel)
	if not landscape_ready or not lab_controller.start(self):
		if is_instance_valid(controls):
			controls.set_suspended(true)
			controls.set_capture(false)
		lab_panel.show_unavailable("Bibliothèque graphique locale absente ou non validée. Utiliser le projet de développement avec ses ressources importées.")
		return
	_notice.hide()
	hud.hide()
	lab_panel.refresh_from_controller()
	set_editing(true)
	RenderingServer.frame_post_draw.connect(_observe_adaptive_frame)

func set_editing(enabled:bool)->void:
	if not landscape_ready: return
	editing=enabled
	controls.set_suspended(enabled)
	controls.set_capture(not enabled)
	lab_panel.set_editing(enabled)

func _input(event:InputEvent)->void:
	if not landscape_ready or not is_instance_valid(lab_panel): return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F2:
		set_editing(not editing)
		get_viewport().set_input_as_handled()
	elif not editing and (event.is_action_pressed("pause") or event.is_action_pressed("release_mouse")):
		set_editing(true)
		get_viewport().set_input_as_handled()

func _unhandled_key_input(_event:InputEvent)->void:
	# The panel is the single source of truth for lab settings. Old shortcuts
	# remain available in the original landscape review, not in this wrapper.
	pass

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and landscape_ready and is_instance_valid(lab_panel): set_editing(true)

func _process(delta:float)->void:
	super._process(delta)
	lab_controller.tick(delta)

func _observe_adaptive_frame()->void:
	var now:=Time.get_ticks_usec()
	var delta:=float(now-_last_adaptive_draw_usec)/1000000.0 if _last_adaptive_draw_usec>0 else 0.0
	_last_adaptive_draw_usec=now
	if not lab_controller.adaptive.enabled: return
	# While editing, capturing or unfocused, do not collect evidence.
	var valid:bool=not editing and get_window().has_focus() and not lab_panel._capture_busy
	lab_controller.observe_adaptive(delta,RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()),valid)

func _exit_tree()->void:
	if RenderingServer.frame_post_draw.is_connected(_observe_adaptive_frame): RenderingServer.frame_post_draw.disconnect(_observe_adaptive_frame)
	cloud_receivers.restore()
	lab_controller.restore()
	super._exit_tree()

func jump_to_view(index:int)->void:
	if not landscape_ready or index not in [0,1,2]: return
	var p:Vector2=[OUTDOOR_SPAWN,Vector2(0,5.5),Vector2(0,0.65)][index]
	var height:float=Terrain.height_at(p.x,p.y) if index==0 else (0.0 if index==1 else 0.145)
	var yaw:float=[0.12,0.0,-0.75][index]
	player.set_spawn_transform(Transform3D(Basis(Vector3.UP,yaw),Vector3(p.x,height+0.07,p.y)))
	player.set_network_intent(Vector2.ZERO,yaw,-0.1 if index==0 else 0.02,false,false,false)

func return_to_menu()->void:
	if get_tree().change_scene_to_file(MAIN_MENU)!=OK: push_error("Unable to return to main menu")
