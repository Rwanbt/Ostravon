extends SceneTree
const MAIN=preload("res://ui/menus/main_menu.tscn")
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
const Store=preload("res://labs/shader_light_weather_lab/profile_store.gd")
var checks:=0
var failures:=0
var output:String
func _initialize()->void:
	_run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func frames(count:int)->void:
	for i in count: await RenderingServer.frame_post_draw
func capture(name:String)->void:
	await frames(3)
	check(root.get_texture().get_image().save_png(output.path_join(name+".png"))==OK,"Capture "+name)
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].begins_with("res://.godot/shader-weather-lab-") or DisplayServer.get_name()=="headless":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.size=Vector2i(1280,720)
	Engine.max_fps=60
	var menu:=MAIN.instantiate()
	root.add_child(menu)
	current_scene=menu
	await frames(5)
	var entry:Button
	for node in menu.find_children("*","Button",true,false):
		if node.text=="Shader, Light & Météo": entry=node
	check(entry!=null,"Menu entry")
	if entry==null:
		quit(1)
		return
	await capture("menu")
	entry.pressed.emit()
	await process_frame
	await process_frame
	var scene=current_scene
	if scene==null or not scene.get("landscape_ready") or scene.get("lab_controller")==null or scene.lab_controller.settings.is_empty():
		push_error("Lab not ready from menu")
		quit(1)
		return
	var panel=scene.lab_panel
	var controller=scene.lab_controller
	panel._store=Store.new(output.path_join("profiles"))
	panel._refresh_profiles()
	await frames(12)
	check(scene.editing and not scene.controls.is_captured(),"Editing releases FPS input")
	check(panel._widgets.size()==Profile.defaults().size(),"Every profile field has a control")
	panel._process(0.5)
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		check(panel._metrics.text.contains("LOD végétal") and controller.vegetation_lod.state().eligible_batches>0,"Live vegetation LOD diagnostics")
	await capture("light")
	for tier in [0,2,1]:
		var button:Button
		for node in panel._tabs.find_children("*","Button",true,false):
			if node.text==["Économique","Équilibré","Cinématique"][tier]: button=node
		check(button!=null,"Budget button")
		if button!=null: button.pressed.emit()
		await frames(6)
		check(controller.settings.cloud_steps==[8,16,24][tier] and controller.settings.splash_quality==[16,24,32][tier],"Budget applies via UI")
	panel._reset()
	await frames(10)
	panel._remember_reference()
	panel._widgets.sun_energy.value=1.3
	_select(panel._widgets.cloud_shape,4)
	panel._widgets.cloud_animation.button_pressed=false
	panel._widgets.cloud_time.value=930.0
	_select(panel._widgets.receiver,2)
	panel._widgets.wetness.value=0.55
	panel._widgets.vegetation.button_pressed=true
	panel._widgets.vegetation_senescence.value=0.72
	_select(panel._widgets.indirect,6)
	panel._flush()
	await frames(20)
	check(is_equal_approx(scene.sun.light_energy,1.3),"Manual light")
	check(scene.cinematic.clouds.shape_mode==4 and scene.extended_cloud_receivers,"Volume and PBR")
	check(scene.cinematic.clouds.projection.state().ready and scene.cinematic.clouds.projection.state().atmospheric,"Matching atmospheric projection ready")
	check(scene.local_bounce.active(),"Local bounce")
	_select(panel._widgets.indirect,8)
	panel._flush()
	await frames(12)
	check(scene.indirect_mode==8 and scene.passage_fixtures.active(),"Spatial lighting through UI")
	var terrain:ShaderMaterial=scene.terrain.get_node("Landscape").material_override
	check(is_equal_approx(float(terrain.get_shader_parameter("wetness")),0.55),"Wetness")
	check(panel._widgets.cloud_shape.get_selected_id()==4 and panel._widgets.receiver.get_selected_id()==2 and not panel._widgets.cloud_animation.button_pressed,"Visible widgets agree with applied profile")
	panel._tabs.current_tab=1
	await capture("weather")
	panel._tabs.current_tab=2
	await capture("shader")
	panel._tabs.current_tab=3
	await capture("render")
	panel._tabs.current_tab=4
	panel._name.text="Test couvert"
	panel._save_named()
	check(panel._store.names()==["Test couvert"],"Save through UI")
	panel._toggle_reference()
	await frames(10)
	check(is_equal_approx(scene.sun.light_energy,1.85) and not scene.extended_cloud_receivers and not scene.passage_fixtures.active(),"A reference")
	panel._toggle_reference()
	await frames(10)
	check(is_equal_approx(scene.sun.light_energy,1.3) and scene.extended_cloud_receivers and scene.passage_fixtures.active(),"B variant")
	panel._reset()
	check(not scene.extended_cloud_receivers and scene.indirect_mode==0,"Reset")
	panel._load_selected()
	await frames(12)
	check(is_equal_approx(scene.sun.light_energy,1.3) and scene.extended_cloud_receivers and scene.passage_fixtures.active(),"Load through UI")
	check(is_equal_approx(scene.cinematic.clouds.state().time,930.0),"Saved phase")
	check(scene.cinematic.clouds.shape_mode==4 and panel._widgets.cloud_shape.get_selected_id()==4,"Saved atmospheric mode")
	check(is_equal_approx(controller.settings.vegetation_senescence,0.72) and is_equal_approx(panel._widgets.vegetation_senescence.value,0.72),"Saved leaf senescence")
	await capture("profiles")
	await panel._capture()
	var dir:=DirAccess.open(panel._store.directory.path_join("captures"))
	check(dir!=null and dir.get_files().size()==1,"PNG capture action")
	scene.jump_to_view(2)
	await frames(10)
	scene.set_editing(false)
	check(not scene.editing and scene.controls.is_captured() and not panel._panel.visible,"FPS mode")
	await capture("fps")
	scene.set_editing(true)
	check(scene.editing and not scene.controls.is_captured(),"Back to editing")
	scene.return_to_menu()
	await process_frame
	await process_frame
	check(current_scene!=null and current_scene.name=="MainMenu","Return to menu")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"profile_fields":Profile.defaults().size()},"\t"))
		report.close()
	print("SHADER WEATHER LAB ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)

func _select(widget:OptionButton,id:int)->void:
	var index:=widget.get_item_index(id)
	widget.select(index)
	widget.item_selected.emit(index)
