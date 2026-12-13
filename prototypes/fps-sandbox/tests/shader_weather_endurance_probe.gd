extends "res://tests/shader_weather_route_benchmark.gd"
## Repeat the same review path while exercising actual measured GPU feedback.
## Independent harness by default; optional focused run uses the production callback.
const Metrics=preload("res://labs/shader_light_weather_lab/memory_metrics.gd")
const MIN_FRAMES:=1200
const MAX_FRAMES:=21600
var checkpoints:Array[Dictionary]=[]
var transitions:Array[Dictionary]=[]
var actual_resolution:=Vector2i.ZERO
var metadata:Dictionary={}

func _climate_state(c:RefCounted)->Dictionary:
	return {"snow":c.cold.cover,"melt":c.melt.water,"soil":c.climate.soil,"surface":c.climate.surfaces,"rain_fall":c.rain._fall,"snow_fall":c.snow._fall,"rain_travel":c.rain._travel,"snow_travel":c.snow._travel,"splash_phase":c.splash.state().phase,"ripples":c.ripples.phase,"runoff":c.climate.runoff_phase,"vegetation":c.vegetation.phase,"cold_elapsed":c._cold_elapsed,"climate_elapsed":c._climate_elapsed}

func _memory(label:String,c:RefCounted)->Dictionary:
	return {"label":label,"engine":Metrics.engine(),"rss":Metrics.linux_rss(),"rain_capacity":c.rain.state().capacity,"snow_capacity":c.snow.state().capacity,"splash_capacity":c.splash.state().capacity,"effective":c.adaptive_values.duplicate()}

