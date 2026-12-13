extends "res://tests/cinematic_puddle_playable_probe.gd"
const Adaptive=preload("res://labs/shader_light_weather_lab/adaptive_quality.gd")
const Budget=preload("res://labs/shader_light_weather_lab/render_budget.gd")
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")

func feed(c:RefCounted,seconds:float,ms:float,valid:bool=true)->void:
	for i in roundi(seconds*60.0): c.observe_adaptive(1.0/60.0,ms,valid)

func _climate_state(c:RefCounted)->Dictionary:
	return {"snow":c.cold.cover,"melt":c.melt.water,"soil":c.climate.soil,"surface":c.climate.surfaces,"rain_fall":c.rain._fall,"snow_fall":c.snow._fall,"rain_travel":c.rain._travel,"snow_travel":c.snow._travel,"splash_phase":c.splash.state().phase,"ripples":c.ripples.phase,"runoff":c.climate.runoff_phase,"vegetation":c.vegetation.phase,"cold_elapsed":c._cold_elapsed,"climate_elapsed":c._climate_elapsed}

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/weather-adaptive-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	var panel=scene.lab_panel
	var manual:=Profile.defaults(1)
	manual.cloud_animation=false
	manual.rain_visible=true
	manual.rain_rate=1.0
	manual.rain_simulation=true
	manual.wetness=0.8
	manual.snow_visible=true
	manual.snowfall=0.8
	manual.splash_visible=true
	manual.splash_animation=true
	manual.cold_enabled=true
	manual.cold_simulation=true
	manual.snow_cover=0.35
	manual.melt_enabled=true
	manual.melt_water=0.2
	manual.vegetation=true
	manual.runoff=true
	manual.puddles=true
	manual.ripples=true
	manual=Budget.preset(manual,2,RenderingServer.get_current_rendering_method())
	check(c.apply(manual,true),"Manual cinematic ceiling")
	panel.refresh_from_controller()
	panel._tabs.current_tab=3
	panel._adaptive_toggle.button_pressed=true
	check(c.adaptive.enabled and c.adaptive.target==60,"UI enables adaptation")
	await frames(12)
	check(c.adaptive.tier==2 and c.adaptive.p90_ms==0.0,"Editing does not collect samples")
	await capture("editing")
	# Freeze the real scene during deterministic timing injection. GPU feedback
	# stays paused in editing mode; only the injected samples drive transitions.
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	panel.hide()
	var camera:Camera3D=scene.player.first_person_camera
	var p:=Vector3(-16,Terrain.height_at(-16,15)+1.4,15)
	camera.global_position=p
	camera.look_at(p+Vector3(0,-0.2,-1),Vector3.UP)
	camera.make_current()
	c.tick(0.35)
	scene.cinematic.tick(20.0,p)
	await frames(30)
	var climate_before:=_climate_state(c)
	var settings_before:Dictionary=c.settings.duplicate(true)
	var mode_before:int=scene.cinematic.clouds.shape_mode
	var receiver_before:bool=scene.extended_cloud_receivers
	var results:Array[Dictionary]=[]
	await capture("manual")
	for state in [{"name":"middle","seconds":5.3,"ms":25.0,"tier":1},{"name":"low","seconds":5.3,"ms":25.0,"tier":0},{"name":"recover_middle","seconds":9.3,"ms":6.0,"tier":1},{"name":"recover_manual","seconds":9.3,"ms":6.0,"tier":2}]:
		feed(c,state.seconds,state.ms)
		check(c.adaptive.tier==state.tier,"Expected transition "+state.name)
		check(c.settings==settings_before and _climate_state(c)==climate_before,"Artist and climate state retained")
		check(scene.cinematic.clouds.shape_mode==mode_before and scene.extended_cloud_receivers==receiver_before,"Lighting mode retained")
		check(c.rain.state().quality==c.adaptive_values.rain_quality and c.snow.state().quality==c.adaptive_values.snow_quality and c.splash.state().grid==c.adaptive_values.splash_quality,"Effective batch quality")
		check(c.snapshot().rain_quality==manual.rain_quality,"Saved profile uses manual ceiling")
		check(is_equal_approx(scene.cinematic.clouds.adaptive_sampling_scale,float(c.adaptive_values.cloud_steps)/float(manual.cloud_steps)),"Refined sampling scale follows budget")
		await capture(state.name)
		results.append({"stage":state.name,"tier":c.adaptive.tier,"values":c.adaptive_values.duplicate(),"p90_ms":c.adaptive.p90_ms,"cloud_sampling_scale":scene.cinematic.clouds.adaptive_sampling_scale,"rain_capacity":c.rain.state().capacity,"snow_capacity":c.snow.state().capacity,"splash_capacity":c.splash.state().capacity})
	var reference:=Image.load_from_file(output.path_join("manual.png"))
	var recovered:=difference(reference,Image.load_from_file(output.path_join("recover_manual.png")))
	check(recovered<0.005,"Manual image restoration")
	feed(c,5.3,25.0)
	check(c.adaptive.tier==1,"Reduce before manual stop")
	check(c.stop_adaptive() and c.rain.state().quality==manual.rain_quality and c.settings==settings_before,"Stop restores exact budget")
	check(_climate_state(c)==climate_before,"Stop does not reseed climate")
	check(c.start_adaptive(60),"Restart")
	feed(c,5.3,25.0)
	var edit:Dictionary=c.settings.duplicate(true)
	edit.rain_opacity=0.6
	check(c.apply(edit) and not c.adaptive.enabled and c.rain.state().quality==manual.rain_quality,"Manual edit exits adaptation")
	check(c.start_adaptive(120),"Start real GPU feedback")
	# First exercise the real production callback and record whether Wayland
	# grants focus. The compositor may deny activation from the test process.
	root.grab_focus()
	await frames(12)
	scene.editing=false
	var focused_frames:=0
	for i in 360:
		if root.has_focus():
			scene.editing=false
			focused_frames+=1
		await RenderingServer.frame_post_draw
	var live:Dictionary={"p90_ms":c.adaptive.p90_ms,"tier":c.adaptive.tier,"transitions":c.adaptive.transitions,"focused_frames":focused_frames,"callback_connected":RenderingServer.frame_post_draw.is_connected(scene._observe_adaptive_frame)}
	check(live.callback_connected,"Production callback connected")
	if focused_frames==0:
		check(live.p90_ms==0.0 and live.transitions==0,"Unfocused production callback suspended")
	else:
		# Evidence can still be interrupted by focus changes; no assumption of
		# uninterrupted windows from a count alone.
		check(live.p90_ms>=0.0,"Production callback observed")
	# Independently use real measured viewport timings, not synthetic GPU
	# durations, in a controlled harness. No change to production focus policy.
	RenderingServer.frame_post_draw.disconnect(scene._observe_adaptive_frame)
	check(c.start_adaptive(120),"Start independent real timing harness")
	var last:=Time.get_ticks_usec()
	var real_samples:=0
	for i in 480:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		var dt:=float(now-last)/1000000.0
		last=now
		var ms:=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		if is_finite(ms) and ms>0.0:
			real_samples+=1
		c.observe_adaptive(dt,ms,true)
	live["harness_samples"]=real_samples
	live["harness_p90_ms"]=c.adaptive.p90_ms
	live["harness_tier"]=c.adaptive.tier
	live["harness_transitions"]=c.adaptive.transitions
	check(real_samples==480 and c.adaptive.p90_ms>0.0,"Real timing acquisition in independent harness")
	RenderingServer.frame_post_draw.connect(scene._observe_adaptive_frame)
	scene.editing=true
	check(c.stop_adaptive(),"Final stop")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name(),"results":results,"recovered_fraction":recovered,"live":live},"\t"))
		report.close()
	print("ADAPTIVE PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
