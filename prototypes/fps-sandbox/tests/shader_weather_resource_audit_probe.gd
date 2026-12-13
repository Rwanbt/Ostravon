extends "res://tests/cinematic_puddle_playable_probe.gd"
const Inventory=preload("res://tests/shader_weather_asset_inventory.gd")
const NvidiaMemory=preload("res://tests/shader_weather_nvidia_memory.gd")
const Metrics=preload("res://labs/shader_light_weather_lab/memory_metrics.gd")
const Budget=preload("res://labs/shader_light_weather_lab/render_budget.gd")
var rows:Array[Dictionary]=[]

func _audit(label:String,scene:Node3D=null)->void:
	root.grab_focus()
	await frames(45)
	var data:Dictionary={"label":label,"engine":Metrics.engine(),"rss":Metrics.linux_rss(),"driver":NvidiaMemory.sample()}
	if is_instance_valid(scene):
		data["assets"]={"terrain":Inventory.inspect(scene.terrain),"stage":Inventory.inspect(scene.stage),"vegetation_rocks":Inventory.inspect(scene.details),"scene_total":Inventory.inspect(scene)}
	rows.append(data)
	print("RESOURCE AUDIT ",label," engine=",data.engine.video_bytes," RSS=",data.rss.get("VmRSS",0)," driver=",data.driver)

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/weather-resource-audit-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	Engine.max_fps=60
	await _audit("empty")
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	if not scene.landscape_ready or scene.lab_controller.settings.is_empty():
		quit(1)
		return
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.jump_to_view(0)
	await _audit("defaults",scene)
	var c=scene.lab_controller
	var data:=Profile.defaults(1)
	data.cloud_animation=false
	data.rain_visible=true
	data.rain_rate=0.8
	data.snow_visible=true
	data.snowfall=0.5
	data.splash_visible=true
	data.wetness=1.0
	data.surface_wetness=1.0
	data.puddles=true
	data.ripples=true
	data.runoff=true
	data.vegetation=true
	data.cold_enabled=true
	data.snow_cover=0.3
	data.snow_relief=true
	check(c.apply(Budget.preset(data,2,RenderingServer.get_current_rendering_method()),true),"High stress")
	await _audit("cinematic",scene)
	check(rows[-1].assets.scene_total.unique_textures>=rows[-1].assets.terrain.unique_textures and rows[-1].assets.terrain.unique_array_mesh_vertices>0,"Inventory includes terrain")
	var off:=Profile.defaults()
	off.clouds=false
	off.local_fog=false
	check(c.apply(off,true),"Disable effects")
	await _audit("off",scene)
	c=null
	current_scene=null
	scene.queue_free()
	scene=null
	await process_frame
	await _audit("unloaded")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"checkpoints":rows},"\t"))
		report.close()
	print("RESOURCE AUDIT ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
