extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/landscape-litter-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	root.grab_focus()
	Engine.max_fps=60
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	if not scene.landscape_ready or scene.lab_controller.settings.is_empty():
		quit(1)
		return
	var c=scene.lab_controller
	var field:Image=scene.details.get_meta("litter_field")
	var best:=Vector2.ZERO
	var best_score:=-1.0
	for y in range(225,280):
		for x in range(210,240):
			var px:=field.get_pixel(x,y)
			var p:=Vector2(x-255.5,y-255.5)
			var score:=px.r-px.g*0.8-0.007*p.distance_to(Vector2(-25,15))
			if score>best_score:
				best_score=score
				best=p
	check(best_score>0.5 and c._litter_texture!=null,"Actual spatial litter source field")
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows:Array[Dictionary]=[]
	for receiver in [0,2]:
		var data:=Profile.defaults(0)
		data.receiver=receiver
		data.cloud_animation=false
		data.cloud_shape=4
		data.cloud_time=17.0
		data.cloud_shadows=false
		data.local_fog=false
		data.depth=false
		data.vegetation=true
		data.vegetation_animation=false
		data.vegetation_wind_response=0.0
		data.vegetation_wet_response=0.0
		data.vegetation_senescence=0.7
		data.rain_simulation=false
		data.weather_wetness=false
		data.rain_visible=false
		data.snow_visible=false
		data.wetness=0.0
		data.surface_wetness=0.0
		data.cold_enabled=false
		data.puddles=false
		check(c.apply(data,true),"Fixed material review profile")
		var mat:ShaderMaterial=c._terrain.material_override
		check(mat.get_shader_parameter("litter_enabled") and mat.get_shader_parameter("litter_field")==c._litter_texture,"Shared field in active terrain receiver")
		for view in ["ground","pad"]:
			var p:=best if view=="ground" else Vector2(0,8)
			var h:=Terrain.surface_height_at(p.x,p.y)
			camera.global_position=Vector3(p.x,h+1.25,p.y+0.65)
			camera.look_at(Vector3(p.x,h,p.y),Vector3.UP)
			camera.fov=52.0
			camera.make_current()
			scene.cinematic.tick(20.0,camera.global_position)
			await frames(24)
			var label:="r%d_%s"%[receiver,view]
			var timings:Array[Dictionary]=[]
			for enabled in [false,true,false]:
				mat.set_shader_parameter("litter_enabled",enabled)
				await frames(18)
				await capture(label+"_%d"%timings.size())
				var values:Array[float]=[]
				for i in 45:
					await RenderingServer.frame_post_draw
					var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
					if is_finite(ms) and ms>0.0: values.append(ms)
				check(values.size()>=40,"GPU timings")
				if values.is_empty():
					quit(1)
					return
				values.sort()
				timings.append({"litter":enabled,"samples":values.size(),"p50_ms":values[ceili(values.size()*0.5)-1],"p95_ms":values[ceili(values.size()*0.95)-1]})
			var original:=Image.load_from_file(output.path_join(label+"_0.png"))
			var delta:=difference(original,Image.load_from_file(output.path_join(label+"_1.png")))
			var restored:=difference(original,Image.load_from_file(output.path_join(label+"_2.png")))
			check(delta>0.03 if view=="ground" else delta<0.005,"Litter visible on habitat, absent on pad")
			check(restored<0.005,"Exact visual restoration")
			rows.append({"receiver":receiver,"view":view,"changed_fraction":delta,"restored_fraction":restored,"timings":timings})
			print("LANDSCAPE LITTER ",rows[-1])
		var h:=Terrain.surface_height_at(best.x,best.y)
		camera.global_position=Vector3(best.x,h+1.25,best.y+0.65)
		camera.look_at(Vector3(best.x,h,best.y),Vector3.UP)
		scene.cinematic.tick(20.0,camera.global_position)
		data.wetness=1.0
		data.puddles=true
		check(c.apply(data,true),"Wet ground and puddles coexist")
		await frames(24)
		await capture("r%d_wet"%receiver)
		var wet:=Image.load_from_file(output.path_join("r%d_wet.png"%receiver))
		var dry:=Image.load_from_file(output.path_join("r%d_ground_1.png"%receiver))
		check(difference(dry,wet)>0.03,"Wet terrain appearance changes")
		mat=c._terrain.material_override
		mat.set_shader_parameter("litter_enabled",false)
		await frames(12)
		await capture("r%d_wet_off"%receiver)
		var wet_delta:=difference(wet,Image.load_from_file(output.path_join("r%d_wet_off.png"%receiver)))
		check(wet_delta>0.005,"Litter remains visible outside puddles")
		mat.set_shader_parameter("litter_enabled",true)
		data.cold_enabled=true
		data.cold_simulation=false
		data.snow_cover=1.0
		check(c.apply(data,true),"Snow cover over litter")
		await frames(24)
		await capture("r%d_snow"%receiver)
		var snow:=Image.load_from_file(output.path_join("r%d_snow.png"%receiver))
		check(difference(wet,snow)>0.03,"Snow changes the layered ground")
		mat=c._terrain.material_override
		mat.set_shader_parameter("litter_enabled",false)
		await frames(12)
		await capture("r%d_snow_off"%receiver)
		var snow_delta:=difference(snow,Image.load_from_file(output.path_join("r%d_snow_off.png"%receiver)))
		check(snow_delta<wet_delta,"Snow attenuates litter visibility")
		rows.append({"receiver":receiver,"weather":{"wet_litter_fraction":wet_delta,"snow_litter_fraction":snow_delta}})
		mat.set_shader_parameter("litter_enabled",true)
		data.vegetation=false
		check(c.apply(data,true),"Disable litter through profile")
		check(not c._terrain.material_override.get_shader_parameter("litter_enabled"),"Active receiver disabled")

	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"instances":scene.details.get_meta("grass_count"),"triangles":scene.details.get_meta("grass_triangles"),"rows":rows},"\t"))
	report.close()
	print("LANDSCAPE LITTER: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
