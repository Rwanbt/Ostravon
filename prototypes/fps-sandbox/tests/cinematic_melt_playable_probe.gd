extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/melt-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	data.cold_enabled=true
	data.cold_simulation=true
	data.snow_cover=1.0
	data.air_temperature=-5.0
	data.surface_temperature=-5.0
	data.relative_humidity=0.1
	data.snowfall=0.0
	data.melt_enabled=true
	data.melt_retention=1.0
	data.melt_drain_time=300.0
	data.wetness=0.0
	data.puddles=true
	data.puddle_retention=1.0
	data.weather_wetness=false
	data.rain_simulation=false
	data.rain_rate=0.0
	check(c.apply(data,true),"Frozen reference")
	scene.lab_panel.hide()
	scene.jump_to_view(0)
	for i in 45: await physics_frame
	scene.player.set_network_intent(Vector2.ZERO,0.12,-0.83,false,false,false)
	scene.cinematic.tick(20.0,scene.player.first_person_camera.global_position)
	await frames(12)
	scene.set_process(false)
	c.tick(90.0)
	check(c.cold.cover.x==1.0 and c.melt.water==0.0 and c.effective_soil()==0.0,"Frozen remains dry")
	await capture("frozen")
	data.air_temperature=8.0
	data.surface_temperature=8.0
	check(c.apply(data),"Start thaw without reseed")
	var states:Array[Dictionary]=[]
	for seconds in [30.0,60.0,120.0]:
		c.tick(seconds)
		states.append({"delta":seconds,"snow":c.cold.cover.x,"water":c.melt.water,"effective_soil":c.effective_soil(),"balance":c.melt.last_balance})
		await capture("thaw_%d"%int(seconds))
	check(c.cold.cover.x<0.1 and c.melt.water>0.4 and c.climate.soil==0.0,"Thaw feeds independent water reservoir")
	var snap:Dictionary=c.snapshot()
	check(is_equal_approx(snap.melt_water,c.melt.water) and snap.wetness==0.0,"Save without double counting water")
	var retained:float=c.melt.water
	snap.cold_simulation=false
	check(c.apply(snap,true),"Freeze thaw snapshot")
	await capture("melt_on")
	snap.puddles=false
	check(c.apply(snap),"Disable puddles")
	await capture("puddles_off")
	snap.puddles=true
	snap.melt_enabled=false
	check(c.apply(snap),"Disable melt overlay")
	await capture("melt_off")
	check(c.effective_soil()==0.0 and c.melt.water==retained,"Disabled overlay preserves reservoir")
	snap.melt_enabled=true
	check(c.apply(snap),"Restore melt overlay")
	await capture("melt_restored")
	var on:=Image.load_from_file(output.path_join("melt_on.png"))
	var puddles:=difference(on,Image.load_from_file(output.path_join("puddles_off.png")))
	var wet:=difference(on,Image.load_from_file(output.path_join("melt_off.png")))
	var restored:=difference(on,Image.load_from_file(output.path_join("melt_restored.png")))
	check(puddles>0.001 and wet>0.005,"Meltwater visibly wets ground and feeds puddles")
	check(restored<0.005,"Exact overlay restoration")
	snap.receiver=2
	snap.cloud_shape=2
	check(c.apply(snap),"Continuous receiver")
	await capture("pbr_melt")
	var mat:ShaderMaterial=scene.terrain.get_node("Landscape").material_override
	check(is_equal_approx(float(mat.get_shader_parameter("wetness")),retained),"Continuous receiver shares effective moisture")
	snap.snow_cover=0.0
	check(c.apply(snap),"Manual snow cover edit")
	check(c.melt.water==retained,"Manual removal generates no meltwater")
	snap.cold_simulation=true
	snap.rain_simulation=true
	snap.rain_rate=0.0
	check(c.apply(snap),"Resume drainage")
	c.tick(300.0)
	check(absf(c.melt.water-retained*exp(-1.0))<0.00001,"Water drains after thaw")
	await capture("drained")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"states":states,"puddle_fraction":puddles,"wet_fraction":wet,"restored_fraction":restored,"retained_water":retained,"drained_water":c.melt.water,"resolution":str(on.get_size())},"\t"))
		report.close()
	print("MELT PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
