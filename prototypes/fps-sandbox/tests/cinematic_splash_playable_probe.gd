extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/splash-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	var data:Dictionary=c.settings.duplicate(true)
	data.cloud_animation=false
	data.cloud_shadows=false
	data.rain_visible=false
	data.rain_rate=1.0
	data.wetness=1.0
	data.puddles=true
	data.splash_quality=32
	data.splash_strength=1.0
	data.splash_animation=false
	data.wind_x=0.0
	data.wind_z=0.0
	check(c.apply(data,true),"Fixed review")
	scene.lab_panel.hide()
	var camera:=Camera3D.new()
	scene.add_child(camera)
	var p:=Vector3(-16,Terrain.height_at(-16,15)+0.50,15)
	camera.global_position=p
	camera.look_at(p+Vector3(0,-0.5,-1),Vector3.UP)
	camera.fov=65.0
	camera.make_current()
	scene.cinematic.tick(20.0,p)
	await frames(12)
	scene.set_process(false)
	var results:Dictionary={}
	for mode in ["off","on","phase","zero_rate","zero_strength","dry_on","dry_off","restored"]:
		data.splash_visible=mode not in ["off","dry_off","restored"]
		data.splash_phase=0.47 if mode=="phase" else 0.0
		data.rain_rate=0.0 if mode=="zero_rate" else 1.0
		data.splash_strength=0.0 if mode=="zero_strength" else 1.0
		data.wetness=0.0 if mode in ["dry_on","dry_off"] else 1.0
		check(c.apply(data,true),"Apply "+mode)
		c.splash.tick(0.0,camera.global_position)
		await frames(12)
		await capture(mode)
	var ref:=Image.load_from_file(output.path_join("off.png"))
	var on:=Image.load_from_file(output.path_join("on.png"))
	for mode in ["on","zero_rate","zero_strength","restored"]:
		results[mode]=difference(ref,Image.load_from_file(output.path_join(mode+".png")))
	results.phase=difference(on,Image.load_from_file(output.path_join("phase.png")))
	results.dry=difference(Image.load_from_file(output.path_join("dry_on.png")),Image.load_from_file(output.path_join("dry_off.png")))
	check(results.on>0.00005 and results.phase>0.00005,"Visible and varying impacts")
	check(maxf(results.zero_rate,maxf(results.zero_strength,results.restored))<0.005,"Inactive modes restore reference")
	check(results.dry<results.on,"Wet surface amplifies splashes")
	data.splash_visible=true
	data.rain_shelter=true
	data.wetness=1.0
	data.puddles=false
	camera.global_position=Vector3(0,0.60,0.0)
	camera.look_at(Vector3(0,0.145,1.2),Vector3.UP)
	for mode in ["roof_on","roof_off","roof_reference"]:
		data.splash_visible=mode!="roof_reference"
		data.rain_shelter=mode!="roof_off"
		check(c.apply(data,true),"Roof fixture")
		c.splash.tick(0.0,camera.global_position)
		await frames(12)
		await capture(mode)
	# Compare against matched shelter state, avoiding changes in puddle masks.
	data.splash_visible=false
	data.rain_shelter=false
	check(c.apply(data,true),"Unprotected reference")
	await frames(12)
	await capture("roof_reference_off")
	results.roof_on=difference(Image.load_from_file(output.path_join("roof_on.png")),Image.load_from_file(output.path_join("roof_reference.png")))
	results.roof_off=difference(Image.load_from_file(output.path_join("roof_off.png")),Image.load_from_file(output.path_join("roof_reference_off.png")))
	check(results.roof_on<results.roof_off and results.roof_off>0.00005,"Roof reduces visible impacts")
	data.splash_visible=true
	data.splash_animation=true
	data.splash_phase=1.0
	check(c.apply(data,true),"Animation")
	c.splash.tick(0.15,camera.global_position)
	check(is_equal_approx(float(c.snapshot().splash_phase),1.15),"Persist actual phase")
	camera.global_position=p
	camera.look_at(p+Vector3(0,-0.5,-1),Vector3.UP)
	data.splash_animation=false
	data.cold_enabled=true
	data.snow_cover=1.0
	check(c.apply(data,true),"Snow suppresses impacts")
	c.splash.tick(0.0,camera.global_position)
	await frames(12)
	await capture("snow_on")
	data.splash_visible=false
	check(c.apply(data,true),"Snow reference")
	await frames(12)
	await capture("snow_off")
	results.snow=difference(Image.load_from_file(output.path_join("snow_on.png")),Image.load_from_file(output.path_join("snow_off.png")))
	check(results.snow<0.00001,"Complete snow cover suppresses ejecta")
	data.cold_enabled=false
	data.splash_animation=true
	data.puddles=true
	var timings:Array[Dictionary]=[]
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	# Repeated short interleaved pairs reduce drift compared with long A/B blocks.
	for pair in 6:
		for enabled in ([false,true] if pair%2==0 else [true,false]):
			data.splash_visible=enabled
			check(c.apply(data,true),"Timing mode")
			c.splash.tick(0.0,camera.global_position)
			await frames(12)
			var samples:Array[float]=[]
			for i in 30:
				c.splash.tick(1.0/60.0,camera.global_position)
				await RenderingServer.frame_post_draw
				var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if is_finite(ms) and ms>0.0: samples.append(ms)
			check(samples.size()==30,"Timing samples")
			if samples.size()==30:
				samples.sort()
				timings.append({"pair":pair,"enabled":enabled,"samples":samples.size(),"p50_ms":samples[14],"p95_ms":samples[28]})
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"results":results,"timings":timings,"resolution":str(ref.get_size())},"\t"))
		report.close()
	print("SPLASH PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