func _write_endurance(filename:String,complete:bool)->bool:
	var path:=output.path_join(filename)
	var f:=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if f==null: return false
	f.store_string(JSON.stringify({"schema":1,"complete":complete,"checks":checks,"failures":failures,"hardware":metadata,"resolution":str(actual_resolution),"checkpoints":checkpoints,"transitions":transitions},"\t"))
	f.close()
	return DirAccess.rename_absolute(path+".tmp",path)==OK

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [5,6] or (args.size()==6 and args[5]!="focused") or RegEx.create_from_string("^res://[.]godot/weather-endurance-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
		quit(1)
		return
	var renderer:=RenderingServer.get_current_rendering_method()
	if renderer!=args[1] or not args[2].is_valid_int() or not args[3].is_valid_int():
		quit(1)
		return
	var focused_mode:=args.size()==6
	var dimensions:=args[4].split("x")
	if dimensions.size()!=2 or not dimensions[0].is_valid_int() or not dimensions[1].is_valid_int():
		quit(1)
		return
	var requested:=Vector2i(int(dimensions[0]),int(dimensions[1]))
	if requested.x<320 or requested.y<240 or requested.x>7680 or requested.y>4320:
		quit(1)
		return
	var count:=int(args[2])
	var target:=int(args[3])
	if count<MIN_FRAMES or count>MAX_FRAMES or count%ROUTE_FRAMES!=0 or target not in [30,60,90,120]:
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	metadata={"os":OS.get_name(),"os_version":OS.get_version(),"cpu":OS.get_processor_name(),"logical_cpus":OS.get_processor_count(),"physical_ram_bytes":OS.get_memory_info().get("physical",0),"gpu":RenderingServer.get_video_adapter_name(),"vendor":RenderingServer.get_video_adapter_vendor(),"api":RenderingServer.get_video_adapter_api_version(),"godot":Engine.get_version_info().string,"display":DisplayServer.get_name(),"renderer":renderer,"requested_frames":count,"requested_resolution":str(requested),"target_gpu_fps":target,"fps_cap":60,"fixed_dt":DT,"focus_policy":"production callback, real focus gate" if focused_mode else "independent diagnostic harness; production focus gate remains enabled"}
	root.min_size=requested
	root.size=requested
	root.grab_focus()
	Engine.max_fps=60
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	if not scene.landscape_ready or scene.lab_controller.settings.is_empty():
		push_error("Review library or lab unavailable")
		quit(1)
		return
	var c=scene.lab_controller
	var data:=Profile.defaults(1)
	data.cloud_animation=true
	data.cloud_time=17.0
	data.wind_x=2.0
	data.wind_z=-1.0
	data.rain_visible=true
	data.rain_rate=0.8
	data.rain_simulation=true
	data.wetness=0.8
	data.surface_wetness=0.8
	data.snow_visible=true
	data.snowfall=0.5
	data.splash_visible=true
	data.puddles=true
	data.ripples=true
	data.runoff=true
	data.vegetation=true
	data.cold_enabled=true
	data.cold_simulation=true
	data.snow_cover=0.3
	data.melt_enabled=true
	data.snow_relief=true
	data.air_temperature=5.0
	data.surface_temperature=5.0
	data=Budget.preset(data,2,renderer)
	check(c.apply(data,true),"Apply common stress ceiling")
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	# Avoid double observation: this harness uses measured frame times directly.
	if not focused_mode: RenderingServer.frame_post_draw.disconnect(scene._observe_adaptive_frame)
	var camera:Camera3D=scene.player.first_person_camera
	camera.make_current()
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	_reset_precipitation(c)
	for i in ROUTE_FRAMES:
		_pose(camera,i)
		_step(scene,camera,DT)
		await RenderingServer.frame_post_draw
	actual_resolution=root.get_texture().get_image().get_size()
	check(actual_resolution.x>0 and actual_resolution.y>0,"Actual render dimensions available")
	metadata["requested_resolution_met"]=actual_resolution.x>=requested.x and actual_resolution.y>=requested.y
	var manual:Dictionary=c.settings.duplicate(true)
	if focused_mode: root.grab_focus()
	check(c.start_adaptive(target),"Enable measured adaptive feedback")
	checkpoints.append(_memory("warmup",c))
	check(_write_endurance("partial.json",false),"Initial checkpoint")
	for lap in count/ROUTE_FRAMES:
		var gpu:Array[float]=[]
		var wall:Array[float]=[]
		var unfocused:=0
		var pending:=0
		var state_changes:=0
		var last:=Time.get_ticks_usec()
		for i in ROUTE_FRAMES:
			# Alternate route direction without discontinuous camera jumps.
			_pose(camera,ROUTE_FRAMES-1-i if lap%2==0 else i)
			_step(scene,camera,DT)
			if focused_mode: scene.editing=not root.has_focus()
			var before:=_climate_state(c)
			var old:int=c.adaptive.tier
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			var dt:=float(now-last)/1000000.0
			last=now
			var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			gpu.append(ms if is_finite(ms) else 0.0)
			wall.append(dt*1000.0)
			unfocused+=int(not root.has_focus())
			pending+=int(scene.cinematic.clouds.projection.state().pending)
			if not focused_mode: c.observe_adaptive(dt,ms,true)
			if before!=_climate_state(c): state_changes+=1
			if old!=c.adaptive.tier:
				transitions.append({"frame":lap*ROUTE_FRAMES+i,"from":old,"to":c.adaptive.tier,"p90_ms":c.adaptive.p90_ms,"effective":c.adaptive_values.duplicate()})
		check(state_changes==0 and c.settings==manual,"Adaptation does not edit climate state or manual settings")
		check(root.get_texture().get_image().get_size()==actual_resolution,"Stable resolution")
		var row:=_memory("lap_%d"%lap,c)
		row.merge({"lap":lap,"gpu":Stats.summarize(gpu,ROUTE_FRAMES),"wall":Stats.summarize(wall,ROUTE_FRAMES),"unfocused_frames":unfocused,"projection_pending_frames":pending,"tier":c.adaptive.tier,"p90_ms":c.adaptive.p90_ms,"raw_gpu_ms":gpu,"raw_wall_ms":wall,"snow_cover":c.cold.cover.x,"melt_water":c.melt.water})
		check(row.wall.samples==ROUTE_FRAMES,"Complete frame pacing measurements")
		# Timings can be unavailable on some devices: preserve the report but
		# never claim a qualified GPU feedback run on missing samples.
		checkpoints.append(row)
		check(_write_endurance("partial.json",false),"Lap checkpoint")
		print("ENDURANCE ",renderer," lap=",lap," gpu p95=",row.gpu.p95_ms," tier=",row.tier," focus loss=",unfocused)
	if focused_mode:
		scene.editing=true
		metadata["production_callback_connected"]=RenderingServer.frame_post_draw.is_connected(scene._observe_adaptive_frame)
		metadata["production_p90_ms"]=c.adaptive.p90_ms
		metadata["production_valid_window_observed"]=c.adaptive.p90_ms>0.0
	var final_state:=_climate_state(c)
	check(c.stop_adaptive() and c.settings==manual and _climate_state(c)==final_state,"Manual restore without climate reseed")
	check(c.rain.state().capacity==manual.rain_quality and c.snow.state().capacity==manual.snow_quality and c.splash.state().capacity==manual.splash_quality*manual.splash_quality*3,"Restore manual allocations")
	for i in 45: await RenderingServer.frame_post_draw
	checkpoints.append(_memory("restored",c))
	await capture("restored")
	var off:=Profile.defaults()
	off.clouds=false
	off.local_fog=false
	check(c.apply(off,true),"Disable effects")
	for i in 45: await RenderingServer.frame_post_draw
	checkpoints.append(_memory("disabled",c))
	check(c.rain.state().capacity==0 and c.snow.state().capacity==0 and c.splash.state().capacity==0,"Release precipitation buffers")
	c=null
	current_scene=null
	scene.queue_free()
	await process_frame
	await frames(45)
	checkpoints.append({"label":"unloaded","engine":Metrics.engine(),"rss":Metrics.linux_rss()})
	check(_write_endurance("report.json",true),"Write final report")
	print("ENDURANCE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
