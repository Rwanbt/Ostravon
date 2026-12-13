extends "res://tests/cinematic_puddle_playable_probe.gd"

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/ripple-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	var controller=scene.lab_controller
	var data:Dictionary=controller.settings.duplicate(true)
	data.cloud_animation=false
	data.cloud_shadows=false
	data.rain_visible=false
	data.wetness=1.0
	data.puddles=true
	data.puddle_retention=1.0
	data.rain_rate=1.0
	data.ripple_animation=false
	data.ripple_strength=1.0
	check(controller.apply(data,true),"Wet reference")
	scene.lab_panel.hide()
	scene.jump_to_view(0)
	for i in 45: await physics_frame
	scene.player.set_network_intent(Vector2.ZERO,0.12,-0.83,false,false,false)
	scene.cinematic.tick(20.0,scene.player.first_person_camera.global_position)
	await frames(12)
	var results:Array[Dictionary]=[]
	var frame_size:=root.get_texture().get_image().get_size()
	check(frame_size.x>=1280 and frame_size.y>=720,"Review resolution")
	for receiver in [0,2]:
		data.receiver=receiver
		data.cloud_shape=2
		for mode in [0,1,2,3,4,5]:
			data.ripples=mode!=0 and mode!=5
			data.ripple_phase=0.37 if mode==2 else 0.0
			data.rain_rate=0.0 if mode==3 else 1.0
			data.ripple_strength=0.0 if mode==4 else 1.0
			check(controller.apply(data,true),"Ripple mode")
			await frames(18)
			await capture("receiver_%d_%d"%[receiver,mode])
		var reference:=Image.load_from_file(output.path_join("receiver_%d_0.png"%receiver))
		check(reference.get_size()==frame_size,"Consistent resolution")
		var active:=Image.load_from_file(output.path_join("receiver_%d_1.png"%receiver))
		var change:=difference(reference,active)
		var phase:=difference(active,Image.load_from_file(output.path_join("receiver_%d_2.png"%receiver)))
		var dry_rain:=difference(reference,Image.load_from_file(output.path_join("receiver_%d_3.png"%receiver)))
		var zero:=difference(reference,Image.load_from_file(output.path_join("receiver_%d_4.png"%receiver)))
		var restored:=difference(reference,Image.load_from_file(output.path_join("receiver_%d_5.png"%receiver)))
		check(change>0.001 and phase>0.001,"Visible and phase dependent")
		check(maxf(dry_rain,maxf(zero,restored))<0.005,"Calm water invariant")
		results.append({"receiver":receiver,"changed_fraction":change,"phase_fraction":phase,"zero_rain_fraction":dry_rain,"zero_strength_fraction":zero,"restored_fraction":restored,"resolution":str(reference.get_size())})
	data.ripples=true
	data.ripple_animation=true
	data.ripple_phase=10.0
	check(controller.apply(data,true),"Animation enabled")
	await frames(12)
	var snapshot:Dictionary=controller.snapshot()
	check(snapshot.ripple_phase>10.0 and snapshot.ripple_phase<64.0,"Actual phase persisted")
	snapshot.ripple_animation=false
	check(controller.apply(snapshot,true),"Frozen snapshot")
	await frames(12)
	check(is_equal_approx(controller.ripples.phase,snapshot.ripple_phase),"Restored phase remains fixed")
	var timings:Array[Dictionary]=[]
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for enabled in [false,true,true,false]:
		data.ripples=enabled
		data.ripple_animation=true
		data.rain_rate=1.0
		data.ripple_strength=1.0
		check(controller.apply(data,true),"Timing mode")
		await frames(12)
		var samples:Array[float]=[]
		for i in 60:
			await RenderingServer.frame_post_draw
			var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if is_finite(ms) and ms>0.0: samples.append(ms)
		check(samples.size()==60,"Timing samples")
		if samples.size()==60:
			samples.sort()
			timings.append({"enabled":enabled,"samples":samples.size(),"p50_ms":samples[29],"p95_ms":samples[56],"max_ms":samples[-1]})
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"results":results,"timings":timings},"\t"))
		report.close()
	print("RIPPLES PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
