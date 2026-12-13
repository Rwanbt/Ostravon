extends "res://tests/cinematic_puddle_playable_probe.gd"
const Stats=preload("res://tests/shader_weather_benchmark_stats.gd")
const Budget=preload("res://labs/shader_light_weather_lab/render_budget.gd")
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const ROUTE_FRAMES:=240
const WARMUP:=90
const DT:=1.0/60.0
const WAYPOINTS:=[Vector2(-16,15),Vector2(-7,12),Vector2(0,9),Vector2(0,4.0),Vector2(0,0.65)]

func _pose(camera:Camera3D,index:int)->void:
	var t:=clampf(float(index)/float(ROUTE_FRAMES-1),0.0,1.0)*4.0
	var segment:=mini(floori(t),3)
	var p:Vector2=WAYPOINTS[segment].lerp(WAYPOINTS[segment+1],t-segment)
	var ground:=Terrain.height_at(p.x,p.y)
	if absf(p.x)<7.5 and absf(p.y-2.0)<9.0: ground=maxf(ground,0.0)
	if absf(p.x)<4.8 and p.y>=-0.45 and p.y<=1.85: ground=maxf(ground,0.145)
	camera.global_position=Vector3(p.x,ground+1.65,p.y)
	var yaw:=lerpf(0.10,0.0,smoothstep(0.0,3.0,t))
	camera.global_rotation=Vector3(-0.15,yaw,0.0)

func _step(scene:Node3D,camera:Camera3D,delta:float)->void:
	# Drive the actual lab at a fixed simulation increment, independently
	# of render pacing. Player physics/input are disabled for this camera track.
	scene.cinematic.tick(delta,camera.global_position)
	if scene.local_bounce.active(): scene.local_bounce.tick(delta,scene.sun,scene.cinematic._env,scene.cinematic.clouds)
	if scene.extended_cloud_receivers: scene.cloud_receivers.update(scene.cinematic.clouds)
	scene.lab_controller.tick(delta)

func _reset_precipitation(c:RefCounted)->void:
	for batch in [c.rain,c.snow]:
		batch._time=0.0
		batch._travel=Vector2.ZERO
		batch._fall=0.0

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [2,3] or (args.size()==3 and args[2]!="prewarm") or RegEx.create_from_string("^res://[.]godot/route-benchmark-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	var prewarm:=args.size()==3
	var renderer:=RenderingServer.get_current_rendering_method()
	if renderer!=args[1]:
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
	var data:=Profile.defaults(1)
	data.cloud_animation=true
	data.cloud_time=17.0
	data.wind_x=2.0
	data.wind_z=-1.0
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
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	camera.make_current()
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	# Optional full-route shader/cache preconditioning for steady-state study.
	# The baseline run remains available to compare cold-start variability.
	if prewarm:
		for tier in 3:
			check(c.apply(Budget.preset(data,tier,renderer),true),"Prewarm budget")
			_reset_precipitation(c)
			for i in WARMUP+ROUTE_FRAMES:
				_pose(camera,maxi(0,i-WARMUP))
				_step(scene,camera,DT)
				await RenderingServer.frame_post_draw
	var runs:Array[Dictionary]=[]
	var resolution:=Vector2i.ZERO
	for round_index in 3:
		for tier in Stats.order(round_index):
			root.grab_focus()
			var preset:=Budget.preset(data,tier,renderer)
			check(c.apply(preset,true),"Apply budget")
			_reset_precipitation(c)
			_pose(camera,0)
			scene.cinematic._zone=scene.cinematic.Zones.sample(camera.global_position,scene.cinematic.zones)
			for i in WARMUP:
				_step(scene,camera,DT)
				await RenderingServer.frame_post_draw
			check(not scene.cinematic.clouds.projection.state().pending,"Warmup completed projection")
			var gpu:Array[float]=[]
			var cpu:Array[float]=[]
			var wall:Array[float]=[]
			var simulation:Array[float]=[]
			var cache_pending:=0
			var unfocused:=0
			var last:=Time.get_ticks_usec()
			for i in ROUTE_FRAMES:
				var start:=Time.get_ticks_usec()
				_pose(camera,i)
				_step(scene,camera,DT)
				simulation.append(maxf(0.001,float(Time.get_ticks_usec()-start)/1000.0))
				await RenderingServer.frame_post_draw
				var now:=Time.get_ticks_usec()
				wall.append(float(now-last)/1000.0)
				last=now
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
				cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
				cache_pending+=int(scene.cinematic.clouds.projection.state().pending)
				unfocused+=int(not root.has_focus())
			var im:=root.get_texture().get_image()
			if resolution==Vector2i.ZERO: resolution=im.get_size()
			check(im.get_size()==resolution and resolution.x>=1280 and resolution.y>=720,"Stable resolution")
			check(im.save_png(output.path_join("round_%d_tier_%d.png"%[round_index,tier]))==OK,"End frame capture")
			var summary:Dictionary={"round":round_index,"tier":tier,"gpu":Stats.summarize(gpu,ROUTE_FRAMES),"viewport_cpu":Stats.summarize(cpu,ROUTE_FRAMES),"wall":Stats.summarize(wall,ROUTE_FRAMES),"simulation_cpu":Stats.summarize(simulation,ROUTE_FRAMES),"projection_pending_frames":cache_pending,"unfocused_frames":unfocused,"raw_gpu_ms":gpu,"raw_wall_ms":wall,"rain_slots":c.rain.state().count,"snow_slots":c.snow.state().count,"splash_slots":c.splash.state().slots}
			check(summary.gpu.samples==ROUTE_FRAMES and summary.wall.samples==ROUTE_FRAMES,"Complete timing samples")
			runs.append(summary)
			_write_report("partial.json",renderer,resolution,prewarm,runs)
			print("ROUTE ",renderer," round=",round_index," tier=",tier," GPU=",summary.gpu.p50_ms," / ",summary.gpu.p95_ms," / ",summary.gpu.p99_ms)
	check(_write_report("report.json",renderer,resolution,prewarm,runs),"Write complete report")
	print("ROUTE BENCHMARK ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)

func _write_report(filename:String,renderer:String,resolution:Vector2i,prewarm:bool,runs:Array[Dictionary])->bool:
	var report:=FileAccess.open(output.path_join(filename+".tmp"),FileAccess.WRITE)
	if report==null: return false
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"renderer":renderer,"resolution":str(resolution),"fps_cap":60,"prewarm_all_tiers":prewarm,"fixed_dt":DT,"route_frames":ROUTE_FRAMES,"warmup_frames":WARMUP,"complete":runs.size()==9,"runs":runs},"\t"))
	report.close()
	return DirAccess.rename_absolute(output.path_join(filename+".tmp"),output.path_join(filename))==OK
