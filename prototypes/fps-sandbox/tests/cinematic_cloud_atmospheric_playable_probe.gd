extends "res://tests/cinematic_puddle_playable_probe.gd"
## Atmospheric scale A/B/A in three weather states and PBR receivers.
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cloud-atmospheric-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
	var clouds=scene.cinematic.clouds
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var pos:=Vector3(-16,Terrain.height_at(-16,15)+1.65,15)
	camera.global_position=pos
	camera.look_at(pos+Vector3(0,0.22,-1),Vector3.UP)
	camera.make_current()
	var rows:Array[Dictionary]=[]
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	# Cover all three atmospheres; also verify the continuous PBR receiver.
	for fixture in [{"weather":0,"receiver":0},{"weather":1,"receiver":0},{"weather":2,"receiver":0},{"weather":0,"receiver":2}]:
		var label:="w%d_r%d"%[fixture.weather,fixture.receiver]
		var data:=Profile.defaults(fixture.weather)
		data.cloud_animation=false
		data.cloud_time=17.0
		data.cloud_steps=24
		data.cloud_shadows=true
		data.receiver=fixture.receiver
		data.local_fog=false
		data.depth=false
		data.daylight_balance=true
		var samples:Array[Dictionary]=[]
		var maps:Array[Image]=[]
		var footprint: String=""
		for mode in [3,4,3]:
			data.cloud_shape=mode
			var old:Texture2D=clouds.projection.texture()
			if not controller.apply(data,true):
				push_error(controller.last_error)
				quit(1)
				return
			if not samples.is_empty(): check(clouds.projection.texture()==null,"Reject stale optical tile on model switch")
			scene.cinematic.tick(20.0,pos)
			await frames(45)
			# The lab process is disabled during measurements; explicitly sync
			# the completed projection with native and continuous receivers.
			scene.cinematic.tick(0.0,pos)
			# The production _process() fans out the source uniforms every frame.
			# This frozen-scene probe must perform the same operation explicitly.
			if scene.extended_cloud_receivers: scene.cloud_receivers.update(clouds)
			await frames(20)
			var st:Dictionary=clouds.projection.state()
			var tile:Texture2D=clouds.projection.texture()
			if tile==null or not st.ready or st.pending:
				push_error("Projection not ready: "+str(st))
				quit(1)
				return
			check(st.sculpted and st.atmospheric==(mode==4) and st.period==clouds.period_m() and st.base==clouds.base_m() and st.thickness==clouds.thickness_m(),"Published model and geometry identity")
			check(clouds._material.get_shader_parameter("cloud_atmospheric_volume")== (mode==4) and clouds._material.get_shader_parameter("cloud_period_m")==clouds.period_m(),"Sky geometry identity")
			if not samples.is_empty(): check(tile!=old,"New cache texture")
			if fixture.receiver==0:
				check(clouds.native_shadow.state().atmospheric==(mode==4) and clouds.native_shadow.state().period==clouds.period_m() and clouds.native_shadow.state().altitude==clouds.altitude_m() and clouds.native_shadow.state().cached_projection,"Native geometry identity")
			else:
				var terrain:ShaderMaterial=scene.terrain.get_node("Landscape").material_override
				check(terrain.get_shader_parameter("cloud_projection")==tile and terrain.get_shader_parameter("cloud_period_m")==clouds.period_m() and terrain.get_shader_parameter("cloud_base_m")==clouds.base_m(),"PBR uses matching optical geometry")
				var all_synced:bool=not scene.cloud_receivers._variants.is_empty()
				for variant in scene.cloud_receivers._variants.values():
					for key in scene.cloud_receivers.CLOUD_KEYS:
						all_synced=all_synced and variant.get_shader_parameter(key)==terrain.get_shader_parameter(key)
				check(all_synced,"Every extended material shares atmospheric uniforms")
			if samples.is_empty():
				footprint=clouds.state().field_sha256
			check(clouds.state().phase.is_equal_approx(clouds.Field.wind_phase(clouds.wind,17.0,clouds.period_m())),"Metre-based wind phase")
			check((clouds.state().field_sha256==footprint)==(mode==3),"Weather tile identity and restoration")
			check(clouds.state().time==17.0,"Preserve physical wind time")
			maps.append(tile.get_image())
			await capture(label+"_%d"%samples.size())
			var values:Array[float]=[]
			for i in 120:
				await RenderingServer.frame_post_draw
				var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if is_finite(ms) and ms>0.0: values.append(ms)
			check(values.size()>=110,"GPU timings available")
			values.sort()
			if not values.is_empty(): samples.append({"mode":mode,"count":values.size(),"p50_ms":values[ceili(values.size()*0.5)-1],"p95_ms":values[ceili(values.size()*0.95)-1],"p99_ms":values[ceili(values.size()*0.99)-1]})
			else: samples.append({"mode":mode,"count":0})
		var first:=Image.load_from_file(output.path_join(label+"_0.png"))
		var sculpted:=Image.load_from_file(output.path_join(label+"_1.png"))
		var restored:=Image.load_from_file(output.path_join(label+"_2.png"))
		var image_delta:=difference(first,sculpted)
		var image_restore:=difference(first,restored)
		var map_delta:=difference(maps[0],maps[1])
		var map_restore:=difference(maps[0],maps[2])
		check(first.get_size()==Vector2i(1280,720),"Capture resolution")
		check(image_delta>0.005,"Visible change")
		check(image_restore<0.005,"Legacy image restored")
		check(map_delta>0.005 and map_restore<0.0001,"Matching optical tile changes and restores")
		rows.append({"case":label,"changed_fraction":image_delta,"restored_fraction":image_restore,"map_changed_fraction":map_delta,"map_restored_fraction":map_restore,"timings":samples})
		print("CLOUD ATMOSPHERIC ",rows[-1])
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"resolution":[1280,720],"rows":rows},"\t"))
	report.close()
	print("Cloud atmospheric playable: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
