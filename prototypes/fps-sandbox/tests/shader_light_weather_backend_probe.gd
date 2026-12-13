extends "res://tests/cinematic_puddle_playable_probe.gd"
const Budget=preload("res://labs/shader_light_weather_lab/render_budget.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or not args[0].begins_with("res://.godot/backend-") or DisplayServer.get_name()=="headless":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	var renderer:=RenderingServer.get_current_rendering_method()
	check(renderer==args[1],"Requested renderer is active")
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	root.grab_focus()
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
	entry.pressed.emit()
	await process_frame
	await process_frame
	var scene=current_scene
	if scene==null or not scene.get("landscape_ready") or scene.get("lab_controller")==null or scene.lab_controller.settings.is_empty():
		push_error("Lab not ready")
		quit(1)
		return
	var c=scene.lab_controller
	var data:Dictionary=c.snapshot()
	data.cloud_animation=false
	data.cloud_shape=2
	data.receiver=2
	data.depth=true
	data.indirect=7
	data.local_fog=true
	data.rain_visible=true
	data.rain_rate=0.8
	data.wetness=1.0
	data.surface_wetness=1.0
	data.puddles=true
	data.ripples=true
	data.runoff=true
	data.vegetation=true
	data.splash_visible=true
	data.snow_visible=true
	data.snowfall=0.5
	data.cold_enabled=true
	data.snow_cover=0.3
	data.snow_relief=true
	check(c.apply(data,true),"Apply common stress scene")
	var adapted:Array=c.capability_changes.duplicate()
	check(c.settings==Budget.adapt(data,renderer),"Effective profile matches policy")
	scene.lab_panel.hide()
	scene.jump_to_view(0)
	for i in 45: await physics_frame
	await frames(30)
	await capture("stress")
	if renderer=="mobile":
		check(scene.cinematic.clouds._material.shader.resource_path.ends_with("cinematic_cloud_sky_mobile.gdshader"),"Single-pass mobile sky")
		var im:=Image.load_from_file(output.path_join("stress.png"))
		var dark:=0
		var samples:=0
		for y in range(10,int(im.get_height()*0.13),4):
			for x in range(10,int(im.get_width()*0.65),4):
				var px:=im.get_pixel(x,y)
				dark+=int(maxf(px.r,maxf(px.g,px.b))<0.035)
				samples+=1
		check(float(dark)/maxi(samples,1)<0.02,"No black sky corruption")
	var timings:Array[Dictionary]=[]
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for tier in 3:
		var preset:=Budget.preset(data,tier,renderer)
		check(c.apply(preset,true),"Budget applied")
		await frames(45)
		var gpu:Array[float]=[]
		var wall:Array[float]=[]
		var last:=Time.get_ticks_usec()
		for i in 90:
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			wall.append(float(now-last)/1000.0)
			last=now
			var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if is_finite(ms) and ms>0.0: gpu.append(ms)
		gpu.sort()
		wall.sort()
		await capture("tier_%d"%tier)
		timings.append({"tier":tier,"gpu_samples":gpu.size(),"gpu_p50_ms":gpu[gpu.size()/2] if not gpu.is_empty() else null,"gpu_p95_ms":gpu[mini(gpu.size()-1,int(gpu.size()*0.95))] if not gpu.is_empty() else null,"wall_p50_ms":wall[45],"wall_p95_ms":wall[85],"rain_slots":c.rain.state().count,"snow_slots":c.snow.state().count,"splash_slots":c.splash.state().slots})
	check(c.apply(Profile.defaults(),true),"Reset")
	check(not c.rain.state().active and not c.snow.state().active and not c.splash.state().active,"Reset removes precipitation")
	await capture("reset")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"renderer":renderer,"resolution":str(root.get_texture().get_image().get_size()),"adapted":adapted,"timings":timings},"\t"))
		report.close()
	print("BACKEND ",renderer," ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
