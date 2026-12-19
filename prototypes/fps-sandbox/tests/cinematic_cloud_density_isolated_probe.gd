extends "res://tests/cinematic_cloud_density_culling_probe.gd"
## Isolate the same production sky and projection shaders from landscape/game costs.
const Layer=preload("res://systems/lighting/cinematic_cloud_layer.gd")
const CloudProjection=preload("res://systems/lighting/cinematic_cloud_projection.gd")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [1,2] or (args.size()==2 and args[1] not in ["invariant","specialized"]) or RegEx.create_from_string("^res://[.]godot/cloud-density-isolated-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	invariant_candidate=args.size()==2 and args[1]=="invariant"
	var specialize:=args.size()==2 and args[1]=="specialized"
	if specialize: specialized_shape=4
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	root.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale=1.5
	root.grab_focus()
	Engine.max_fps=60
	var density:=candidate_density()
	if density.is_empty():
		quit(1)
		return
	var world:=Node3D.new()
	root.add_child(world)
	var environment:=Environment.new()
	environment.background_mode=Environment.BG_SKY
	environment.sky=Sky.new()
	environment.sky.sky_material=ProceduralSkyMaterial.new()
	var environment_node:=WorldEnvironment.new()
	environment_node.environment=environment
	world.add_child(environment_node)
	var sun:=DirectionalLight3D.new()
	sun.light_energy=1.0
	world.add_child(sun)
	var camera:=Camera3D.new()
	world.add_child(camera)
	camera.position=Vector3(-20,25,15)
	camera.look_at(camera.position+Vector3(0.45,0.27,-1),Vector3.UP)
	camera.make_current()
	var clouds:=Layer.new()
	clouds.animation_enabled=false
	if not clouds.start(world,environment,sun,true):
		quit(1)
		return
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var sky_variant:Shader
	var projection_variant:Shader
	var rows:Array[Dictionary]=[]
	var fixtures:=[{"coverage":0.43,"elevation":37.0,"shape":4},{"coverage":0.73,"elevation":37.0,"shape":4},{"coverage":0.52,"elevation":12.0,"shape":4},{"coverage":0.43,"elevation":37.0,"shape":3}]
	for fixture in fixtures:
		sun.rotation_degrees=Vector3(-fixture.elevation,35,0)
		check(clouds.set_shape_mode(fixture.shape) and clouds.set_coverage(fixture.coverage) and clouds.set_time(17.0),"Matched volume geometry")
		clouds.reapply({})
		clouds.tick(1.0,camera.position)
		var projection:=CloudProjection.new()
		check(projection.start(world,clouds._active_texture(),clouds._volume_texture,clouds.period_m(),clouds.base_m(),clouds.thickness_m(),true,fixture.shape==4),"Reference optical tile start")
		check(projection.update(sun.global_basis.z.normalized(),fixture.coverage),"Bake requested")
		await frames(24)
		if not projection.state().ready or projection.state().pending:
			quit(1)
			return
		var reference:ShaderMaterial=clouds._material
		if sky_variant==null or (specialize and specialized_shape!=fixture.shape):
			if specialize: specialized_shape=fixture.shape
			sky_variant=candidate_shader(reference.shader,density)
		if projection_variant==null: projection_variant=candidate_shader(projection._materials[projection._front].shader,density)
		if sky_variant==null or projection_variant==null:
			quit(1)
			return
		var map_reference:Image=projection.texture().get_image()
		var map_candidate:=await projection_image(projection,projection_variant)
		var map_equal:bool=map_reference.get_format()==map_candidate.get_format() and map_reference.get_data()==map_candidate.get_data()
		check(map_equal,"Byte-identical HDR optical tile")
		var candidate:=material_variant(reference,sky_variant)
		var states:Array[Dictionary]=[]
		var images:Array[Image]=[]
		for material in [reference,candidate,reference]:
			clouds._sky.sky_material=material
			var result:=await _measure(rid)
			check(result.gpu.samples==SAMPLES,"Complete timing window")
			var img:=root.get_texture().get_image()
			check(img.get_size()==Vector2i(1280,720),"Matched output resolution")
			check(img.save_png(output.path_join("v%d_%d.png"%[rows.size(),states.size()]))==OK,"Capture")
			images.append(img)
			states.append(result)
		var change:=difference(images[0],images[1])
		var restore:=difference(images[0],images[2])
		check(change<0.0001 and restore<0.0001,"Sky image parity and restoration")
		check(clouds._sky.sky_material==reference,"Original sky restored")
		if states.any(func(s:Dictionary)->bool: return s.gpu.samples!=SAMPLES):
			quit(1)
			return
		var row:Dictionary={"fixture":fixture,"map_exact":map_equal,"changed_fraction":change,"restored_fraction":restore,"states":states,"bracket":Stats.bracket(states[0].gpu.p50_ms,states[1].gpu.p50_ms,states[2].gpu.p50_ms)}
		rows.append(row)
		print("CLOUD DENSITY ISOLATED ",fixture," ",row.bracket," tile exact=",map_equal," image delta=",change)
		var partial:=FileAccess.open(output.path_join("partial.json"),FileAccess.WRITE)
		if partial!=null:
			partial.store_string(JSON.stringify(rows,"\t"))
			partial.close()
		projection.stop()
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"candidate":"specialized" if specialize else ("invariant" if invariant_candidate else "density_culling"),"device":RenderingServer.get_video_adapter_name(),"output":[1280,720],"nominal_3d":[1920,1080],"rows":rows},"\t"))
	report.close()
	clouds.stop()
	world.queue_free()
	await process_frame
	print("Cloud density isolated: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
