extends "res://tests/cinematic_puddle_playable_probe.gd"
const Metrics=preload("res://labs/shader_light_weather_lab/memory_metrics.gd")
const Budget=preload("res://labs/shader_light_weather_lab/render_budget.gd")
var rows:Array[Dictionary]=[]

func _inventory(scene:Node3D)->Dictionary:
	var c=scene.lab_controller
	var clouds=scene.cinematic.clouds
	var capacities:Array[int]=[]
	for batch in [c.rain,c.snow,c.splash]: capacities.append(batch._node.multimesh.instance_count)
	return {"rain_capacity":capacities[0],"snow_capacity":capacities[1],"splash_capacity":capacities[2],"instance_transform_payload_bytes":(capacities[0]+capacities[1]+capacities[2])*12*4,
		"cloud_field_payload_bytes":512*512 if clouds._texture!=null else 0,"cloud_volume_payload_bytes":64*64*64 if clouds._volume_texture!=null else 0,
		"projection_viewports":clouds.projection._viewports.size(),"projection_rgba16f_color_payload_estimate_bytes":clouds.projection._viewports.size()*512*512*8,
		"splash_height_payload_bytes":101*101*4 if c.splash._height_map!=null else 0,"pbr_receivers":scene.cloud_receivers.state(),"terrain_vertices":scene.terrain.get_node("Landscape").mesh.surface_get_array_len(0)}

func _checkpoint(label:String,scene:Node3D=null)->void:
	root.grab_focus()
	await frames(45)
	var row:Dictionary={"label":label,"engine":Metrics.engine(),"rss":Metrics.linux_rss()}
	if is_instance_valid(scene): row["inventory"]=_inventory(scene)
	row["focused"]=root.has_focus()
	rows.append(row)
	var checkpoint:=FileAccess.open(output.path_join("partial.json"),FileAccess.WRITE)
	if checkpoint!=null: checkpoint.store_string(JSON.stringify(rows,"\t"))
	print("MEMORY ",label," ",row.engine," ",row.get("inventory",{}))

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or RegEx.create_from_string("^res://[.]godot/weather-memory-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	await _checkpoint("empty")
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	if not scene.landscape_ready or scene.lab_controller.settings.is_empty():
		quit(1)
		return
	var c=scene.lab_controller
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.jump_to_view(0)
	root.grab_focus()
	await frames(12)
	await _checkpoint("defaults",scene)
	var off:=Profile.defaults()
	off.clouds=false
	off.local_fog=false
	off.cloud_animation=false
	check(c.apply(off,true),"Disabled reference")
	await _checkpoint("off_initial",scene)
	var stress:=Profile.defaults(1)
	stress.cloud_animation=false
	stress.rain_visible=true
	stress.rain_rate=0.8
	stress.snow_visible=true
	stress.snowfall=0.5
	stress.splash_visible=true
	stress.wetness=1.0
	stress.surface_wetness=1.0
	stress.puddles=true
	stress.ripples=true
	stress.runoff=true
	stress.vegetation=true
	stress.cold_enabled=true
	stress.snow_cover=0.3
	stress.snow_relief=true
	for cycle in 3:
		for tier in ([0,1,2] if cycle==0 else [2]):
			var data:=Budget.preset(stress,tier,RenderingServer.get_current_rendering_method())
			check(c.apply(data,true),"Stress budget")
			await _checkpoint("cycle_%d_tier_%d"%[cycle,tier],scene)
			check(not scene.cinematic.clouds.projection.state().pending,"Projection settled")
			if args[1]=="bounded":
				var inv:Dictionary=rows[-1].inventory
				check(inv.rain_capacity==data.rain_quality and inv.snow_capacity==data.snow_quality and inv.splash_capacity==data.splash_quality*data.splash_quality*3,"Capacity follows budget")
		check(c.apply(off,true),"Disable effects")
		await _checkpoint("cycle_%d_off"%cycle,scene)
		var inv:Dictionary=rows[-1].inventory
		check(inv.projection_viewports==0 and not scene.extended_cloud_receivers,"Release projection and receivers")
		if args[1]=="bounded": check(inv.instance_transform_payload_bytes==0,"Release disabled buffers")
	c=null
	current_scene=null
	scene.queue_free()
	scene=null
	await process_frame
	await _checkpoint("unloaded")
	check(rows[-1].engine.orphans<=rows[0].engine.orphans,"No orphan node growth after unload")
	check(rows[-1].rss.get("VmRSS",0)>0 if OS.get_name()=="Linux" else true,"Process RSS available on Linux")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"mode":args[1],"checkpoints":rows},"\t"))
		report.close()
	print("MEMORY PROBE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
