extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/snow-relief-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	data.snow_cover=0.85
	data.wetness=0.9
	data.puddles=true
	data.puddle_retention=0.8
	data.snow_relief_depth=0.12
	check(c.apply(data,true),"Winter reference")
	scene.lab_panel.hide()
	var mesh:MeshInstance3D=scene.terrain.get_node("Landscape")
	var original_mesh:=mesh.mesh
	var collision:CollisionShape3D=scene.terrain.get_node("NearCollision/CollisionShape3D")
	var original_shape:=collision.shape
	var camera:=Camera3D.new()
	scene.add_child(camera)
	var p:=Vector3(-16.0,Terrain.height_at(-16,15)+0.62,15.0)
	camera.global_position=p
	camera.look_at(p+Vector3(0,-0.12,-1),Vector3.UP)
	camera.fov=65.0
	camera.make_current()
	scene.cinematic.tick(20.0,p)
	await frames(12)
	var results:Array[Dictionary]=[]
	for receiver in [0,2]:
		data.receiver=receiver
		data.cloud_shape=2
		for mode in [0,1,2,3,4,5]:
			data.snow_relief=mode in [1,2,4]
			data.snow_relief_depth=0.0 if mode==2 else 0.12
			data.cold_enabled=mode not in [4,5]
			check(c.apply(data,true),"Relief mode")
			await frames(12)
			await capture("r%d_m%d"%[receiver,mode])
		var prefix:="r%d_m"%receiver
		var baseline:=Image.load_from_file(output.path_join(prefix+"0.png"))
		var changed:=difference(baseline,Image.load_from_file(output.path_join(prefix+"1.png")))
		var zero:=difference(baseline,Image.load_from_file(output.path_join(prefix+"2.png")))
		var restored:=difference(baseline,Image.load_from_file(output.path_join(prefix+"3.png")))
		var dry:=difference(Image.load_from_file(output.path_join(prefix+"4.png")),Image.load_from_file(output.path_join(prefix+"5.png")))
		check(changed>0.005,"Visible relief")
		check(maxf(zero,maxf(restored,dry))<0.005,"Zero depth, disable and no snow restore reference")
		results.append({"receiver":receiver,"changed_fraction":changed,"zero_depth_fraction":zero,"restored_fraction":restored,"no_snow_fraction":dry,"resolution":str(baseline.get_size())})
	check(mesh.mesh==original_mesh and collision.shape==original_shape,"Original mesh and physics shape retained")
	# An independent orthographic world measures the silhouette of the actual
	# displaced shader, not its colour change on the existing landscape.
	var fixture:Dictionary=await _silhouette(c._base_material)
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"results":results,"silhouette":fixture},"\t"))
		report.close()
	print("SNOW RELIEF PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)

func _silhouette(base:ShaderMaterial)->Dictionary:
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(640,360)
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color.BLACK
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color.WHITE
	env.ambient_light_energy=1.0
	var cam:=Camera3D.new()
	cam.environment=env
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=1.0
	cam.near=0.05
	cam.far=50.0
	viewport.add_child(cam)
	cam.make_current()
	var patch:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(4,4)
	plane.subdivide_width=3
	plane.subdivide_depth=3
	patch.mesh=plane
	patch.extra_cull_margin=0.12
	var mat:=base.duplicate(false) as ShaderMaterial
	patch.material_override=mat
	viewport.add_child(patch)
	mat.set_shader_parameter("cold_cover",Vector3(1,0,0))
	mat.set_shader_parameter("wetness",0.0)
	mat.set_shader_parameter("puddles_enabled",false)
	mat.set_shader_parameter("snow_relief_depth",0.12)
	var lifts:Array[float]=[]
	for mode in [0,1,2,3,4,5]:
		var center:=Vector3(20,0,20) if mode in [0,1,4,5] else (Vector3(0,0,2) if mode==2 else Vector3(55,0,20))
		patch.position=center
		cam.position=center+Vector3(0,0,8)
		cam.look_at(center,Vector3.UP)
		mat.set_shader_parameter("snow_relief_enabled",mode!=0)
		mat.set_shader_parameter("snow_relief_depth",0.04 if mode==4 else (0.08 if mode==5 else 0.12))
		await frames(12)
		var im:=viewport.get_texture().get_image()
		check(im.save_png(output.path_join("silhouette_%d.png"%mode))==OK,"Silhouette capture")
		var top:=im.get_height()/2
		for y in range(0,im.get_height()/2):
			for x in range(100,im.get_width()-100):
				var pixel:=im.get_pixel(x,y)
				if maxf(pixel.r,maxf(pixel.g,pixel.b))>0.05:
					top=mini(top,y)
		var lift:=float(im.get_height()/2-top)/float(im.get_height())*cam.size
		lifts.append(lift)
	check(lifts[0]<0.006 and lifts[1]>0.025 and lifts[1]<=0.125,"Measured geometric elevation within depth bound")
	check(lifts[2]<0.006 and lifts[3]<0.006,"Foundation and distant terrain remain flat")
	check(lifts[4]>0.01 and lifts[4]<lifts[5] and lifts[5]<lifts[1],"Measured elevation increases with thickness")
	viewport.queue_free()
	return {"off_m":lifts[0],"near_m":lifts[1],"foundation_m":lifts[2],"distant_m":lifts[3],"depth_04_m":lifts[4],"depth_08_m":lifts[5]}
